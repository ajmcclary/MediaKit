import MediaKit
import Testing

// MARK: - SRTParserTests

@MainActor
struct SRTParserTests {
    @Test func parsesBasicSRT() {
        let content = """
        1
        00:00:01,000 --> 00:00:04,000
        Hello, world!

        2
        00:00:05,500 --> 00:00:08,200
        Second line here.
        """

        let cues = SRTParser.parse(content)

        #expect(cues.count == 2)
        #expect(cues[0].startTime == 1.0)
        #expect(cues[0].endTime == 4.0)
        #expect(cues[0].text == "Hello, world!")
        #expect(cues[1].startTime == 5.5)
        #expect(cues[1].endTime == 8.2)
        #expect(cues[1].text == "Second line here.")
    }

    @Test(arguments: [" ", "\t", "  \n "])
    func separatesCuesWithWhitespaceOnlyLine(separator: String) {
        let content = "1\n00:00:01,000 --> 00:00:02,000\nA\n\(separator)\n2\n00:00:05,000 --> 00:00:06,000\nB"

        let cues = SRTParser.parse(content)

        #expect(cues.map(\.startTime) == [1, 5])
        #expect(cues.map(\.text) == ["A", "B"])
    }

    @Test func keepsTextAfterWhitespaceOnlyLine() {
        let content = "1\n00:00:01,000 --> 00:00:02,000\nA\n \nB\n \nsee --> C\n \n5 --> 6"

        let cues = SRTParser.parse(content)

        #expect(cues.map(\.text) == ["A\nB\nsee --> C\n5 --> 6"])
    }

    @Test func malformedCueAfterWhitespaceOnlyLineIsSkipped() {
        let content = "1\n00:00:01,000 --> 00:00:02,000\nA\n \n2\n00:00:oops --> 00:00:06,000\nB"

        #expect(SRTParser.parse(content).map(\.text) == ["A"])
    }

    @Test func parsesMultiLineCue() {
        let content = """
        1
        00:01:00,000 --> 00:01:05,000
        Line one
        Line two
        """

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Line one\nLine two")
    }

    @Test func skipsFourPartTimestamps() {
        let content = "1\n00:01:00:00 --> 00:02:00:00\nFrames\n\n2\n00:00:05,000 --> 00:00:06,000\nValid"

        #expect(SRTParser.parse(content).map(\.text) == ["Valid"])
    }

    @Test func stripsHTMLTags() {
        let content = """
        1
        00:00:00,000 --> 00:00:03,000
        <b>Bold</b> and <i>italic</i> text
        """

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Bold and italic text")
    }

    @Test func handlesBOM() {
        let content = "\u{FEFF}1\n00:00:01,000 --> 00:00:02,000\nBOM test"

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "BOM test")
    }

    @Test func handlesWindowsLineEndings() {
        let content = "1\r\n00:00:01,000 --> 00:00:02,000\r\nWindows"

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Windows")
    }

    @Test func skipsMalformedTimingBetweenMultilineUnicodeCues() {
        let content = [
            "1", "00:00:01,500 --> 00:00:02,250", "Café ☕️", "👩‍👩‍👧 مرحبا", "",
            "2", "00:00:oops --> 00:00:03,000", "Bad start", "",
            "3", "00:00:03,000 -> 00:00:04,000", "Bad arrow", "",
            "4", "01:02:03,125 --> 01:02:04,750", "こんにちは", "世界",
        ].joined(separator: "\r\n")

        let cues = SRTParser.parse(content)

        #expect(cues.map(\.startTime) == [1.5, 3723.125])
        #expect(cues.map(\.endTime) == [2.25, 3724.75])
        #expect(cues.map(\.text) == ["Café ☕️\n👩‍👩‍👧 مرحبا", "こんにちは\n世界"])
    }

    /// Keep in sync with the malformed cue example in README.md.
    @Test func readmeMalformedCueExample() throws {
        let srt = """
        1
        00:00:oops --> 00:00:02,000
        Skipped

        2
        00:00:02,500 --> 00:00:04,250
        Café ☕️
        こんにちは
        """

        let cues = SRTParser.parse(srt)

        try #require(cues.count == 1)
        #expect(cues[0].startTime == 2.5)
        #expect(cues[0].endTime == 4.25)
        #expect(cues[0].text == "Café ☕️\nこんにちは")
    }

    @Test func skipsEmptyTextBlocks() {
        let content = """
        1
        00:00:01,000 --> 00:00:02,000


        2
        00:00:03,000 --> 00:00:04,000
        Visible
        """

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Visible")
    }

    @Test func parsesEmptyInput() {
        let cues = SRTParser.parse("")
        #expect(cues.isEmpty)
    }
}

