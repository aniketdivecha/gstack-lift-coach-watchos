import Foundation
import Testing
@testable import WristCoachKit

@Suite("RecorderLink")
struct RecorderLinkTests {
    private func heartRate(_ bpm: Double, at offset: TimeInterval = 0) -> WorkoutEvent {
        .heartRate(HeartRateSample(bpm: bpm, timestamp: Date(timeIntervalSince1970: 1_760_000_000 + offset)))
    }

    private func rep(_ count: Int, at offset: TimeInterval = 0) -> WorkoutEvent {
        .rep(RepEvent(cumulativeCount: count, timestamp: Date(timeIntervalSince1970: 1_760_000_000 + offset)))
    }

    private func state(_ phase: SessionPhase, exercise: String? = nil) -> WorkoutEvent {
        .state(SessionStateEvent(phase: phase, exerciseName: exercise))
    }

    @Test("a connected link delivers recorded events in order and keeps nothing pending")
    func connectedRecordingDeliversImmediately() async throws {
        let transport = FakeWorkoutTransport()
        let link = RecorderLink(transport: transport)
        await link.start()

        await link.record(heartRate(120))
        await link.record(rep(3, at: 1))

        let delivered = await transport.delivered
        #expect(delivered == [heartRate(120), rep(3, at: 1)])
        let status = await link.currentStatus()
        #expect(status.pendingCount == 0)
        #expect(status.currentBPM == 120)
        #expect(status.currentReps == 3)
    }

    @Test("an offline link buffers events and reconciles them in order on reconnect")
    func offlineBufferReconcilesOnReconnect() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let link = RecorderLink(transport: transport)
        await link.start()

        await link.record(heartRate(120))
        await link.record(rep(1, at: 1))
        await link.record(state(.running, exercise: "Bench Press"))

        #expect(await transport.delivered.isEmpty)
        #expect(await link.pendingEvents() == [heartRate(120), rep(1, at: 1), state(.running, exercise: "Bench Press")])

        await transport.setLinkState(.connected)
        await link.reconcile()

        let delivered = await transport.delivered
        #expect(delivered == [heartRate(120), rep(1, at: 1), state(.running, exercise: "Bench Press")])
        #expect(await link.pendingEvents().isEmpty)
        let status = await link.currentStatus()
        #expect(status.pendingCount == 0)
        #expect(status.linkState == .connected)
    }

    @Test("reconciliation sends nothing while the link is still offline")
    func reconcileWhileOfflineIsANoOp() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let link = RecorderLink(transport: transport)
        await link.start()

        await link.record(rep(1))
        await link.reconcile()

        #expect(await transport.delivered.isEmpty)
        #expect(await link.pendingEvents() == [rep(1)])
    }

    @Test("a failed send while degraded keeps the event buffered and retries on the next record")
    func failedSendRetriesOnNextRecord() async throws {
        let transport = FakeWorkoutTransport(linkState: .degraded)
        let link = RecorderLink(transport: transport)
        await link.start()
        await transport.failNextSend()

        await link.record(heartRate(120))
        #expect(await transport.delivered.isEmpty)
        #expect(await link.pendingEvents() == [heartRate(120)])

        await link.record(rep(2, at: 1))

        let delivered = await transport.delivered
        #expect(delivered == [heartRate(120), rep(2, at: 1)])
        #expect(await link.pendingEvents().isEmpty)
    }

    @Test("a full buffer drops the oldest heart-rate sample before rep or state events")
    func fullBufferDropsHeartRateFirst() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let link = RecorderLink(transport: transport, capacity: 3)
        await link.start()

        await link.record(heartRate(120))
        await link.record(rep(1, at: 1))
        await link.record(heartRate(130, at: 2))
        await link.record(heartRate(140, at: 3))

        #expect(await link.pendingEvents() == [rep(1, at: 1), heartRate(130, at: 2), heartRate(140, at: 3)])
    }

    @Test("a full buffer without heart-rate samples drops the oldest event")
    func fullBufferDropsOldestWhenNoHeartRate() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let link = RecorderLink(transport: transport, capacity: 2)
        await link.start()

        await link.record(rep(1))
        await link.record(rep(2, at: 1))
        await link.record(rep(3, at: 2))

        #expect(await link.pendingEvents() == [rep(2, at: 1), rep(3, at: 2)])
    }

    @Test("a missing transport records everything locally as standalone-degraded")
    func missingTransportRecordsLocally() async throws {
        let link = RecorderLink(transport: nil)
        await link.start()

        await link.record(rep(4, at: 5))

        let status = await link.currentStatus()
        #expect(status.linkState == .offline)
        #expect(status.pendingCount == 1)
        #expect(status.currentReps == 4)
        #expect(await link.pendingEvents() == [rep(4, at: 5)])
    }

    @Test("the status stream reflects recorded state and link transitions")
    func statusStreamTracksRecorderState() async throws {
        let transport = FakeWorkoutTransport(linkState: .offline)
        let link = RecorderLink(transport: transport)
        await link.start()
        let stream = await link.statusStream

        await link.record(rep(2))
        await transport.setLinkState(.connected)

        var statuses: [RecorderStatus] = []
        for await status in stream {
            statuses.append(status)
            if status.linkState == .connected, status.currentReps == 2, status.pendingCount == 0 {
                break
            }
        }

        #expect(statuses.first?.linkState == .offline)
        #expect(statuses.contains { $0.currentReps == 2 && $0.pendingCount == 1 })
        #expect(statuses.last == RecorderStatus(
            linkState: .connected,
            pendingCount: 0,
            currentReps: 2
        ))
    }

    @Test("a state event updates the current phase and exercise in status")
    func stateEventUpdatesStatus() async throws {
        let link = RecorderLink(transport: nil)
        await link.start()

        await link.record(state(.paused, exercise: "Chest Fly"))
        await link.record(state(.running, exercise: "Chest Fly"))

        let status = await link.currentStatus()
        #expect(status.currentPhase == .running)
        #expect(status.currentExercise == "Chest Fly")
    }
}
