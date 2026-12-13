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
