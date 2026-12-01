import Foundation
import Testing
@testable import WristCoachKit

@Suite("ProgramStore")
struct ProgramStoreTests {
    @Test("a new store is empty")
    func newStoreIsEmpty() async throws {
        let store = InMemoryProgramStore()

        #expect(try await store.programs().isEmpty)
    }

    @Test("saving new programs preserves insertion order")
    func savePreservesInsertionOrder() async throws {
        let store = InMemoryProgramStore()

        try await store.save(SamplePrograms.pushA)
        try await store.save(SamplePrograms.pullA)

        #expect(try await store.programs().map(\.name) == ["Push A", "Pull A"])
    }

    @Test("saving an existing id updates it in place")
    func saveUpdatesInPlace() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.pushA, SamplePrograms.pullA])
        var edited = SamplePrograms.pushA
        edited.name = "Push B"

        try await store.save(edited)

        #expect(try await store.programs().map(\.name) == ["Push B", "Pull A"])
    }

    @Test("deleting a program leaves the others alone")
    func deleteRemovesOnlyTheMatch() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.pushA, SamplePrograms.pullA])

        try await store.delete(id: SamplePrograms.pushA.id)

        #expect(try await store.programs().map(\.name) == ["Pull A"])
    }

    @Test("duplicate ids in the initial list keep the first program")
    func duplicateInitialIdsKeepFirst() async throws {
        var copy = SamplePrograms.legs
        copy.name = "Legs (copy)"
        let store = InMemoryProgramStore(programs: [SamplePrograms.legs, copy])

        #expect(try await store.programs().map(\.name) == ["Legs"])
    }

    @Test("lookup returns the stored program or nil")
    func lookupById() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.legs])

        #expect(try await store.program(id: SamplePrograms.legs.id)?.name == "Legs")
        #expect(try await store.program(id: UUID()) == nil)
    }

    @Test("the in-memory store works through the protocol")
    func worksThroughProtocol() async throws {
        let store: any ProgramStore = InMemoryProgramStore()

        try await store.save(SamplePrograms.legs)

        #expect(try await store.programs().count == 1)
        #expect(try await store.programs().first?.name == "Legs")
    }

    @Test("moving a program reorders the list")
    func moveReorders() async throws {
        let store = InMemoryProgramStore(
            programs: [SamplePrograms.pushA, SamplePrograms.pullA, SamplePrograms.legs]
        )

        try await store.move(id: SamplePrograms.legs.id, to: 0)

        #expect(try await store.programs().map(\.name) == ["Legs", "Push A", "Pull A"])
    }

    @Test("moving past the end puts the program last")
    func movePastTheEndClamps() async throws {
        let store = InMemoryProgramStore(
            programs: [SamplePrograms.pushA, SamplePrograms.pullA, SamplePrograms.legs]
        )

        try await store.move(id: SamplePrograms.pushA.id, to: 99)

        #expect(try await store.programs().map(\.name) == ["Pull A", "Legs", "Push A"])
    }

    @Test("moving an unknown id changes nothing")
    func moveUnknownIdDoesNothing() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.pushA, SamplePrograms.pullA])

        try await store.move(id: UUID(), to: 0)

        #expect(try await store.programs().map(\.name) == ["Push A", "Pull A"])
    }

    @Test("moving a program leaves its timestamp alone")
    func moveKeepsUpdatedAt() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.pushA, SamplePrograms.pullA])

        try await store.move(id: SamplePrograms.pullA.id, to: 0)

        let moved = try await store.program(id: SamplePrograms.pullA.id)
        #expect(moved?.updatedAt == SamplePrograms.pullA.updatedAt)
    }

    @Test("an empty store receives editable starter programs")
    func seedsEmptyStore() async throws {
        let store = InMemoryProgramStore()
        let now = Date(timeIntervalSince1970: 3_000)

        let seeded = try await store.seedIfEmpty(now: now)

        #expect(seeded.map(\.name) == ["Push A", "Pull A", "Legs"])
        #expect(seeded.allSatisfy { $0.isValid })
        #expect(seeded.map(\.id) != SamplePrograms.all.map(\.id))
        #expect(seeded.allSatisfy { $0.createdAt == now })
        #expect(try await store.programs() == seeded)
    }

    @Test("seeding twice keeps the first library")
    func seedingTwiceKeepsTheFirstLibrary() async throws {
        let store = InMemoryProgramStore()
        let first = try await store.seedIfEmpty()
        let second = try await store.seedIfEmpty()

        #expect(second.map(\.id) == first.map(\.id))
        #expect(try await store.programs().count == SamplePrograms.all.count)
    }

    @Test("seeding leaves a non-empty store alone")
    func seedingSkipsNonEmptyStore() async throws {
        let store = InMemoryProgramStore(programs: [SamplePrograms.pushA])

        let library = try await store.seedIfEmpty(now: Date(timeIntervalSince1970: 3_000))

        #expect(library == [SamplePrograms.pushA])
        #expect(try await store.programs() == [SamplePrograms.pushA])
    }
}
