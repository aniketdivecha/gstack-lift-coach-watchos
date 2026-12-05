import SwiftUI

struct ReadinessGateView: View {
    var snapshot: WCReadinessSnapshot
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WCSpace.rowGap) {
            WCSectionHeader(text: "Readiness")
            VStack(spacing: WCSpace.rowGap) {
                ForEach(snapshot.checks) { check in
                    HStack(spacing: WCSpace.unit * 3) {
                        Image(systemName: WCReadinessGate.icon(for: check.level))
                            .foregroundStyle(WCReadinessGate.color(for: check.level))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.label)
                                .font(WCTypography.rowLabel)
                                .foregroundStyle(.wcTextPrimary)
                            if !check.detail.isEmpty {
                                Text(check.detail)
                                    .font(WCTypography.caption)
                                    .foregroundStyle(.wcTextSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .wcRow()
                }
            }
            Button(snapshot.fallbackTitle ?? "Begin set") { onContinue() }
                .buttonStyle(WCPrimaryCTA(
                    tint: snapshot.fallbackTitle == nil ? .wcActionGreen : .wcCalibrationOrange))
        }
        .wcScreen()
    }
}

private enum WCReadinessGate {
    static func icon(for level: WCReadinessLevel) -> String {
        switch level {
        case .ready: return "checkmark.circle.fill"
        case .degraded: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.circle.fill"
        }
    }

    static func color(for level: WCReadinessLevel) -> Color {
        switch level {
        case .ready: return .wcActionGreen
        case .degraded: return .wcCalibrationOrange
        case .failed: return .wcAlertPink
        }
    }
}

struct CalibrationView: View {
    let setup: WCCalibrationSetup
    @Binding var weight: Int
    var onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WCSpace.rowGap) {
            Text("Calibration").wcMicro(.wcCalibrationOrange)
            Text(setup.exerciseName)
                .font(WCTypography.title)
                .foregroundStyle(.wcTextPrimary)
            Text("Set weight where \(Text("rep 7–8 is very hard.").fontWeight(.semibold).foregroundStyle(.wcTextPrimary)) Last 1–2 should be a real struggle.")
                .font(WCTypography.body)
                .foregroundStyle(.wcTextSecondary)
            HStack {
                stepperButton("minus", -5)
                Spacer()
                VStack(spacing: 0) {
                    Text("\(weight)")
                        .font(WCTypography.hero(48))
                        .foregroundStyle(.wcTextPrimary)
                    Text(setup.unit)
                        .font(WCTypography.caption)
                        .foregroundStyle(.wcTextTertiary)
                }
                Spacer()
                stepperButton("plus", 5)
            }
            Button("Start \(setup.targetReps) reps") { onStart() }
                .buttonStyle(WCPrimaryCTA())
        }
        .wcScreen()
    }

    private func stepperButton(_ symbol: String, _ delta: Int) -> some View {
        Button { weight = max(0, weight + delta) } label: {
            Image(systemName: symbol)
                .font(WCTypography.title)
                .foregroundStyle(.wcTextSecondary)
                .frame(width: 56, height: 56)
                .background(.wcSurfaceRaised, in: Circle())
                .overlay(Circle().strokeBorder(.wcStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct PreSetView: View {
    let context: WCPreSetContext
    var onGo: () -> Void

    var body: some View {
        VStack(spacing: WCSpace.unit * 3) {
            Text(context.exerciseName).wcMicro(.wcTextTertiary)
            HStack(spacing: WCSpace.unit) {
                Text("\(context.weight) \(context.unit)")
                    .font(WCTypography.rowLabel)
                    .foregroundStyle(context.weightIsIncrease ? .wcActionGreen : .wcTextPrimary)
                if context.weightIsIncrease {
                    Image(systemName: "arrow.up")
                        .font(WCTypography.caption)
                        .foregroundStyle(.wcActionGreen)
                }
            }
            Text("Set \(context.setIndex) of \(context.setTotal)")
                .font(WCTypography.body)
                .foregroundStyle(.wcTextTertiary)
            Button { onGo() } label: {
                Text("GO")
                    .font(WCTypography.hero(28))
                    .foregroundStyle(.black)
                    .frame(width: 110, height: 110)
                    .background(.wcActionGreen, in: Circle())
                    .overlay(Circle().strokeBorder(.wcActionGreen.opacity(0.15), lineWidth: 6))
            }
            .buttonStyle(.plain)
            Text("Tap when ready to lift")
                .font(WCTypography.caption)
                .foregroundStyle(.wcTextMuted)
        }
        .wcScreen(alignment: .center)
    }
}

private extension View {
    func wcRow() -> some View {
        frame(maxWidth: .infinity, minHeight: WCSpace.minHitTarget, alignment: .leading)
            .wcCard()
    }
}

private extension Text {
    func wcMicro(_ color: Color) -> some View {
        font(WCTypography.caption)
            .tracking(0.08 * 12)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}
