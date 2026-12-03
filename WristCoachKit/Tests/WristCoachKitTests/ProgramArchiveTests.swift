import Foundation
import Testing
@testable import WristCoachKit

@Suite("ProgramArchive")
struct ProgramArchiveTests {
    @Test("an archive round trips a program")
    func archiveRoundTrips() throws {
        let data = try ProgramArchive(program: SamplePrograms.pushA).encoded()

        #expect(try ProgramArchive.decode(data) == SamplePrograms.pushA)
    }

    @Test("two exports of the same program match")
    func exportsAreStable() throws {
        let first = try ProgramArchive(program: SamplePrograms.legs).encoded()
        let second = try ProgramArchive(program: SamplePrograms.legs).encoded()

        #expect(first == second)
    }

    @Test("a newer archive version is refused")
    func newerVersionIsRefused() throws {
        let data = try ProgramArchive(program: SamplePrograms.pushA, version: 2).encoded()

        do {
            _ = try ProgramArchive.decode(data)
            Issue.record("Expected an unsupported version")
        } catch let error as ProgramArchiveError {
            #expect(error == .unsupportedVersion(2))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("an invalid program is refused on decode")
    func invalidProgramIsRefused() throws {
        let broken = Program(name: "", exercises: [])
        let data = try ProgramArchive(program: broken).encoded()

        do {
            _ = try ProgramArchive.decode(data)
            Issue.record("Expected an invalid program")
        } catch let error as ProgramArchiveError {
            #expect(error == .invalidProgram(broken.validationIssues))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("data that is not an archive throws")
    func garbageThrows() {
        let data = Data("not a program".utf8)

        do {
            _ = try ProgramArchive.decode(data)
            Issue.record("Expected a decoding error")
        } catch {
            // The specific decoding error is JSONDecoder's business.
        }
    }
}