// MARK: - VTTParserTests

@MainActor
struct VTTParserTests {
    @Test func parsesBasicVTT() {
        let content = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        Hello, VTT!

        00:00:05.500 --> 00:00:08.200
        Second cue.
        """

        let cues = VTTParser.parse(content)

        #expect(cues.count == 2)
        #expect(cues[0].startTime == 1.0)
        #expect(cues[0].endTime == 4.0)
        #expect(cues[0].text == "Hello, VTT!")
        #expect(cues[1].text == "Second cue.")
    }

    @Test func separatesCuesWithWhitespaceOnlyLine() {
        let content = "WEBVTT\n\n00:01.000 --> 00:02.000\nA\n \n00:05.000 --> 00:06.000\nB"

        let cues = VTTParser.parse(content)

        #expect(cues.map(\.startTime) == [1, 5])
        #expect(cues.map(\.text) == ["A", "B"])
    }

    @Test func rejectsWithoutHeader() {
        let content = """
        00:00:01.000 --> 00:00:04.000
        No header
        """

        let cues = VTTParser.parse(content)
        #expect(cues.isEmpty)
    }

    @Test func skipsFourPartTimestamps() {
        let content = "WEBVTT\n\n00:01:00:00 --> 00:02:00:00\nFrames\n\n00:05.000 --> 00:06.000\nValid"

        #expect(VTTParser.parse(content).map(\.text) == ["Valid"])
    }

    @Test func handlesCueIdentifiers() {
        let content = """
        WEBVTT

        cue-1
        00:00:01.000 --> 00:00:04.000
        With identifier
        """

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "With identifier")
    }

    @Test func stripsPositionSettings() {
        let content = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000 position:10% align:start
        Positioned text
        """

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].endTime == 4.0)
    }

    @Test(arguments: ["\t", " \t", "\t "])
    func stripsPositionSettingsAfterTab(separator: String) {
        let content = "WEBVTT\n\n00:01.000 --> 00:02.000\(separator)line:0\tposition:10%\nPositioned text"

        let cues = VTTParser.parse(content)

        #expect(cues.map(\.endTime) == [2])
        #expect(cues.map(\.text) == ["Positioned text"])
    }

    @Test func supportsShortTimestamps() {
        let content = """
        WEBVTT

        01:30.000 --> 02:00.000
        Short timestamp
        """

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].startTime == 90.0)
        #expect(cues[0].endTime == 120.0)
    }

    @Test func handlesBOM() {
        let content = "\u{FEFF}WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nBOM test"

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "BOM test")
    }

    @Test func handlesWindowsLineEndings() {
        let content = "WEBVTT\r\n\r\n00:00:01.000 --> 00:00:02.000\r\nWindows"

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Windows")
    }

    @Test func parsesEmptyInput() {
        let cues = VTTParser.parse("")
        #expect(cues.isEmpty)
    }

    @Test func stripsHTMLTags() {
        let content = """
        WEBVTT

        00:00:00.000 --> 00:00:03.000
        <b>Bold</b> and <i>italic</i> text
        """

        let cues = VTTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Bold and italic text")
    }
}

// MARK: - ASSParserTests

@MainActor
struct ASSParserTests {
    @Test func parsesBasicASS() {
        let content = """
        [Script Info]
        Title: Test

        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Hello ASS!
        Dialogue: 0,0:00:05.50,0:00:08.20,Default,,0,0,0,,Second line.
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 2)
        #expect(cues[0].startTime == 1.0)
        #expect(cues[0].endTime == 4.0)
        #expect(cues[0].text == "Hello ASS!")
        #expect(cues[1].startTime == 5.5)
        #expect(cues[1].endTime == 8.2)
    }

    @Test func stripsOverrideTags() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\b1}Bold{\\b0} text
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Bold text")
    }

    @Test(arguments: [("5", 1.5), ("50", 1.5), ("05", 1.05), ("500", 1.5), ("125", 1.125)])
    func readsFractionAsDecimalSeconds(fraction: String, expected: Double) {
        let content = """
        [Events]
        Dialogue: 0,0:00:01.\(fraction),0:00:09.00,Default,,0,0,0,,Text
        """

        #expect(ASSParser.parse(content).map(\.startTime) == [expected])
    }

    @Test func convertsNewlineEscapes() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Line one\\NLine two
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Line one\nLine two")
    }

    @Test func stopsAtNextSection() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Valid

        [Fonts]
        This is not a dialogue line
        """

        let cues = ASSParser.parse(content)
        #expect(cues.count == 1)
    }

