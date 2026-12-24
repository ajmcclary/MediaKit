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

/// A position as a fraction of the script's resolution, where (0, 0) is the top left and (1, 1) the bottom right.
///
/// Values are not clamped. A script that places text off screen gives a value above 1.0, so clamp before layout
/// if the text must stay visible.
public nonisolated struct SubtitlePosition: Equatable, Sendable {
    /// Fraction of the width, measured from the left edge.
    public let x: Double
    /// Fraction of the height, measured from the top edge.
    public let y: Double

    /// Creates a subtitle position from normalized coordinates.
    /// - Parameters:
    ///   - x: Fraction of the width from the left edge, normally 0.0–1.0.
    ///   - y: Fraction of the height from the top edge, normally 0.0–1.0.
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
    /// Identifies this cue among the cues of one parse.
    ///
    /// The parsers number cues in source order, then sort by start time and may skip cues. Do not use the value
    /// as an array index or as the cue number written in the file. Cues from different files can share an `id`.
    public let id: Int
    /// Cue start time in seconds.
    public let startTime: TimeInterval
    /// Cue end time in seconds. The cue is no longer active at this time.
    public let endTime: TimeInterval
    /// Display text, with `\n` between lines. Each parser documents which markup it removes.
    public let text: String
    /// Alignment from an ASS/SSA inline tag or style. `nil` for SRT and VTT cues, or when the script sets none;
    /// the caller then chooses a default.
    public let alignment: SubtitleAlignment?
    /// Position from an ASS/SSA `\pos(x,y)` tag, or `nil` if the cue has none. When both are set, use this for
    /// placement instead of the default position for ``alignment``.
    public let position: SubtitlePosition?

    /// Creates a subtitle cue. The values are stored as given, without the checks the parsers apply.
    /// - Parameters:
    ///   - id: A value that is unique among the cues used together.
    ///   - startTime: Cue start time in seconds.
    ///   - endTime: Cue end time in seconds.
    ///   - text: Display text, without markup.
    ///   - alignment: Where to anchor the text, or `nil` to leave the choice to the caller.
    ///   - position: An explicit position, or `nil` to place the text by alignment.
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
    /// A cue is active from its start time up to, but not including, its end time. When cues overlap, the one
    /// that started last wins.
    ///
    /// - Precondition: `cues` must be sorted by `startTime` in ascending order, as the parsers return them. The
    ///   order is not checked; unsorted cues can give a wrong result.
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
