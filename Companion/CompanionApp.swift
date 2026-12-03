import SwiftUI

@main
struct WristCoachCompanionApp: App {
    var body: some Scene {
        WindowGroup {
            CompanionRootView()
        }
    }
}

struct CompanionRootView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("WristCoach")
                .font(.largeTitle.bold())
            Text("Companion scaffold — sync coming soon")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