    @Test func handlesNoEventsSection() {
        let content = """
        [Script Info]
        Title: No events
        """

        let cues = ASSParser.parse(content)
        #expect(cues.isEmpty)
    }

    @Test func handlesBOM() {
        let content = "\u{FEFF}[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\nDialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,BOM test"

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "BOM test")
    }

    @Test func parsesEmptyInput() {
        let cues = ASSParser.parse("")
        #expect(cues.isEmpty)
    }

    @Test func handlesTextWithCommas() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Hello, world, this has commas
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].text == "Hello, world, this has commas")
    }
}

// MARK: - SubtitleCueTests

@MainActor
struct SubtitleCueTests {
    private let testCues: [SubtitleCue] = [
        SubtitleCue(id: 0, startTime: 1.0, endTime: 4.0, text: "First"),
        SubtitleCue(id: 1, startTime: 5.0, endTime: 8.0, text: "Second"),
        SubtitleCue(id: 2, startTime: 10.0, endTime: 15.0, text: "Third"),
    ]

    @Test func activeCueFindsCorrectCue() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 2.0)
        #expect(cue?.text == "First")
    }

    @Test func activeCueAtExactStart() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 5.0)
        #expect(cue?.text == "Second")
    }

    @Test func activeCueReturnsNilBetweenCues() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 4.5)
        #expect(cue == nil)
    }

    @Test func activeCueReturnsNilAfterAllCues() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 20.0)
        #expect(cue == nil)
    }

    @Test func activeCueReturnsNilBeforeAllCues() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 0.5)
        #expect(cue == nil)
    }

    @Test func activeCueEmptyArray() {
        let cue = SubtitleCue.activeCue(in: [], at: 1.0)
        #expect(cue == nil)
    }

    @Test func activeCueJustBeforeEnd() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 3.999)
        #expect(cue?.text == "First")
    }

    @Test func activeCueAtExactEnd() {
        let cue = SubtitleCue.activeCue(in: testCues, at: 4.0)
        #expect(cue == nil)
    }

    @Test func activeCue_overlappingCues_returnsLatestStart() {
        let overlapping: [SubtitleCue] = [
            SubtitleCue(id: 0, startTime: 1.0, endTime: 5.0, text: "First"),
            SubtitleCue(id: 1, startTime: 3.0, endTime: 7.0, text: "Second"),
        ]
        let cue = SubtitleCue.activeCue(in: overlapping, at: 3.5)
        #expect(cue?.text == "Second")
    }
}

// MARK: - SubtitleAlignmentTests

@MainActor
struct SubtitleAlignmentTests {
    @Test func horizontalAlignment_bottomRow() {
        #expect(SubtitleAlignment.bottomLeft.horizontalAlignment == .leading)
        #expect(SubtitleAlignment.bottomCenter.horizontalAlignment == .center)
        #expect(SubtitleAlignment.bottomRight.horizontalAlignment == .trailing)
    }

    @Test func horizontalAlignment_middleRow() {
        #expect(SubtitleAlignment.middleLeft.horizontalAlignment == .leading)
        #expect(SubtitleAlignment.middleCenter.horizontalAlignment == .center)
        #expect(SubtitleAlignment.middleRight.horizontalAlignment == .trailing)
    }

    @Test func horizontalAlignment_topRow() {
        #expect(SubtitleAlignment.topLeft.horizontalAlignment == .leading)
        #expect(SubtitleAlignment.topCenter.horizontalAlignment == .center)
        #expect(SubtitleAlignment.topRight.horizontalAlignment == .trailing)
    }

    @Test func verticalRegion_bottomRow() {
        #expect(SubtitleAlignment.bottomLeft.verticalRegion == .bottom)
        #expect(SubtitleAlignment.bottomCenter.verticalRegion == .bottom)
        #expect(SubtitleAlignment.bottomRight.verticalRegion == .bottom)
    }

