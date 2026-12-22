import Foundation
import Observation
import SwiftData
import SwiftUI

// MARK: - Timer

/// One reading timer. It survives the app closing because its state is saved
/// as a start time plus time already counted, not as a running counter.
@Observable
final class ReadingTimer {
    private(set) var startDate: Date?
    private(set) var accumulated: TimeInterval = 0
    private(set) var bookID: UUID?
    private let key = "readingTimer.v1"

    init() {
        if let d = UserDefaults.standard.dictionary(forKey: key) {
            startDate = d["start"] as? Date
            accumulated = d["acc"] as? Double ?? 0
            if let s = d["book"] as? String { bookID = UUID(uuidString: s) }
        }
    }

    var isRunning: Bool { startDate != nil }
    var hasTime: Bool { isRunning || accumulated > 0 }

    func elapsed(at now: Date = .now) -> TimeInterval {
        accumulated + (startDate.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    var minutes: Int { Int((elapsed() / 60).rounded()) }

    func start() {
        guard startDate == nil else { return }
        startDate = .now
        save()
    }

    func pause() {
        guard let s = startDate else { return }
        accumulated += Date.now.timeIntervalSince(s)
        startDate = nil
        save()
    }

    func reset(keepBook: Bool = true) {
        startDate = nil
        accumulated = 0
        if !keepBook { bookID = nil }
        save()
    }

    func select(_ id: UUID?) {
        bookID = id
        save()
    }

    private func save() {
        var d: [String: Any] = ["acc": accumulated]
        if let s = startDate { d["start"] = s }
        if let b = bookID { d["book"] = b.uuidString }
        UserDefaults.standard.set(d, forKey: key)
    }
}

// MARK: - Goals

struct Goals: Codable, Equatable {
    var dayMinutes = 30
    var dayPages = 0
    var monthMinutes = 900
    var monthPages = 0
    var monthBooks = 2
    var yearMinutes = 10800
    var yearPages = 0
    var yearBooks = 24
}

@Observable
final class GoalStore {
    private(set) var goals: Goals
    private let key = "goals.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let g = try? JSONDecoder().decode(Goals.self, from: data) {
            goals = g
        } else {
            goals = Goals()
        }
    }

    func update(_ g: Goals) {
        goals = g
        if let data = try? JSONEncoder().encode(g) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - Navigation and messages

enum AppTab: Hashable { case today, library, stats, history }

struct LogDraft: Identifiable {
    let id = UUID()
    var session: ReadingSession? = nil
    var book: Book? = nil
    var minutes: Int? = nil
    var fromTimer = false
}

enum AppSheet: Identifiable {
    case log(LogDraft)
    case book(Book?)
    case goals

    var id: String {
        switch self {
        case .log(let d): return "log-\(d.id)"
        case .book(let b): return "book-\(b?.uid.uuidString ?? "new")"
        case .goals: return "goals"
        }
    }
}

@Observable
final class Router {
    var tab: AppTab = .today
    var sheet: AppSheet?
}

@Observable
final class Toaster {
    var message: String?
    private var task: Task<Void, Never>?

    func show(_ text: String?) {
        guard let text else { return }
        message = text
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }
}

// MARK: - Shared actions

enum Reading {
    static func book(_ id: UUID?, in ctx: ModelContext) -> Book? {
        guard let id else { return nil }
        let all = (try? ctx.fetch(FetchDescriptor<Book>())) ?? []
        return all.first { $0.uid == id }
    }

    /// Start timing a book. If the timer already holds time for another book,
    /// that time is saved to that book first so nothing is lost.
    static func startTimer(for book: Book?, timer: ReadingTimer, ctx: ModelContext) -> String? {
        var message: String?
        if timer.hasTime && timer.bookID != book?.uid {
            message = saveTimer(timer, ctx: ctx)
        }
        timer.select(book?.uid)
        timer.start()
        return message
    }

    /// Save the timer's minutes as an entry without opening the log sheet.
    static func saveTimer(_ timer: ReadingTimer, ctx: ModelContext) -> String? {
        let minutes = timer.minutes
        let b = book(timer.bookID, in: ctx)
        timer.reset(keepBook: false)
        guard minutes >= 1 else { return nil }
        let s = ReadingSession(day: Calc.day(.now), minutes: minutes, pages: 0)
        ctx.insert(s)
        s.book = b
        b?.lastActivity = .now
        return "Saved \(fmtMinutes(minutes)) to \(b.map { "“\($0.title)”" } ?? "your log")"
    }

    /// Pause the timer and open the log sheet with its minutes filled in.
    static func finishTimer(_ timer: ReadingTimer, router: Router, ctx: ModelContext) {
        timer.pause()
        router.sheet = .log(LogDraft(book: book(timer.bookID, in: ctx),
                                     minutes: max(1, timer.minutes),
                                     fromTimer: true))
    }
}
