import Foundation

public enum LinkState: String, Codable, Equatable, Sendable {
    case connected
    case degraded
    case offline
}

public enum SessionPhase: String, Codable, Equatable, Sendable {
    case prepared
    case running
    case paused
    case ended
}

public struct HeartRateSample: Codable, Equatable, Sendable {
    public let bpm: Double
    public let timestamp: Date

    public init(bpm: Double, timestamp: Date) {
        self.bpm = bpm
        self.timestamp = timestamp
    }
}

public struct RepEvent: Codable, Equatable, Sendable {
    public let cumulativeCount: Int
    public let timestamp: Date

    public init(cumulativeCount: Int, timestamp: Date) {
        self.cumulativeCount = cumulativeCount
        self.timestamp = timestamp
    }
}

public struct SessionStateEvent: Codable, Equatable, Sendable {
    public let phase: SessionPhase
    public let exerciseName: String?

    public init(phase: SessionPhase, exerciseName: String? = nil) {
        self.phase = phase
        self.exerciseName = exerciseName
    }
}

public enum WorkoutEvent: Codable, Equatable, Sendable {
    case heartRate(HeartRateSample)
    case rep(RepEvent)
    case state(SessionStateEvent)

    private enum CodingKeys: String, CodingKey {
        case heartRate
        case rep
        case state
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let sample = try? container.decode(HeartRateSample.self, forKey: .heartRate) {
            self = .heartRate(sample)
        } else if let rep = try? container.decode(RepEvent.self, forKey: .rep) {
            self = .rep(rep)
        } else if let state = try? container.decode(SessionStateEvent.self, forKey: .state) {
            self = .state(state)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Unknown or malformed workout event"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .heartRate(let sample): try container.encode(sample, forKey: .heartRate)
        case .rep(let rep): try container.encode(rep, forKey: .rep)
        case .state(let state): try container.encode(state, forKey: .state)
        }
    }
}

public enum WorkoutEventCodec {
    public static let currentSchema = "wristcoach.workout-event"
    public static let currentVersion = 1

    public enum CodecError: Error, Equatable, Sendable {
        case malformedEvent
        case unknownSchema(String)
        case unsupportedVersion(Int)
    }

    private struct Envelope: Codable {
        let schema: String
        let version: Int
        let event: WorkoutEvent
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    public static func encode(_ event: WorkoutEvent) throws -> Data {
        try encoder.encode(Envelope(schema: currentSchema, version: currentVersion, event: event))
    }

    public static func decode(_ data: Data) throws -> WorkoutEvent {
        let envelope = try decodeEnvelope(data)
        guard envelope.schema == currentSchema else {
            throw CodecError.unknownSchema(envelope.schema)
        }
        guard envelope.version == currentVersion else {
            throw CodecError.unsupportedVersion(envelope.version)
        }
        return envelope.event
    }

    public static func encodeStream(_ events: [WorkoutEvent]) throws -> Data {
        let envelopes = events.map { Envelope(schema: currentSchema, version: currentVersion, event: $0) }
        return try encoder.encode(envelopes)
    }

    public static func decodeStream(_ data: Data) throws -> [WorkoutEvent] {
        let envelopes: [Envelope]
        do {
            envelopes = try decoder.decode([Envelope].self, from: data)
        } catch {
            throw CodecError.malformedEvent
        }
        return try envelopes.map { envelope in
            guard envelope.schema == currentSchema else {
                throw CodecError.unknownSchema(envelope.schema)
            }
            guard envelope.version == currentVersion else {
                throw CodecError.unsupportedVersion(envelope.version)
            }
            return envelope.event
        }
    }

    private static func decodeEnvelope(_ data: Data) throws -> Envelope {
        do {
            return try decoder.decode(Envelope.self, from: data)
        } catch {
            throw CodecError.malformedEvent
        }
    }
}
