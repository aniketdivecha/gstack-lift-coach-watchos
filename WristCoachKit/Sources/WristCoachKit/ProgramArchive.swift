import Foundation

public enum ProgramArchiveError: Error, Equatable {
    case unsupportedVersion(Int)
    case invalidProgram([ProgramValidationIssue])
}

/// A program packaged for moving between devices.
///
/// The JSON store on disk is private to the store. This is the file a person
/// can send to a friend or keep as a backup. The version travels with the
/// program so a future format can be refused instead of half-read, and the
/// program is validated on the way in so a hand-edited file cannot land in
/// the library broken.
public struct ProgramArchive: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public let version: Int
    public let program: Program

    public init(program: Program, version: Int = currentVersion) {
        self.version = version
        self.program = program
    }

    /// Encodes with sorted keys so two exports of the same program match.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> Program {
        let archive = try JSONDecoder().decode(ProgramArchive.self, from: data)

        guard archive.version == currentVersion else {
            throw ProgramArchiveError.unsupportedVersion(archive.version)
        }

        guard archive.program.isValid else {
            throw ProgramArchiveError.invalidProgram(archive.program.validationIssues)
        }

        return archive.program
    }
}
