import Foundation

/// Stateless file validator that checks extension, size, and readability.
///
/// Clients provide their own allowed extensions and size limits. For example:
/// ```swift
/// let result = FileValidator.validate(
///     url: fileURL,
///     allowedExtensions: ["wav", "mp3", "flac"],
///     maxFileSize: 500 * 1024 * 1024
/// )
/// ```
public nonisolated enum FileValidator: Sendable {
    /// Validates a file at the given URL against the provided constraints.
    ///
    /// Checks are performed in order:
    /// 1. File accessibility (can read attributes)
    /// 2. Extension membership in `allowedExtensions`
    /// 3. File size against `maxFileSize`
    /// 4. Readability (first 12 bytes via FileHandle)
    ///
    /// - Parameters:
    ///   - url: The file URL to validate.
    ///   - allowedExtensions: Lowercase file extensions to accept (e.g. `["wav", "mp3"]`).
    ///   - maxFileSize: Maximum file size in bytes.
    /// - Returns: A ``FileValidationResult`` containing file metadata and any issues found.
    public static func validate(
        url: URL,
        allowedExtensions: Set<String>,
        maxFileSize: Int64
    ) -> FileValidationResult {
        let fileName = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        var issues: [ValidationIssue] = []

        // File size
        let fileSize: Int64
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int64
        {
            fileSize = size
        } else {
            fileSize = 0
            issues.append(ValidationIssue(
                id: UUID(),
                severity: .error,
                title: "Cannot read file",
                detail: "The file could not be accessed. Check that you have read permissions."
            ))
            return FileValidationResult(
                id: UUID(),
                fileName: fileName,
                fileSize: 0,
                fileExtension: ext,
                issues: issues
            )
        }

        // Extension check
        if !allowedExtensions.contains(ext) {
            issues.append(ValidationIssue(
                id: UUID(),
                severity: .error,
                title: "Unsupported file type",
                detail: ".\(ext) is not a supported file type. Supported formats: \(allowedExtensions.sorted().joined(separator: ", "))"
            ))
        }

        // Size check
        if fileSize > maxFileSize {
            let sizeStr = ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
            let maxStr = ByteCountFormatter.string(fromByteCount: maxFileSize, countStyle: .file)
            issues.append(ValidationIssue(
                id: UUID(),
                severity: .error,
                title: "File exceeds \(maxStr) limit",
                detail: "Your file is \(sizeStr). Try a smaller file or compress it."
            ))
        }

        // Readability check (verify we can read at least the first few bytes)
        if allowedExtensions.contains(ext), fileSize > 0 {
            if let handle = try? FileHandle(forReadingFrom: url) {
                let headerData = handle.readData(ofLength: 12)
                try? handle.close()
                if headerData.isEmpty {
                    issues.append(ValidationIssue(
                        id: UUID(),
                        severity: .warning,
                        title: "File may be empty",
                        detail: "The file exists but contains no readable data."
                    ))
                }
            }
        }

        // If no errors, add a success issue
        if issues.isEmpty {
            issues.append(ValidationIssue(
                id: UUID(),
                severity: .success,
                title: "File is valid",
                detail: "Ready for upload."
            ))
        }

        return FileValidationResult(
            id: UUID(),
            fileName: fileName,
            fileSize: fileSize,
            fileExtension: ext,
            issues: issues
        )
    }
}
