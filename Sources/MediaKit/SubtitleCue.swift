import Foundation

// MARK: - SubtitleAlignment

/// ASS/SSA numpad-style alignment (1–9 mapping to screen regions).
///
/// Values follow the SSA v4+ numpad convention where the digit corresponds
/// to a position on the numeric keypad:
///
/// ```
/// 7 (topLeft)      8 (topCenter)      9 (topRight)
/// 4 (middleLeft)   5 (middleCenter)   6 (middleRight)
/// 1 (bottomLeft)   2 (bottomCenter)   3 (bottomRight)
/// ```
public nonisolated enum SubtitleAlignment: Int, Equatable, Sendable {
    case bottomLeft = 1
    case bottomCenter = 2
    case bottomRight = 3
    case middleLeft = 4
    case middleCenter = 5
    case middleRight = 6
    case topLeft = 7
    case topCenter = 8
    case topRight = 9

    /// The horizontal component of this alignment.
    public var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .bottomLeft,
             .middleLeft,
             .topLeft: .leading
        case .bottomCenter,
             .middleCenter,
             .topCenter: .center
        case .bottomRight,
             .middleRight,
             .topRight: .trailing
        }
    }

    /// The vertical region of this alignment.
    public var verticalRegion: VerticalRegion {
        switch self {
        case .bottomLeft,
             .bottomCenter,
             .bottomRight: .bottom
        case .middleLeft,
             .middleCenter,
             .middleRight: .middle
        case .topLeft,
             .topCenter,
             .topRight: .top
        }
    }

    /// Horizontal axis of a subtitle alignment.
    public nonisolated enum HorizontalAlignment: Equatable, Sendable {
        case leading
        case center
        case trailing
    }

    /// Vertical region of a subtitle alignment.
    public nonisolated enum VerticalRegion: Equatable, Sendable {
        case top
        case middle
        case bottom
    }
}

// MARK: - SubtitlePosition

/// Absolute position in normalized coordinates (0.0–1.0).
public nonisolated struct SubtitlePosition: Equatable, Sendable {
    /// Horizontal position, normalized to 0.0–1.0.
    public let x: Double
    /// Vertical position, normalized to 0.0–1.0.
    public let y: Double

    /// Creates a subtitle position from normalized coordinates.
    /// - Parameters:
    ///   - x: Horizontal position (0.0–1.0).
    ///   - y: Vertical position (0.0–1.0).
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

// MARK: - SubtitleCue

/// A single timed subtitle entry with optional positioning metadata.
///
/// Cues are produced by ``SRTParser``, ``VTTParser``, and ``ASSParser``.
/// Use ``activeCue(in:at:)`` to find the visible cue at a given playback time.
public nonisolated struct SubtitleCue: Equatable, Identifiable, Sendable {
    /// Zero-based index of this cue within its source file.
    public let id: Int
    /// Cue start time in seconds.
    public let startTime: TimeInterval
    /// Cue end time in seconds.
    public let endTime: TimeInterval
    /// Display text with formatting tags stripped.
    public let text: String
    /// ASS/SSA alignment override, if present. `nil` for SRT and VTT cues.
    public let alignment: SubtitleAlignment?
    /// Absolute position normalized to 0.0–1.0, if present. `nil` unless the source specifies `\pos(x,y)`.
    public let position: SubtitlePosition?

    /// Creates a subtitle cue.
    /// - Parameters:
    ///   - id: Zero-based index of this cue within its source file.
    ///   - startTime: Cue start time in seconds.
    ///   - endTime: Cue end time in seconds.
    ///   - text: Display text with formatting tags stripped.
    ///   - alignment: ASS/SSA alignment override, or nil for SRT/VTT.
    ///   - position: Absolute position normalized to 0.0–1.0, or nil.
    public init(
        id: Int,
        startTime: TimeInterval,
        endTime: TimeInterval,
        text: String,
        alignment: SubtitleAlignment? = nil,
        position: SubtitlePosition? = nil
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.alignment = alignment
        self.position = position
    }

    /// Finds the active cue at a given playback time using binary search.
    ///
    /// - Precondition: `cues` must be sorted by `startTime` in ascending order.
    /// - Parameters:
    ///   - cues: A sorted array of cues to search.
    ///   - time: The playback time in seconds.
    /// - Returns: The cue whose time range contains `time`, or `nil` if none matches.
    public static func activeCue(in cues: [Self], at time: TimeInterval) -> Self? {
        guard !cues.isEmpty else {
            return nil
        }

        // Binary search: find the last cue whose startTime <= time
        var low = 0
        var high = cues.count - 1
        var result: Int?

        while low <= high {
            let mid = (low + high) / 2
            if cues[mid].startTime <= time {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        guard let idx = result else {
            return nil
        }

        // A short foreground cue may have ended while a longer cue is still active.
        return cues[...idx].last { time < $0.endTime }
    }
}
