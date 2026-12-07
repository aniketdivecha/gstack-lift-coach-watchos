import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            SessionPlaceholderView()
                .tabItem { Label("Session", systemImage: "dumbbell") }
            HistoryPlaceholderView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
    }
}

struct SessionPlaceholderView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: WCSpace.rowGap) {
                    WCSectionHeader(text: "Today's session")
                    VStack(spacing: WCSpace.rowGap) {
                        sessionRow("Muscle picker")
                        sessionRow("Exercise queue")
                        sessionRow("Active set")
                        sessionRow("Rest")
                        sessionRow("Summary")
                    }
                }
                .padding(.horizontal, WCSpace.screenPadding)
                .padding(.vertical, WCSpace.unit * 4)
            }
            .background(.wcBackground)
            .navigationTitle("WristCoach")
        }
    }

    private func sessionRow(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(WCTypography.rowLabel)
                .foregroundStyle(.wcTextPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(WCTypography.caption)
                .foregroundStyle(.wcTextMuted)
        }
        .frame(minHeight: WCSpace.minHitTarget)
        .wcCard()
    }
}

struct HistoryPlaceholderView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: WCSpace.rowGap) {
                    WCSectionHeader(text: "Review")
                    VStack(spacing: WCSpace.rowGap) {
                        Text("Session history and program review land here.")
                            .font(WCTypography.body)
                            .foregroundStyle(.wcTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .wcCard()
                    }
                }
                .padding(.horizontal, WCSpace.screenPadding)
                .padding(.vertical, WCSpace.unit * 4)
            }
            .background(.wcBackground)
            .navigationTitle("History")
        }
    }
}
