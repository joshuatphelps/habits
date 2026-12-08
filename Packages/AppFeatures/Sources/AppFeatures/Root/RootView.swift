import SwiftUI

/// The app's top level: Today and Stats tabs. The system tab bar picks up
/// Liquid Glass on its own.
public struct RootView: View {
    @AppStorage("root.tab") private var tab: RootTab = .today

    public init() {}

    public var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "checklist", value: RootTab.today) {
                TodayView()
            }
            Tab("Stats", systemImage: "chart.bar.xaxis", value: RootTab.stats) {
                StatsView()
            }
        }
    }
}

enum RootTab: String, Hashable {
    case today
    case stats
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container())
}
