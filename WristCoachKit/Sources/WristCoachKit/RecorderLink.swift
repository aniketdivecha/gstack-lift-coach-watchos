import Foundation

public struct RecorderStatus: Equatable, Sendable {
    public var linkState: LinkState
    public var pendingCount: Int
    public var currentBPM: Double?
    public var currentReps: Int?
    public var currentPhase: SessionPhase?
    public var currentExercise: String?

    public init(
        linkState: LinkState = .offline,
        pendingCount: Int = 0,
        currentBPM: Double? = nil,
        currentReps: Int? = nil,
        currentPhase: SessionPhase? = nil,
        currentExercise: String? = nil
    ) {
        self.linkState = linkState
        self.pendingCount = pendingCount
        self.currentBPM = currentBPM
        self.currentReps = currentReps
        self.currentPhase = currentPhase
        self.currentExercise = currentExercise
    }
}

public actor RecorderLink {
    private let transport: TransportService?
    private let capacity: Int
    private var pending: [WorkoutEvent] = []
    private var status: RecorderStatus
    private var statusContinuation: AsyncStream<RecorderStatus>.Continuation
    private var linkTask: Task<Void, Never>?
    private var isPumping = false

    public init(transport: TransportService?, capacity: Int = 2000) {
        self.transport = transport
        self.capacity = max(capacity, 1)
        self.status = RecorderStatus()
        (self.statusStream, self.statusContinuation) = AsyncStream.makeStream(
            of: RecorderStatus.self,
            bufferingPolicy: .unbounded
        )
    }

    public let statusStream: AsyncStream<RecorderStatus>

    public func start() {
        guard linkTask == nil, let transport else { return }
        linkTask = Task { [weak self] in
            for await state in transport.linkStateChanges() {
                await self?.handleLinkChange(state)
            }
        }
    }

    public func currentStatus() -> RecorderStatus {
        status
    }

    public func pendingEvents() -> [WorkoutEvent] {
        pending
    }

    public func record(_ event: WorkoutEvent) async {
        apply(event)
        await flushPending()
    }

    public func reconcile() async {
        await flushPending()
    }

    private func handleLinkChange(_ state: LinkState) {
        status.linkState = state
        emit()
        if state == .connected {
            Task { await flushPending() }
        }
    }

    private func flushPending() async {
        guard !isPumping, let transport else { return }
        isPumping = true
        await drain(transport)
        isPumping = false
    }

    private func apply(_ event: WorkoutEvent) {
        switch event {
        case .heartRate(let sample):
            status.currentBPM = sample.bpm
        case .rep(let rep):
            status.currentReps = rep.cumulativeCount
        case .state(let state):
            status.currentPhase = state.phase
            if let exercise = state.exerciseName {
                status.currentExercise = exercise
            }
        }
        append(event)
        status.pendingCount = pending.count
        emit()
    }

    private func append(_ event: WorkoutEvent) {
        guard pending.count >= capacity else {
            pending.append(event)
            return
        }
        if let heartRateIndex = pending.firstIndex(where: {
            if case .heartRate = $0 { return true } else { return false }
        }) {
            pending.remove(at: heartRateIndex)
        } else {
            pending.removeFirst()
        }
        pending.append(event)
    }

    private func drain(_ transport: TransportService) async {
        while !pending.isEmpty {
            let state = await transport.linkState
            if state != status.linkState {
                status.linkState = state
                emit()
            }
            guard state != .offline else { return }
            do {
                try await transport.send(pending[0])
            } catch {
                return
            }
            pending.removeFirst()
            status.pendingCount = pending.count
            emit()
        }
    }

    private func emit() {
        statusContinuation.yield(status)
    }
}
