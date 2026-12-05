import Foundation

/// Where programs live between launches. The phone owns editing, so the
/// interface stays deliberately small: list, read one, save, delete.
///
/// `throws` is part of the contract even though the in-memory store cannot
/// fail. The file store that comes next can, and callers should not have to
/// change when it arrives.
public protocol ProgramStore: Sendable {
    func programs() async throws -> [Program]
    func program(id: UUID) async throws -> Program?
    func save(_ program: Program) async throws
    func delete(id: UUID) async throws

    /// Moves a program to `index` in the list. An out-of-range index clamps
    /// to the ends, and an unknown id does nothing. Order is the only thing a
    /// move changes, so `updatedAt` is left alone.
    func move(id: UUID, to index: Int) async throws
}

extension Array where Element == Program {
    /// Shared by the stores so both of them agree on what a move means.
    mutating func moveProgram(id: UUID, to index: Int) {
        guard let source = firstIndex(where: { $0.id == id }) else { return }

        let destination = Swift.min(Swift.max(index, 0), count - 1)
        guard source != destination else { return }

        insert(remove(at: source), at: destination)
    }
}

public extension ProgramStore {
    /// Fills an empty library with editable copies of the starter programs.
    ///
    /// Returns the library as it stands after the call. A store that already
    /// holds a program is left alone, so a first launch cannot overwrite real
    /// work with samples.
    @discardableResult
    func seedIfEmpty(now: Date = .now) async throws -> [Program] {
        let existing = try await programs()
        guard existing.isEmpty else { return existing }

        var seeded: [Program] = []
        for sample in SamplePrograms.all {
            let copy = sample.editableCopy(named: sample.name, now: now)
            try await save(copy)
            seeded.append(copy)
        }
        return seeded
    }
}

/// Keeps programs in memory for previews, tests, and the first iPhone build.
/// Insertion order is preserved so a list does not reshuffle under the user.
public actor InMemoryProgramStore: ProgramStore {
    private var items: [Program]

    public init(programs: [Program] = []) {
        var seen: Set<UUID> = []
        // Two programs with the same id are the same program. Keep the first.
        self.items = programs.filter { seen.insert($0.id).inserted }
    }

    public func programs() -> [Program] {
        items
    }

    public func program(id: UUID) -> Program? {
        items.first { $0.id == id }
    }

    public func save(_ program: Program) {
        if let index = items.firstIndex(where: { $0.id == program.id }) {
            items[index] = program
        } else {
            items.append(program)
        }
    }

    public func delete(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public func move(id: UUID, to index: Int) {
        items.moveProgram(id: id, to: index)
    }
}
