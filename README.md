# MediaKit

File validation and subtitle parsing for Swift apps. Foundation only, no other dependency.

- **`FileValidator`** checks a file against the extensions and size limit you pass and returns a
  `FileValidationResult` that lists each `ValidationIssue` as an error or a warning.
- **`SRTParser`**, **`VTTParser`** and **`ASSParser`** each turn subtitle text into `[SubtitleCue]`. A cue has a start
  and end time in seconds, its text, and for formats that carry them an alignment and a position.
- **`SubtitleCue.activeCue(in:at:)`** finds the cue to show at a playback time.
- **`ParseableSubtitleFormat`** lists the formats that can be parsed and their file extensions.

## Requirements

- Swift 6.3+ (Swift 6 language mode)
- macOS 15+, iOS 18+, visionOS 2+, tvOS 18+, watchOS 11+

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/ajmcclary/MediaKit.git", from: "1.0.0"),
],
targets: [
    .target(
        name: "MyFeature",
        dependencies: [
            .product(name: "MediaKit", package: "MediaKit"),
        ]
    ),
]
```

## Usage

```swift
import MediaKit

let srt = """
1
00:00:01,000 --> 00:00:04,000
Hello, world!

2
00:00:05,500 --> 00:00:08,200
Second line here.
"""

let cues = SRTParser.parse(srt)
cues[0].text                                     // "Hello, world!"
SubtitleCue.activeCue(in: cues, at: 6.0)?.text   // "Second line here."
```

A malformed cue is skipped and the rest of the file still parses. Here the first cue has an unreadable start time:

```swift
import MediaKit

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
cues.count          // 1
cues[0].startTime   // 2.5
cues[0].endTime     // 4.25
cues[0].text        // "Café ☕️\nこんにちは"
```

The parsers do not throw or report skipped cues. An empty result means that nothing was readable, or that a required
`WEBVTT` header or `[Events]` section is missing. They read timing and text, not every feature of each format:

| Parser | Timestamps | Removed from text | Not supported |
| --- | --- | --- | --- |
| `SRTParser` | `HH:MM:SS,mmm` | `<…>` tags | Coordinates after the end time (the cue is skipped) |
| `VTTParser` | `HH:MM:SS.mmm` or `MM:SS.mmm` | `<…>` tags, including speaker names | Styles, regions and cue settings (ignored) |
| `ASSParser` | `H:MM:SS.cc` | `{\…}` override blocks | Reordered event fields, and styling other than alignment and `\pos` |

All times are returned in seconds, and cues are sorted by start time.

Validating a file before an upload:

```swift
let result = FileValidator.validate(
    url: fileURL,
    allowedExtensions: ["wav", "mp3", "flac"],
    maxFileSize: 500 * 1024 * 1024
)
if !result.isValid {
    // result.issues says why
}
```

## Testing

```bash
swift test
```

## License

MIT. See [LICENSE](LICENSE).
