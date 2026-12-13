import MediaKit
import Testing

@MainActor
struct ParseableSubtitleFormatTests {
    @Test func allCases_containsFourFormats() {
        #expect(ParseableSubtitleFormat.allCases.count == 4)
    }

    @Test func rawValue_roundTrips() {
        for format in ParseableSubtitleFormat.allCases {
            #expect(ParseableSubtitleFormat(rawValue: format.rawValue) == format)
        }
    }

    @Test func importableExtensions_matchesAllCases() {
        let expected: Set = ["srt", "vtt", "ass", "ssa"]
        #expect(ParseableSubtitleFormat.importableExtensions == expected)
    }

    @Test func rawValues_matchExpectedStrings() {
        #expect(ParseableSubtitleFormat.srt.rawValue == "srt")
        #expect(ParseableSubtitleFormat.vtt.rawValue == "vtt")
        #expect(ParseableSubtitleFormat.ass.rawValue == "ass")
        #expect(ParseableSubtitleFormat.ssa.rawValue == "ssa")
    }
}
