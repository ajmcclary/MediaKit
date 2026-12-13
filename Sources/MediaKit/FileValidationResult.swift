import Foundation

// MARK: - FileValidationResult

/// The result of validating a file for upload, containing file metadata and any issues found.
public nonisolated struct FileValidationResult: Equatable, Identifiable, Sendable {
    /// Unique identifier for this validation result.
    public let id: UUID
    /// The name of the validated file.
    public let fileName: String
    /// The file size in bytes.
    public let fileSize: Int64
    /// The file's extension (e.g. "wav", "mp3").
    public let fileExtension: String
    /// Validation findings, which may include successes, warnings, and errors.
    public let issues: [ValidationIssue]

    /// Creates a file validation result.
    /// - Parameters:
    ///   - id: Unique identifier for this result.
    ///   - fileName: The name of the validated file.
    ///   - fileSize: The file size in bytes.
    ///   - fileExtension: The file's extension.
    ///   - issues: Validation findings.
    public init(id: UUID, fileName: String, fileSize: Int64, fileExtension: String, issues: [ValidationIssue]) {
        self.id = id
        self.fileName = fileName
        self.fileSize = fileSize
        self.fileExtension = fileExtension
        self.issues = issues
    }

    /// `true` when no issues have error severity.
    public var isValid: Bool {
        !issues.contains { $0.severity == .error }
    }

    /// `true` when at least one issue has warning severity.
    public var hasWarnings: Bool {
        issues.contains { $0.severity == .warning }
    }

    /// The number of issues with error severity.
    public var errorCount: Int {
        issues.count { $0.severity == .error }
    }

    /// The number of issues with warning severity.
    public var warningCount: Int {
        issues.count { $0.severity == .warning }
    }
}

// MARK: - ValidationIssue

/// A single validation finding with severity, title, and detail message.
public nonisolated struct ValidationIssue: Equatable, Identifiable, Sendable {
    /// Unique identifier for this issue.
    public let id: UUID
    /// The severity level of this finding.
    public let severity: Severity
    /// A short description of the issue (e.g. "Unsupported format").
    public let title: String
    /// A detailed explanation of the issue.
    public let detail: String

    /// Creates a validation issue.
    /// - Parameters:
    ///   - id: Unique identifier for this issue.
    ///   - severity: The severity level.
    ///   - title: A short description of the issue.
    ///   - detail: A detailed explanation.
    public init(id: UUID, severity: Severity, title: String, detail: String) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
    }

    /// The severity level of a validation finding.
    public nonisolated enum Severity: Equatable, Sendable {
        /// The check passed successfully.
        case success
        /// A non-blocking concern that may warrant attention.
        case warning
        /// A blocking issue that prevents the file from being accepted.
        case error
    }
}
