import SwiftData
import SwiftUI

@main
struct ReadingLogApp: App {
    @State private var timer = ReadingTimer()
    @State private var goals = GoalStore()
    @State private var router = Router()
    @State private var toaster = Toaster()
    @AppStorage("appearance") private var appearance = "system"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(timer)
                .environment(goals)
                .environment(router)
                .environment(toaster)
                .tint(.gold)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        }
        .modelContainer(for: [Book.self, ReadingSession.self])
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(Toaster.self) private var toaster

    var body: some View {
        @Bindable var nav = router
        TabView(selection: $nav.tab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "sun.max.fill") }
                .tag(AppTab.today)
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical.fill") }
                .tag(AppTab.library)
            StatsView()
                .tabItem { Label("Stats", systemImage: "chart.bar.fill") }
                .tag(AppTab.stats)
            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.history)
        }
        .sheet(item: $nav.sheet) { sheet in
            switch sheet {
            case .log(let draft): LogSheet(draft: draft)
            case .book(let book): BookEditor(book: book)
            case .goals: GoalsSheet()
            }
        }
        .overlay(alignment: .bottom) {
            if let message = toaster.message {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.thickMaterial, in: Capsule())
                    .shadow(radius: 8, y: 4)
                    .padding(.bottom, 100)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.snappy, value: toaster.message)
    }
}
