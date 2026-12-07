import Foundation
import Testing
@testable import WristCoachKit

@Suite("WorkoutEventCodec")
struct WorkoutEventCodecTests {
    private func fixtureData(_ name: String) throws -> Data {
        let base = name.hasSuffix(".json") ? String(name.dropLast(5)) : name
        let url = try #require(
            Bundle.module.url(forResource: base, withExtension: "json", subdirectory: "fixtures")
        )
        let data = try Data(contentsOf: url)
        return data.drop(while: { $0 == 0x0A || $0 == 0x20 || $0 == 0x09 })
    }

    @Test("heart rate fixture decodes and re-encodes byte for byte")
    func heartRateFixtureRoundTrip() throws {
        let data = try fixtureData("heart-rate-sample.json")

        let event = try WorkoutEventCodec.decode(data)

        guard case .heartRate(let sample) = event else {
            Issue.record("Expected a heart rate sample, got \(event)")
            return
        }
        #expect(sample.bpm == 142.5)
        #expect(sample.timestamp == ISO8601DateFormatter().date(from: "2026-12-03T09:15:00Z"))
        #expect(try WorkoutEventCodec.encode(event) == data)
    }

    @Test("rep fixture decodes and re-encodes byte for byte")
    func repFixtureRoundTrip() throws {
        let data = try fixtureData("rep-event.json")

        let event = try WorkoutEventCodec.decode(data)

        guard case .rep(let rep) = event else {
            Issue.record("Expected a rep event, got \(event)")
            return
        }
        #expect(rep.cumulativeCount == 12)
        #expect(try WorkoutEventCodec.encode(event) == data)
    }

    @Test("session state fixture decodes and re-encodes byte for byte")
    func sessionStateFixtureRoundTrip() throws {
        let data = try fixtureData("session-state-event.json")

        let event = try WorkoutEventCodec.decode(data)

        guard case .state(let state) = event else {
            Issue.record("Expected a session state event, got \(event)")
            return
        }
        #expect(state.phase == .running)
        #expect(state.exerciseName == "Bench Press")
        #expect(try WorkoutEventCodec.encode(event) == data)
    }

    @Test("every event kind survives an encode-decode round trip")
    func allKindsRoundTrip() throws {
        let events: [WorkoutEvent] = [
            .heartRate(HeartRateSample(bpm: 155.25, timestamp: Date(timeIntervalSince1970: 1_760_000_000))),
            .rep(RepEvent(cumulativeCount: 7, timestamp: Date(timeIntervalSince1970: 1_760_000_060))),
            .state(SessionStateEvent(phase: .paused, exerciseName: nil)),
            .state(SessionStateEvent(phase: .ended, exerciseName: "Deadlift"))
        ]

        for event in events {
            let decoded = try WorkoutEventCodec.decode(try WorkoutEventCodec.encode(event))
            #expect(decoded == event)
        }
    }

    @Test("a foreign schema tag is rejected instead of guessed at")
    func foreignSchemaIsRejected() throws {
        let data = try fixtureData("malformed-schema.json")

        #expect(throws: WorkoutEventCodec.CodecError.unknownSchema("someone-elses.event-stream")) {
            try WorkoutEventCodec.decode(data)
        }
    }

    @Test("an unknown event kind is rejected loudly")
    func unknownEventKindIsRejected() throws {
        let data = try fixtureData("malformed-unknown-event.json")

        #expect(throws: WorkoutEventCodec.CodecError.malformedEvent) {
            try WorkoutEventCodec.decode(data)
        }
    }

    @Test("truncated JSON is rejected loudly")
    func truncatedJSONIsRejected() throws {
        let data = try fixtureData("malformed-truncated.json")

        #expect(throws: WorkoutEventCodec.CodecError.malformedEvent) {
            try WorkoutEventCodec.decode(data)
        }
    }

    @Test("empty input is rejected loudly")
    func emptyInputIsRejected() throws {
        #expect(throws: WorkoutEventCodec.CodecError.malformedEvent) {
            try WorkoutEventCodec.decode(Data())
        }
    }

    @Test("recorded session stream round trips in order")
    func recordedStreamRoundTrip() throws {
        let data = try fixtureData("recorded-session.json")

        let events = try WorkoutEventCodec.decodeStream(data)

        #expect(events.count == 4)
        guard case .state(let first) = events.first, case .state(let last) = events.last else {
            Issue.record("Expected the stream to start and end with state events, got \(events)")
            return
        }
        #expect(first.phase == .prepared)
        #expect(last.phase == .ended)
        #expect(try WorkoutEventCodec.encodeStream(events) == data)
    }

    @Test("a non-array payload is rejected as a stream")
    func nonArrayStreamIsRejected() throws {
        let data = try fixtureData("heart-rate-sample.json")

        #expect(throws: WorkoutEventCodec.CodecError.malformedEvent) {
            try WorkoutEventCodec.decodeStream(data)
        }
    }
}
