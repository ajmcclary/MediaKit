import Foundation
import MediaKit
import Testing

@MainActor
struct FileValidatorTests {
    private let allowedExtensions: Set<String> = ["wav", "mp3", "flac"]
    private let maxFileSize: Int64 = 500 * 1024 * 1024

    private func tempFileURL(name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(name)
    }

    private func createTempFile(name: String, size: Int) throws -> URL {
        let url = tempFileURL(name: name)
        let data = Data(repeating: 0xFF, count: size)
        try data.write(to: url)
        return url
    }

    private func removeTempFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Tests

    @Test func validFile_returnsSuccess() throws {
        let url = try createTempFile(name: "test-valid.wav", size: 100)
        defer { removeTempFile(at: url) }

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: maxFileSize
        )

        #expect(result.isValid)
        #expect(result.issues.count == 1)
        #expect(result.issues[0].severity == .success)
        #expect(result.fileName == "test-valid.wav")
        #expect(result.fileExtension == "wav")
        #expect(result.fileSize == 100)
    }

    @Test func unsupportedExtension_returnsError() throws {
        let url = try createTempFile(name: "test-bad.xyz", size: 100)
        defer { removeTempFile(at: url) }

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: maxFileSize
        )

        #expect(!result.isValid)
        #expect(result.errorCount == 1)
        #expect(result.issues.contains { $0.title == "Unsupported file type" })
    }

    @Test func exceedsMaxSize_returnsError() throws {
        let url = try createTempFile(name: "test-big.wav", size: 1)
        defer { removeTempFile(at: url) }

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: 0
        )

        #expect(!result.isValid)
        #expect(result.issues.contains { $0.title.contains("exceeds") })
    }

    @Test func emptyFile_withValidExtension_returnsSuccess() {
        // A zero-byte file with a valid extension passes validation because
        // the readability check is only performed when fileSize > 0.
        let url = tempFileURL(name: "test-empty.wav")
        FileManager.default.createFile(atPath: url.path, contents: Data(), attributes: nil)
        defer { removeTempFile(at: url) }

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: maxFileSize
        )

        #expect(result.isValid)
        #expect(result.fileSize == 0)
    }

    @Test func inaccessibleFile_returnsError() {
        let url = tempFileURL(name: "nonexistent-\(UUID()).wav")

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: maxFileSize
        )

        #expect(!result.isValid)
        #expect(result.issues.contains { $0.title == "Cannot read file" })
    }

    @Test func multipleIssues_collectsAll() throws {
        let url = try createTempFile(name: "test-multi.xyz", size: 10)
        defer { removeTempFile(at: url) }

        let result = FileValidator.validate(
            url: url,
            allowedExtensions: allowedExtensions,
            maxFileSize: 0
        )

        #expect(!result.isValid)
        #expect(result.errorCount >= 2)
    }

    @Test func computedProperties_warningOnly() {
        let result = FileValidationResult(
            id: UUID(),
            fileName: "test.wav",
            fileSize: 100,
            fileExtension: "wav",
            issues: [
                ValidationIssue(id: UUID(), severity: .warning, title: "Warn", detail: "A warning"),
            ]
        )

        #expect(result.isValid)
        #expect(result.hasWarnings)
        #expect(result.errorCount == 0)
        #expect(result.warningCount == 1)
    }

    @Test func computedProperties_mixedSeverities() {
        let result = FileValidationResult(
            id: UUID(),
            fileName: "test.wav",
            fileSize: 100,
            fileExtension: "wav",
            issues: [
                ValidationIssue(id: UUID(), severity: .error, title: "Err", detail: "An error"),
                ValidationIssue(id: UUID(), severity: .warning, title: "Warn", detail: "A warning"),
                ValidationIssue(id: UUID(), severity: .success, title: "OK", detail: "A success"),
            ]
        )

        #expect(!result.isValid)
        #expect(result.hasWarnings)
        #expect(result.errorCount == 1)
        #expect(result.warningCount == 1)
    }
}
