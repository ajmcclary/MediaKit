import Foundation

/// Subtitle formats that MediaKit can parse from raw text.
///
/// Raw values are lowercase file extensions, so `ParseableSubtitleFormat(rawValue: url.pathExtension.lowercased())`
/// picks a format. The format is a label only: call the parser named by the case. Each parser reads cue timing
/// and text, not every feature of its format.
public nonisolated enum ParseableSubtitleFormat: String, CaseIterable, Sendable {
    /// SubRip Text — the most common subtitle format. Parsed by ``SRTParser``.
    case srt
    /// WebVTT — the W3C standard for web video captions. Parsed by ``VTTParser``.
    case vtt
    /// Advanced SubStation Alpha — a format with styling and positioning. Parsed by ``ASSParser``,
    /// which keeps the text, alignment and position.
    case ass
    /// SubStation Alpha — the predecessor to ASS. Also parsed by ``ASSParser``, which reads
    /// alignment numbers as ASS values, so SSA style alignments can be wrong.
    case ssa

    /// File extensions accepted for subtitle import, in lowercase and without a leading dot.
    ///
    /// Pass this to ``FileValidator`` as the allowed extensions. A match does not mean the content will parse.
    public static let importableExtensions: Set<String> = ["srt", "vtt", "ass", "ssa"]
}
