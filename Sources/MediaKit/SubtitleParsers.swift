import Foundation

// MARK: - SubtitleParseError

/// Errors that clients may encounter when downloading or pre-validating subtitle content.
///
/// MediaKit never throws this error. The parsers skip a cue they cannot read and return the rest, so an
/// empty array is their only sign that nothing was usable. Throw these cases from your own download and
/// format-detection code, for example ``invalidFormat(_:)`` when a non-empty file yields no cues.
public nonisolated enum SubtitleParseError: Error, Sendable {
    /// The subtitle file could not be downloaded. The associated value contains the reason.
    case downloadFailed(String)
    /// The downloaded content was empty.
    case emptyContent
    /// The content does not match the expected subtitle format. The associated value contains details.
    case invalidFormat(String)
}

// MARK: - HTML Tag Stripping

// The pattern is a constant, so this cannot fail at run time.
// swiftlint:disable:next force_try
private nonisolated let htmlTagPattern = try! NSRegularExpression(pattern: "<[^>]+>", options: [])

private nonisolated func stripHTMLTags(_ text: String) -> String {
    htmlTagPattern.stringByReplacingMatches(
        in: text,
        range: NSRange(text.startIndex..., in: text),
        withTemplate: ""
    )
}

// MARK: - Cue Separators

/// Empties whitespace-only lines that come right before a cue, so that they separate cues like an empty line.
///
/// A cue starts with a timing line, or one identifier line and then a timing line. Other whitespace-only lines are
/// left alone because they can sit inside a cue's text.
private nonisolated func emptyingSpacedSeparators(_ content: String) -> String {
    var lines = content.components(separatedBy: "\n")
    func isBlank(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).isEmpty
    }
    // Matches malformed times too, so that their cue is skipped instead of joining the previous text.
    func isTiming(_ line: String) -> Bool {
        line.range(of: #"^\s*\d+:\d.*-->"#, options: .regularExpression) != nil
    }

    for index in lines.indices where !lines[index].isEmpty && isBlank(lines[index]) {
        // Read by index: a slice held here would make the assignment below copy the whole array.
        let next = index + 1 < lines.count ? lines[index + 1] : ""
        let afterNext = index + 2 < lines.count ? lines[index + 2] : ""
        if isTiming(next) || (!isBlank(next) && isTiming(afterNext)) {
            lines[index] = ""
        }
    }
    return lines.joined(separator: "\n")
}

// MARK: - SRTParser

