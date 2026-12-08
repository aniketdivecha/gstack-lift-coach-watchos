import SwiftUI
import WristCoachKit

@MainActor
final class RecorderStatusModel: ObservableObject {
    @Published private(set) var status = RecorderStatus()

    private let link: RecorderLink

    init(link: RecorderLink) {
        self.link = link
    }

    func start() async {
        await link.start()
        for await status in await link.statusStream {
            self.status = status
        }
    }
}

struct RecorderStatusView: View {
    @StateObject private var model: RecorderStatusModel

    init(link: RecorderLink = RecorderLink(transport: nil)) {
        _model = StateObject(wrappedValue: RecorderStatusModel(link: link))
    }

    var body: some View {
        VStack(spacing: 6) {
            Text("RECORDER")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(white: 0.40))
                .tracking(1.2)

            linkPill

            if let bpm = model.status.currentBPM {
                Text("\(Int(bpm))")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundColor(Color(red: 1.0, green: 0.22, blue: 0.37))
                Text("BPM ♥")
                    .font(.system(size: 10))
                    .foregroundColor(Color(white: 0.40))
                    .padding(.bottom, 4)
            }

            if let reps = model.status.currentReps {
                Text("\(reps)")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundColor(Color(red: 0.18, green: 0.82, blue: 0.33))
                Text("REPS")
                    .font(.system(size: 10))
                    .foregroundColor(Color(white: 0.40))
            }

            if model.status.currentPhase != nil || model.status.currentExercise != nil {
                Text(stateLine)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(white: 0.53))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .task { await model.start() }
    }

    private var linkPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(linkColor)
                .frame(width: 7, height: 7)
            Text(linkLabel)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(linkColor)
                .tracking(0.6)
                .textCase(.uppercase)
            if model.status.pendingCount > 0 {
                Text("· \(model.status.pendingCount) buffered")
                    .font(.system(size: 10))
                    .foregroundColor(Color(white: 0.40))
            }
        }
        .frame(height: 22)
        .padding(.horizontal, 10)
        .background(Color(white: 0.11))
        .cornerRadius(11)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(linkColor.opacity(0.35), lineWidth: 1))
    }

    private var linkColor: Color {
        switch model.status.linkState {
        case .connected:
            return Color(red: 0.18, green: 0.82, blue: 0.33)
        case .degraded:
            return Color(red: 1.0, green: 0.62, blue: 0.04)
        case .offline:
            return Color(red: 1.0, green: 0.27, blue: 0.23)
        }
    }

    private var linkLabel: String {
        switch model.status.linkState {
        case .connected:
            return "Live"
        case .degraded:
            return "Degraded"
        case .offline:
            return model.status.pendingCount > 0 ? "Recording offline" : "Offline"
        }
    }

    private var stateLine: String {
        var parts: [String] = []
        if let exercise = model.status.currentExercise {
            parts.append(exercise)
        }
        if let phase = model.status.currentPhase {
            parts.append("\(phase)")
        }
        return parts.joined(separator: " · ")
    }
}

#Preview {
    RecorderStatusView()
}
