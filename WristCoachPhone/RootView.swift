import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            SessionFlowView()
                .tabItem { Label("Session", systemImage: "dumbbell") }
            HistoryPlaceholderView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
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