/// Reads the timing and text of SubRip (SRT) cues.
///
/// Parsing is synchronous and keeps no state between calls, so it can run on any actor or task. Parse large
/// files away from the main actor.
public nonisolated enum SRTParser {
    /// Parses SRT subtitle content into cues sorted by start time.
    ///
    /// Separate cues with an empty line. LF, CRLF and CR line endings and a leading byte order mark are accepted.
    ///
    /// ```
    /// 1
    /// 00:00:01,000 --> 00:00:04,000
    /// First subtitle line
    ///
    /// 2
    /// 00:00:05,500 --> 00:00:08,200
    /// Second subtitle line
    /// with multiple lines
    /// ```
    ///
    /// **Timing.** Timestamps are `HH:MM:SS,mmm`, returned as seconds. A dot also works as the decimal separator,
    /// and the hours may be omitted.
    ///
    /// **Text.** Line breaks and Unicode text are kept. Whitespace around each line is trimmed, and anything
    /// between `<` and `>` is removed as a tag. Character entities such as `&amp;` are not decoded.
    ///
    /// **Malformed cues.** A cue is skipped, without failing the parse, when its timing line is missing or
    /// unreadable, its end is not after its start, or no text remains. Text after the end time, such as
    /// `X1:` coordinates, makes the timing line unreadable.
    ///
    /// - Parameter text: The decoded contents of the file. The caller chooses the text encoding.
    /// - Returns: The readable cues. Cues with equal start times keep their source order. The array is empty when
    ///   no cue was readable; the parser does not report which cues it skipped.
    public static func parse(_ text: String) -> [SubtitleCue] {
        let content = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        // Strip BOM if present
        let cleaned = content.hasPrefix("\u{FEFF}") ? String(content.dropFirst()) : content

        let blocks = emptyingSpacedSeparators(cleaned).components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []
        var index = 0

        for block in blocks {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }

            guard lines.count >= 2 else {
                continue
            }

            // Find the timestamp line (contains "-->")
            guard let timestampLineIndex = lines.firstIndex(where: { $0.contains("-->") }) else {
                continue
            }

            guard let (start, end) = parseSRTTimestamp(lines[timestampLineIndex]) else {
                continue
            }

            // Text is everything after the timestamp line
            let textLines = lines[(timestampLineIndex + 1)...]
            let rawText = textLines.joined(separator: "\n")
            let cleanText = stripHTMLTags(rawText).trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cleanText.isEmpty else {
                continue
            }

            cues.append(SubtitleCue(id: index, startTime: start, endTime: end, text: cleanText))
            index += 1
        }

        return orderedCues(cues)
    }

    /// Parses SRT timestamp: `HH:MM:SS,mmm --> HH:MM:SS,mmm`
    private static func parseSRTTimestamp(_ line: String) -> (TimeInterval, TimeInterval)? {
        let parts = line.components(separatedBy: "-->")
        guard parts.count == 2 else {
            return nil
        }

        let startStr = parts[0].trimmingCharacters(in: .whitespaces)
        let endStr = parts[1].trimmingCharacters(in: .whitespaces)

        guard let start = parseSRTTime(startStr),
              let end = parseSRTTime(endStr)
        else {
            return nil
        }

        return (start, end)
    }

    /// Parses `HH:MM:SS,mmm` to seconds.
    private static func parseSRTTime(_ str: String) -> TimeInterval? {
        // Accept both comma and dot as millisecond separator
        let normalized = str.replacingOccurrences(of: ",", with: ".")
        return parseHMSTime(normalized)
    }
}

// MARK: - VTTParser

/// Reads the timing and text of WebVTT cues. Styling, regions and cue settings are not supported.
///
/// Parsing is synchronous and keeps no state between calls, so it can run on any actor or task. Parse large
/// files away from the main actor.
public nonisolated enum VTTParser {
    /// Parses WebVTT subtitle content into cues sorted by start time.
    ///
    /// The content must start with `WEBVTT`, after an optional byte order mark. Separate the header and each cue
    /// with an empty line. LF, CRLF and CR line endings are accepted.
    ///
    /// ```
    /// WEBVTT
    ///
    /// 00:00:01.000 --> 00:00:04.000
    /// First subtitle line
    ///
    /// 00:00:05.500 --> 00:00:08.200
    /// Second subtitle line
    /// ```
    ///
    /// **Timing.** Timestamps are `HH:MM:SS.mmm` or `MM:SS.mmm`, returned as seconds. Unlike ``SRTParser``, a comma
    /// is not accepted as the decimal separator.
    ///
    /// **Text.** Line breaks and Unicode text are kept. Whitespace around each line is trimmed, and tags such as
    /// `<b>` and `<v Name>` are removed, so speaker names are lost. Character entities such as `&amp;` are not
    /// decoded.
    ///
    /// **Unsupported content.** Cue identifiers, `NOTE`, `STYLE` and `REGION` blocks, and settings such as
    /// `align:start` are ignored. ``SubtitleCue/alignment`` and ``SubtitleCue/position`` are always `nil`.
    ///
    /// **Malformed cues.** A cue is skipped, without failing the parse, when its timing line is missing or
    /// unreadable, its end is not after its start, or no text remains.
    ///
    /// - Parameter text: The decoded contents of the file. WebVTT files are UTF-8.
    /// - Returns: The readable cues. Cues with equal start times keep their source order. The array is empty when
    ///   the header is missing or no cue was readable; the parser does not report which.
    public static func parse(_ text: String) -> [SubtitleCue] {
        let content = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let cleaned = content.hasPrefix("\u{FEFF}") ? String(content.dropFirst()) : content

        // Validate WEBVTT header
        guard cleaned.hasPrefix("WEBVTT") else {
            return []
        }

        let blocks = emptyingSpacedSeparators(cleaned).components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []
        var index = 0

        // Skip the first block (header)
        for block in blocks.dropFirst() {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }

            guard !lines.isEmpty else {
                continue
            }

            // Find the timestamp line
            guard let timestampLineIndex = lines.firstIndex(where: { $0.contains("-->") }) else {
                continue
            }

            guard let (start, end) = parseVTTTimestamp(lines[timestampLineIndex]) else {
                continue
            }

            let textLines = lines[(timestampLineIndex + 1)...]
            let rawText = textLines.joined(separator: "\n")
            let cleanText = stripHTMLTags(rawText).trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cleanText.isEmpty else {
                continue
            }

            cues.append(SubtitleCue(id: index, startTime: start, endTime: end, text: cleanText))
            index += 1
        }

        return orderedCues(cues)
    }

    /// Parses VTT timestamp: `HH:MM:SS.mmm --> HH:MM:SS.mmm` (position settings stripped)
    private static func parseVTTTimestamp(_ line: String) -> (TimeInterval, TimeInterval)? {
        let parts = line.components(separatedBy: "-->")
        guard parts.count == 2 else {
            return nil
        }

        let startStr = parts[0].trimmingCharacters(in: .whitespaces)
        // End part may have position settings after the time
        let endRaw = parts[1].trimmingCharacters(in: .whitespaces)
        let endStr = endRaw.components(separatedBy: .whitespaces).first ?? endRaw

        guard let start = parseHMSTime(startStr),
              let end = parseHMSTime(endStr)
        else {
            return nil
        }

        return (start, end)
    }
}

