import SwiftUI
import SwiftData

@main
struct WristCoachApp: App {
    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.environment["WRISTCOACH_V5_SCREEN"] != nil {
                ContentView()
                    .modelContainer(for: [ExerciseRecord.self, RestRecord.self, ExerciseCalibration.self])
            } else {
                RecorderStatusView()
            }
        }
    }
}

#Preview {
    ContentView()
}
