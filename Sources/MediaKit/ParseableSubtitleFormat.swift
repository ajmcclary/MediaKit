import Foundation

/// Subtitle formats that MediaKit can parse from raw text.
public nonisolated enum ParseableSubtitleFormat: String, CaseIterable, Sendable {
    /// SubRip Text — the most common subtitle format. Parsed by ``SRTParser``.
    case srt
    /// WebVTT — the W3C standard for web video captions. Parsed by ``VTTParser``.
    case vtt
    /// Advanced SubStation Alpha — a feature-rich format with styling and positioning. Parsed by ``ASSParser``.
    case ass
    /// SubStation Alpha — the predecessor to ASS. Also parsed by ``ASSParser``.
    case ssa

    /// File extensions accepted for subtitle import.
    public static let importableExtensions: Set<String> = ["srt", "vtt", "ass", "ssa"]
}