// MARK: - ASSParser

/// Reads the timing, text and basic placement of ASS/SSA dialogue. It does not render styles or effects.
///
/// Parsing is synchronous and keeps no state between calls, so it can run on any actor or task. Parse large
/// files away from the main actor.
public nonisolated enum ASSParser {
    /// Parses the `[Events]` section of ASS/SSA content into cues sorted by start time.
    ///
    /// Each cue is one line, with its fields in this order:
    /// `Dialogue: Layer,Start,End,Style,Name,MarginL,MarginR,MarginV,Effect,Text`
    ///
    /// The section's `Format:` line is not read, so files that reorder these fields are not supported.
    /// LF, CRLF and CR line endings and a leading byte order mark are accepted.
    ///
    /// **Timing.** Timestamps are `H:MM:SS.cc`, with two centisecond digits, returned as seconds.
    ///
    /// **Text.** Unicode text and commas are kept, `\N` and `\n` become line breaks, and override blocks such as
    /// `{\b1}` are removed. Whitespace around the whole text is trimmed. HTML-style tags are kept, unlike in
    /// ``SRTParser`` and ``VTTParser``.
    ///
    /// **Placement.** ``SubtitleCue/alignment`` comes from an inline `\an` tag, or else from the cue's style.
    /// ``SubtitleCue/position`` comes from `\pos(x,y)`, divided by the script's `PlayResX` and `PlayResY`
    /// (384 by 288 when absent). Other styling, animation and `Comment:` lines are ignored.
    /// Vector drawings are not supported.
    ///
    /// **Malformed cues.** A `Dialogue:` line is skipped, without failing the parse, when it has too few fields,
    /// a timestamp is unreadable, its end is not after its start, or no text remains.
    ///
    /// - Parameter text: The decoded contents of the file. The caller chooses the text encoding.
    /// - Returns: The readable cues. Cues with equal start times keep their source order. The array is empty when
    ///   there is no `[Events]` section or no cue was readable; the parser does not report which.
    public static func parse(_ text: String) -> [SubtitleCue] {
        let content = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let cleaned = content.hasPrefix("\u{FEFF}") ? String(content.dropFirst()) : content

        let lines = cleaned.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        // Parse [Script Info] for PlayResX/PlayResY
        let (playResX, playResY) = parsePlayResolution(lines: lines)

        // Parse [V4+ Styles] for style alignment defaults
        let styleAlignments = parseStyleAlignments(lines: lines)

        // Find [Events] section
        guard let eventsIndex = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[Events]" })
        else {
            return []
        }

        var cues: [SubtitleCue] = []
        var cueIndex = 0

        for line in lines[(eventsIndex + 1)...] {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Stop at next section
            if trimmed.hasPrefix("[") {
                break
            }

            guard trimmed.hasPrefix("Dialogue:") else {
                continue
            }

            // Parse Dialogue line: remove "Dialogue:" prefix
            let dialogueContent = String(trimmed.dropFirst("Dialogue:".count))
                .trimmingCharacters(in: .whitespaces)

            // Split into fields — the text field (10th, index 9) may contain commas
            let fields = dialogueContent.split(separator: ",", maxSplits: 9, omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }

            guard fields.count >= 10 else {
                continue
            }

            // Fields: Layer(0), Start(1), End(2), Style(3), Name(4),
            //         MarginL(5), MarginR(6), MarginV(7), Effect(8), Text(9)
            guard let start = parseASSTime(fields[1]),
                  let end = parseASSTime(fields[2])
            else {
                continue
            }

            let styleName = fields[3]
            var rawText = fields[9]

            // Extract positioning tags before stripping overrides
            let inlinePosition = extractPosition(from: rawText, playResX: playResX, playResY: playResY)
            let inlineAlignment = extractAlignment(from: rawText)

            // Priority: \pos > \an > style alignment
            let position = inlinePosition
            let alignment = inlineAlignment ?? styleAlignments[styleName]

            // Strip override tags: {\...}
            rawText = rawText.replacingOccurrences(
                of: "\\{\\\\[^}]*\\}",
                with: "",
                options: .regularExpression
            )

            // Replace \N and \n with newline
            rawText = rawText.replacingOccurrences(of: "\\N", with: "\n")
            rawText = rawText.replacingOccurrences(of: "\\n", with: "\n")

            let cleanText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cleanText.isEmpty else {
                continue
            }

            cues.append(SubtitleCue(
                id: cueIndex,
                startTime: start,
                endTime: end,
                text: cleanText,
                alignment: alignment,
                position: position
            ))
            cueIndex += 1
        }

        return orderedCues(cues)
    }

    // MARK: - Script Info Parsing

    /// Extracts PlayResX and PlayResY from [Script Info] section.
    private static func parsePlayResolution(lines: [String]) -> (Double, Double) {
        var resX = 384.0 // ASS spec defaults
        var resY = 288.0

        var inScriptInfo = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "[Script Info]" {
                inScriptInfo = true
                continue
            }
            if trimmed.hasPrefix("["), inScriptInfo {
                break
            }
            guard inScriptInfo else {
                continue
            }
            if trimmed.hasPrefix("PlayResX:") {
                let value = trimmed.dropFirst("PlayResX:".count).trimmingCharacters(in: .whitespaces)
                if let parsed = Double(value), parsed > 0 {
                    resX = parsed
                }
            } else if trimmed.hasPrefix("PlayResY:") {
                let value = trimmed.dropFirst("PlayResY:".count).trimmingCharacters(in: .whitespaces)
                if let parsed = Double(value), parsed > 0 {
                    resY = parsed
                }
            }
        }
        return (resX, resY)
    }

    // MARK: - Style Alignment Parsing

    /// SSA `[V4 Styles]` alignment codes that differ from the ASS numpad values.
    private static let legacyAlignments: [Int: SubtitleAlignment] = [
        5: .topLeft, 6: .topCenter, 7: .topRight,
        9: .middleLeft, 10: .middleCenter, 11: .middleRight,
    ]

    /// Parses [V4+ Styles] section to extract default alignment per style name.
    private static func parseStyleAlignments(lines: [String]) -> [String: SubtitleAlignment] {
        var alignments: [String: SubtitleAlignment] = [:]

        let stylesHeader = lines.firstIndex {
            let t = $0.trimmingCharacters(in: .whitespaces)
            return t == "[V4+ Styles]" || t == "[V4 Styles]"
        }
        guard let startIdx = stylesHeader else {
            return alignments
        }

        let isLegacy = lines[startIdx].trimmingCharacters(in: .whitespaces) == "[V4 Styles]"

        // Find the Format line to locate the Alignment column index
        var formatFields: [String] = []
        var alignmentFieldIndex: Int?

        for line in lines[(startIdx + 1)...] {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") {
                break
            }
            if trimmed.hasPrefix("Format:") {
                formatFields = trimmed.dropFirst("Format:".count)
                    .split(separator: ",")
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                alignmentFieldIndex = formatFields.firstIndex(of: "Alignment")
                continue
            }
            guard trimmed.hasPrefix("Style:"), let alignIdx = alignmentFieldIndex else {
                continue
            }
            let styleContent = String(trimmed.dropFirst("Style:".count))
                .trimmingCharacters(in: .whitespaces)
            let fields = styleContent.split(separator: ",", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard fields.count > alignIdx,
                  let name = fields.first,
                  let alignValue = Int(fields[alignIdx]),
                  let alignment = (isLegacy ? legacyAlignments[alignValue] : nil)
                  ?? SubtitleAlignment(rawValue: alignValue)
            else {
                continue
            }
            alignments[name] = alignment
        }

        return alignments
    }

    // MARK: - Inline Tag Extraction

    /// Extracts `\an(N)` alignment override from ASS text.
    private static func extractAlignment(from text: String) -> SubtitleAlignment? {
        guard let range = text.range(of: #"\\an(\d)"#, options: .regularExpression) else {
            return nil
        }
        let match = text[range]
        // Extract the digit after \an
        guard let digit = match.last, let value = Int(String(digit)) else {
            return nil
        }
        return SubtitleAlignment(rawValue: value)
    }

    /// Extracts `\pos(x,y)` absolute position from ASS text, normalized to 0.0–1.0.
    private static func extractPosition(
        from text: String,
        playResX: Double,
        playResY: Double
    ) -> SubtitlePosition? {
        guard let range = text.range(
            of: #"\\pos\(([0-9.]+),([0-9.]+)\)"#,
            options: .regularExpression
        ) else {
            return nil
        }
        let match = String(text[range])
        // Extract x,y from \pos(x,y)
        let inner = match.dropFirst(5).dropLast(1) // strip "\pos(" and ")"
        let parts = inner.split(separator: ",")
        guard parts.count == 2,
              let x = Double(parts[0]),
              let y = Double(parts[1])
        else {
            return nil
        }
        return SubtitlePosition(
            x: x / playResX,
            y: y / playResY
        )
    }

    /// Parses ASS timestamp: `H:MM:SS.cc` (centiseconds)
    private static func parseASSTime(_ str: String) -> TimeInterval? {
        let parts = str.split(separator: ":")
        guard parts.count == 3 else {
            return nil
        }

        guard let hours = Int(parts[0]) else {
            return nil
        }
        guard let minutes = Int(parts[1]) else {
            return nil
        }

        // Seconds and a decimal fraction, normally two digits (centiseconds)
        let secParts = parts[2].split(separator: ".")
        guard secParts.count == 2,
              let seconds = Int(secParts[0]),
              Int(secParts[1]) != nil,
              let fraction = Double("0.\(secParts[1])")
        else {
            return nil
        }

        return Double(hours) * 3600 + Double(minutes) * 60 + Double(seconds) + fraction
    }
}

/// Keep source IDs and stable ordering for equal start times.
private nonisolated func orderedCues(_ cues: [SubtitleCue]) -> [SubtitleCue] {
    cues.filter {
        $0.startTime.isFinite && $0.endTime.isFinite && $0.startTime >= 0 && $0.endTime > $0.startTime
    }.sorted { $0.startTime < $1.startTime }
}

// MARK: - Shared Time Parsing

/// Parses `HH:MM:SS.mmm` or `MM:SS.mmm` to seconds.
private nonisolated func parseHMSTime(_ str: String) -> TimeInterval? {
    let parts = str.split(separator: ":")
    guard parts.count == 2 || parts.count == 3 else {
        return nil
    }

    if parts.count == 3 {
        // HH:MM:SS.mmm
        guard let hours = Int(parts[0]),
              let minutes = Int(parts[1]),
              let seconds = Double(String(parts[2]))
        else {
            return nil
        }
        return Double(hours) * 3600 + Double(minutes) * 60 + seconds
    } else {
        // MM:SS.mmm
        guard let minutes = Int(parts[0]),
              let seconds = Double(String(parts[1]))
        else {
            return nil
        }
        return Double(minutes) * 60 + seconds
    }
}
