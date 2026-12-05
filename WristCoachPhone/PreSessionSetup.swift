import SwiftUI

struct WCMuscleGroup: Identifiable {
    let id: String
    let name: String
    var isSelected: Bool
}

struct WCQueueExercise: Identifiable {
    let id: String
    let name: String
    let lastWeight: Int?
    let unit: String

    var needsCalibration: Bool { lastWeight == nil }
}

enum WCReadinessLevel { case ready, degraded, failed }

struct WCReadinessCheck: Identifiable {
    let id: String
    let label: String
    let detail: String
    let level: WCReadinessLevel
}

struct WCReadinessSnapshot {
    var checks: [WCReadinessCheck]
    var fallbackTitle: String?
}

struct WCCalibrationSetup: Identifiable {
    var id: String { exerciseName }
    let exerciseName: String
    let unit: String
    let targetReps: Int
}

struct WCPreSetContext {
    let exerciseName: String
    let weight: Int
    let unit: String
    let weightIsIncrease: Bool
    let setIndex: Int
    let setTotal: Int
}

enum PreSessionFakes {
    static let muscleGroups = [
        WCMuscleGroup(id: "chest", name: "Chest", isSelected: true),
        WCMuscleGroup(id: "triceps", name: "Triceps", isSelected: true),
        WCMuscleGroup(id: "back", name: "Back", isSelected: false),
        WCMuscleGroup(id: "legs", name: "Legs", isSelected: false),
    ]

    static let queue = [
        WCQueueExercise(id: "bench-press", name: "Bench Press", lastWeight: 135, unit: "lb"),
        WCQueueExercise(id: "chest-fly", name: "Chest Fly", lastWeight: 50, unit: "lb"),
        WCQueueExercise(id: "tricep-pushdown", name: "Tricep Pushdown", lastWeight: nil, unit: "lb"),
        WCQueueExercise(id: "skull-crusher", name: "Skull Crusher", lastWeight: 40, unit: "lb"),
    ]

    static let readinessAllClear = WCReadinessSnapshot(checks: [
        WCReadinessCheck(id: "healthkit", label: "HR ready", detail: "", level: .ready),
        WCReadinessCheck(id: "session", label: "Workout active", detail: "", level: .ready),
        WCReadinessCheck(id: "audio", label: "Audio ready", detail: "", level: .ready),
        WCReadinessCheck(id: "motion", label: "Auto-count ready", detail: "", level: .ready),
    ], fallbackTitle: nil)

    static let readinessHRDenied = WCReadinessSnapshot(checks: [
        WCReadinessCheck(id: "healthkit", label: "HR unavailable", detail: "Timer-only rest", level: .failed),
        WCReadinessCheck(id: "session", label: "Workout active", detail: "", level: .ready),
        WCReadinessCheck(id: "audio", label: "Audio ready", detail: "", level: .ready),
        WCReadinessCheck(id: "motion", label: "Auto-count ready", detail: "", level: .ready),
    ], fallbackTitle: "Continue without HR")

    static let calibrationSetup = WCCalibrationSetup(exerciseName: "Tricep Pushdown", unit: "lb", targetReps: 8)

    static let preSet = WCPreSetContext(
        exerciseName: "Bench Press", weight: 135, unit: "lb",
        weightIsIncrease: false, setIndex: 1, setTotal: 3)
}

struct MusclePickerView: View {
    var muscleGroups: [WCMuscleGroup]
    var onToggle: (WCMuscleGroup) -> Void
    var onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WCSpace.rowGap) {
            WCSectionHeader(text: "Today's session")
            VStack(spacing: WCSpace.rowGap) {
                ForEach(muscleGroups) { group in
                    Button { onToggle(group) } label: {
                        HStack {
                            Text(group.name).font(WCTypography.rowLabel)
                            Spacer()
                            Circle()
                                .fill(group.isSelected ? Color.wcActionGreen : .clear)
                                .overlay(
                                    Circle().strokeBorder(
                                        group.isSelected ? Color.wcActionGreen : Color.wcStroke,
                                        lineWidth: 1.5))
                                .frame(width: 16, height: 16)
                        }
                        .foregroundStyle(group.isSelected ? .wcActionGreen : .wcTextPrimary)
                        .frame(minHeight: WCSpace.minHitTarget)
                        .wcCard()
                        .overlay(
                            RoundedRectangle(cornerRadius: WCSpace.rowRadius)
                                .fill(.wcActionGreen.opacity(group.isSelected ? 0.14 : 0)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Start →") { onStart() }
                .buttonStyle(WCPrimaryCTA())
        }
        .wcScreen()
    }
}

struct ExerciseQueueView: View {
    var exercises: [WCQueueExercise]
    var onSelect: (WCQueueExercise) -> Void
    var onBegin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WCSpace.rowGap) {
            WCSectionHeader(text: "Exercises")
            VStack(spacing: WCSpace.rowGap) {
                ForEach(exercises) { exercise in
                    Button { onSelect(exercise) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: WCSpace.unit) {
                                Text(exercise.name)
                                    .font(WCTypography.rowLabel)
                                    .foregroundStyle(.wcTextPrimary)
                                if let last = exercise.lastWeight {
                                    Text("\(last) \(exercise.unit) · last session")
                                        .font(WCTypography.caption)
                                        .foregroundStyle(.wcTextTertiary)
                                }
                            }
                            Spacer()
                            if exercise.needsCalibration {
                                Text("CAL")
                                    .font(WCTypography.caption)
                                    .foregroundStyle(.wcCalibrationOrange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(.wcCalibrationOrange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .frame(minHeight: WCSpace.minHitTarget - 6)
                        .wcCard()
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Begin workout") { onBegin() }
                .buttonStyle(WCPrimaryCTA(tint: .wcActionBlue, labelColor: .white))
        }
        .wcScreen()
    }
}

struct SessionFlowView: View {
    private enum Step { case queue, readiness, calibration, preSet }

    @State private var path: [Step] = []
    @State private var muscles = PreSessionFakes.muscleGroups
    @State private var readiness = PreSessionFakes.readinessHRDenied
    @State private var calibrationWeight = 40
    @State private var preSetContext = PreSessionFakes.preSet

    var body: some View {
        NavigationStack(path: $path) {
            MusclePickerView(
                muscleGroups: muscles,
                onToggle: { toggled in
                    if let index = muscles.firstIndex(where: { $0.id == toggled.id }) {
                        muscles[index].isSelected.toggle()
                    }
                },
                onStart: { path.append(.queue) }
            )
            .navigationDestination(for: Step.self) { step in destination(for: step) }
        }
    }

    @ViewBuilder
    private func destination(for step: Step) -> some View {
        switch step {
        case .queue:
            ExerciseQueueView(
                exercises: PreSessionFakes.queue,
                onSelect: { exercise in
                    if exercise.needsCalibration { path.append(.calibration) }
                },
                onBegin: { path.append(.readiness) }
            )
        case .readiness:
            ReadinessGateView(snapshot: readiness, onContinue: { path.append(.preSet) })
        case .calibration:
            CalibrationView(
                setup: PreSessionFakes.calibrationSetup,
                weight: $calibrationWeight,
                onStart: { path.append(.preSet) }
            )
        case .preSet:
            PreSetView(context: preSetContext, onGo: {})
        }
    }
}

extension View {
    func wcScreen(alignment: Alignment = .leading) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(.horizontal, WCSpace.screenPadding)
            .padding(.vertical, WCSpace.unit * 4)
            .background(.wcBackground)
    }
}
