import Foundation
import Testing
@testable import WristCoachKit

@Suite("FakeWorkoutTransport")
struct FakeWorkoutTransportTests {
    private func sample(_ bpm: Double, at offset: TimeInterval = 0) -> WorkoutEvent {
        .heartRate(HeartRateSample(bpm: bpm, timestamp: Date(timeIntervalSince1970: 1_760_000_000 + offset)))
    }

    private func collect(_ count: Int, from stream: AsyncStream<WorkoutEvent>) async -> [WorkoutEvent] {
        var received: [WorkoutEvent] = []
        for await event in stream {
            received.append(event)
            if received.count == count {
                break
            }
        }
        return received
    }

    @Test("sent events reach the incoming stream in order")
    func sendsArriveInOrder() async throws {
        let transport = FakeWorkoutTransport()
        let stream = transport.incomingEvents()

        try await transport.send(sample(120))
        try await transport.send(sample(130, at: 1))

        let received = await collect(2, from: stream)
        #expect(received == [sample(120), sample(130, at: 1)])
        #expect(await transport.delivered == received)
    }

    @Test("a scripted drop silently loses the event instead of delivering it")
    func droppedSendIsNeverDelivered() async throws {
        let transport = FakeWorkoutTransport()
        let stream = transport.incomingEvents()

        await transport.dropNextSends(1)
        try await transport.send(sample(120))
        try await transport.send(sample(130, at: 1))

        let received = await collect(1, from: stream)
        #expect(received == [sample(130, at: 1)])
        #expect(await transport.delivered == received)
    }

    @Test("a scripted send failure throws and delivers nothing")
    func sendFailurePropagates() async {
        let transport = FakeWorkoutTransport()
        await transport.failNextSend()

        do {
            try await transport.send(sample(120))
            Issue.record("Expected sendFailed")
        } catch let error as FakeWorkoutTransport.ScriptedFailure {
            #expect(error == .sendFailed)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let delivered = await transport.delivered
        #expect(delivered.isEmpty)
    }

    @Test("a delivery delay holds the event back before it arrives")
    func deliveryDelayIsHonored() async throws {
        let transport = FakeWorkoutTransport()
        let stream = transport.incomingEvents()
        await transport.setDeliveryDelay(.milliseconds(100))

        let started = Date()
        try await transport.send(sample(120))
        let elapsed = Date().timeIntervalSince(started)

        #expect(elapsed >= 0.1)
        let received = await collect(1, from: stream)
        #expect(received == [sample(120)])
    }

    @Test("link state changes are observed starting from the initial state")
    func linkStateTransitionsAreObserved() async {
        let transport = FakeWorkoutTransport(linkState: .connected)
        let stream = transport.linkStateChanges()

        await transport.setLinkState(.degraded)
        await transport.setLinkState(.offline)
        await transport.setLinkState(.connected)

        var observed: [LinkState] = []
        for await state in stream {
            observed.append(state)
            if observed.count == 4 {
                break
            }
        }
        #expect(observed == [.connected, .degraded, .offline, .connected])
        #expect(await transport.linkState == .connected)
    }

    @Test("an offline send queues instead of delivering")
    func offlineSendQueues() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)

        try await transport.send(sample(120))
        try await transport.send(sample(130, at: 1))

        #expect(await transport.queuedEvents == [sample(120), sample(130, at: 1)])
        let delivered = await transport.delivered
        #expect(delivered.isEmpty)
    }

    @Test("flushing while still offline is a no-op that keeps the queue")
    func flushWhileOfflineKeepsQueue() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)

        try await transport.send(sample(120))
        try await transport.flushQueuedEvents()

        #expect(await transport.queuedEvents == [sample(120)])
        let delivered = await transport.delivered
        #expect(delivered.isEmpty)
    }

    @Test("flush after reconnect delivers the offline queue in order")
    func flushAfterReconnectDeliversQueueInOrder() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let stream = transport.incomingEvents()

        try await transport.send(sample(120))
        try await transport.send(sample(130, at: 1))
        await transport.setLinkState(.connected)
        try await transport.flushQueuedEvents()

        let received = await collect(2, from: stream)
        #expect(received == [sample(120), sample(130, at: 1)])
        #expect(await transport.queuedEvents.isEmpty)
        #expect(await transport.delivered == received)
    }

    @Test("a live send after reconnect catches up the queue first")
    func liveSendCatchesUpQueuedEventsFirst() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let stream = transport.incomingEvents()

        try await transport.send(sample(120))
        await transport.setLinkState(.connected)
        try await transport.send(sample(130, at: 1))

        let received = await collect(2, from: stream)
        #expect(received == [sample(120), sample(130, at: 1)])
        #expect(await transport.queuedEvents.isEmpty)
    }

    @Test("replay delivers a recorded fixture stream in order")
    func replayDeliversRecordedStream() async throws {
        let fixtureData = try #require(
            Bundle.module.url(forResource: "recorded-session", withExtension: "json", subdirectory: "fixtures")
        )
        let recorded = try WorkoutEventCodec.decodeStream(Data(contentsOf: fixtureData))
        let transport = FakeWorkoutTransport()
        let stream = transport.incomingEvents()

        try await transport.replay(recorded)

        let received = await collect(recorded.count, from: stream)
        #expect(received == recorded)
        #expect(await transport.delivered == recorded)
    }

    @Test("replay honors a scripted delivery delay")
    func replayHonorsDeliveryDelay() async throws {
        let transport = FakeWorkoutTransport()
        let stream = transport.incomingEvents()
        await transport.setDeliveryDelay(.milliseconds(50))

        try await transport.replay([sample(120), sample(130, at: 1)])

        let received = await collect(2, from: stream)
        #expect(received == [sample(120), sample(130, at: 1)])
    }
}
