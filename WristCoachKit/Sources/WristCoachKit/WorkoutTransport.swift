import Foundation

public protocol TransportService: Sendable {
    var linkState: LinkState { get async }
    func send(_ event: WorkoutEvent) async throws
    func incomingEvents() -> AsyncStream<WorkoutEvent>
    func linkStateChanges() -> AsyncStream<LinkState>
    func flushQueuedEvents() async throws
}

public actor FakeWorkoutTransport: TransportService {
    public enum ScriptedFailure: Error, Equatable, Sendable {
        case sendFailed
    }

    private let eventStream: AsyncStream<WorkoutEvent>
    private let eventContinuation: AsyncStream<WorkoutEvent>.Continuation
    private let linkStream: AsyncStream<LinkState>
    private let linkContinuation: AsyncStream<LinkState>.Continuation

    private var link: LinkState
    private var queue: [WorkoutEvent] = []
    private var deliveredEvents: [WorkoutEvent] = []
    private var dropsRemaining = 0
    private var deliveryDelay: Duration = .zero
    private var pendingFailure: ScriptedFailure?

    public init(linkState: LinkState = .connected) {
        self.link = linkState
        (eventStream, eventContinuation) = AsyncStream.makeStream(
            of: WorkoutEvent.self,
            bufferingPolicy: .unbounded
        )
        (linkStream, linkContinuation) = AsyncStream.makeStream(
            of: LinkState.self,
            bufferingPolicy: .unbounded
        )
        linkContinuation.yield(linkState)
    }

    public var linkState: LinkState {
        link
    }

    public var queuedEvents: [WorkoutEvent] {
        queue
    }

    public var delivered: [WorkoutEvent] {
        deliveredEvents
    }

    public func send(_ event: WorkoutEvent) async throws {
        if let failure = pendingFailure {
            pendingFailure = nil
            throw failure
        }
        guard link != .offline else {
            queue.append(event)
            return
        }
        try await deliverQueuedCatchUp()
        if dropsRemaining > 0 {
            dropsRemaining -= 1
            return
        }
        try await deliver(event)
    }

    public nonisolated func incomingEvents() -> AsyncStream<WorkoutEvent> {
        eventStream
    }

    public nonisolated func linkStateChanges() -> AsyncStream<LinkState> {
        linkStream
    }

    public func flushQueuedEvents() async throws {
        guard link != .offline else { return }
        let catchUp = queue
        queue = []
        for event in catchUp {
            try await deliver(event)
        }
    }

    public func setLinkState(_ state: LinkState) {
        link = state
        linkContinuation.yield(state)
    }

    public func dropNextSends(_ count: Int = 1) {
        dropsRemaining = count
    }

    public func setDeliveryDelay(_ delay: Duration) {
        deliveryDelay = delay
    }

    public func failNextSend() {
        pendingFailure = .sendFailed
    }

    public func replay(_ events: [WorkoutEvent]) async throws {
        for event in events {
            try await deliver(event)
        }
    }

    private func deliverQueuedCatchUp() async throws {
        let catchUp = queue
        queue = []
        for event in catchUp {
            try await deliver(event)
        }
    }

    private func deliver(_ event: WorkoutEvent) async throws {
        if deliveryDelay > .zero {
            try await Task.sleep(for: deliveryDelay)
        }
        deliveredEvents.append(event)
        eventContinuation.yield(event)
    }
}