    @Test func verticalRegion_middleRow() {
        #expect(SubtitleAlignment.middleLeft.verticalRegion == .middle)
        #expect(SubtitleAlignment.middleCenter.verticalRegion == .middle)
        #expect(SubtitleAlignment.middleRight.verticalRegion == .middle)
    }

    @Test func verticalRegion_topRow() {
        #expect(SubtitleAlignment.topLeft.verticalRegion == .top)
        #expect(SubtitleAlignment.topCenter.verticalRegion == .top)
        #expect(SubtitleAlignment.topRight.verticalRegion == .top)
    }
}

// MARK: - ASSParserPositioningTests

@MainActor
struct ASSParserPositioningTests {
    @Test func extractsAlignmentTag() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\an8}Top center text
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].alignment == .topCenter)
        #expect(cues[0].text == "Top center text")
    }

    @Test func extractsAllAlignmentValues() {
        for value in 1 ... 9 {
            let content = """
            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,{\\an\(value)}Test
            """

            let cues = ASSParser.parse(content)
            #expect(cues.count == 1)
            #expect(cues[0].alignment == SubtitleAlignment(rawValue: value))
        }
    }

    @Test func extractsPositionTag() {
        let content = """
        [Script Info]
        PlayResX: 1920
        PlayResY: 1080

        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\pos(960,540)}Centered
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].position != nil)
        #expect(cues[0].position?.x == 960.0 / 1920.0)
        #expect(cues[0].position?.y == 540.0 / 1080.0)
    }

    @Test func positionNormalizesWithDefaultPlayRes() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\pos(192,144)}Center
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].position != nil)
        // Default PlayRes: 384x288
        #expect(cues[0].position?.x == 192.0 / 384.0)
        #expect(cues[0].position?.y == 144.0 / 288.0)
    }

    @Test func styleAlignmentInheritance() {
        let content = """
        [Script Info]
        Title: Test

        [V4+ Styles]
        Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
        Style: TopStyle,Arial,20,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,2,8,10,10,10,1

        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,TopStyle,,0,0,0,,Inherited top
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].alignment == .topCenter)
    }

    @Test(arguments: [
        (1, SubtitleAlignment.bottomLeft), (2, .bottomCenter), (3, .bottomRight),
        (5, .topLeft), (6, .topCenter), (7, .topRight),
        (9, .middleLeft), (10, .middleCenter), (11, .middleRight),
    ])
    func readsLegacySSAStyleAlignment(value: Int, expected: SubtitleAlignment) {
        let content = """
        [V4 Styles]
        Format: Name, Alignment
        Style: Default,\(value)

        [Events]
        Dialogue: Marked=0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Text
        """

        #expect(ASSParser.parse(content).map(\.alignment) == [expected])
    }

    @Test(arguments: 1 ... 9)
    func readsASSStyleAlignmentAsNumpadValue(value: Int) {
        let content = """
        [V4+ Styles]
        Format: Name, Alignment
        Style: Default,\(value)

        [Events]
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Text
        """

        #expect(ASSParser.parse(content).map(\.alignment) == [SubtitleAlignment(rawValue: value)])
    }

    @Test func inlineAlignmentOverridesStyle() {
        let content = """
        [V4+ Styles]
        Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
        Style: TopStyle,Arial,20,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,2,8,10,10,10,1

        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,TopStyle,,0,0,0,,{\\an2}Override to bottom
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].alignment == .bottomCenter)
    }

    @Test func noAlignmentDefaultsToNil() {
        let content = """
        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,Plain text
        """

        let cues = ASSParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].alignment == nil)
        #expect(cues[0].position == nil)
    }

    @Test func srtCuesHaveNilAlignment() {
        let content = """
        1
        00:00:01,000 --> 00:00:04,000
        Regular SRT
        """

        let cues = SRTParser.parse(content)

        #expect(cues.count == 1)
        #expect(cues[0].alignment == nil)
        #expect(cues[0].position == nil)
    }
}

@Test func nestedCuesRevealTheLongerCueAgain() {
    let cues = VTTParser.parse("WEBVTT\n\n00:03.000 --> 00:04.000\nShort\n\n00:01.000 --> 00:10.000\nLong")
    #expect(cues.map(\.id) == [1, 0])
    #expect(SubtitleCue.activeCue(in: cues, at: 3)?.text == "Short")
    #expect(SubtitleCue.activeCue(in: cues, at: 4)?.text == "Long")
    #expect(SubtitleCue.activeCue(in: cues, at: 10) == nil)
}
