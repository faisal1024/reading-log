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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Query private var sessions: [ReadingSession]
    @AppStorage(ReadingReminders.enabledKey) private var remindersOn = true

    /// Anything logged for today (minutes or pages)?
    private var readToday: Bool {
        let today = Calc.day(.now)
        return sessions.contains { Calc.day($0.day) == today && ($0.minutes > 0 || $0.pages > 0) }
    }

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
            case .finish(let draft): FinishSheet(draft: draft)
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
        // Rebuild the 6 PM / 8 PM reminders when the app opens, when today's log
        // changes, or when the switch in Settings is flipped.
        #if DEBUG
        .task { SampleData.seedIfAsked(modelContext, router: router) }
        #endif
        .task(id: "\(readToday)-\(remindersOn)-\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            await ReadingReminders.refresh(readToday: readToday)
        }
    }
}
