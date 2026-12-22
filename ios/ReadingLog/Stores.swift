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
    private(set) var bookTitle: String?
    /// Pages read during this timer session, counted with the +1 button.
    private(set) var pages = 0
    private let key = TimerStore.key
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        load()
        syncLiveActivity()
        // Pause/resume tapped on the lock screen changes the saved state; pick it up.
        observer = NotificationCenter.default.addObserver(
            forName: TimerStore.changedOutsideApp, object: nil, queue: .main
        ) { [weak self] _ in self?.load() }
    }

    private func load() {
        let d = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        startDate = d["start"] as? Date
        accumulated = d["acc"] as? Double ?? 0
        bookID = (d["book"] as? String).flatMap(UUID.init(uuidString:))
        bookTitle = d["title"] as? String
        pages = d["pages"] as? Int ?? 0
    }

    var isRunning: Bool { startDate != nil }
    var hasTime: Bool { isRunning || accumulated > 0 }
    /// Something worth saving: time on the clock or pages counted.
    var hasProgress: Bool { hasTime || pages > 0 }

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
        pages = 0
        if !keepBook { bookID = nil; bookTitle = nil }
        save()
    }

    /// Add (or with a negative number, remove) pages read this session.
    func addPages(_ n: Int) {
        setPages(pages + n)
    }

    func setPages(_ n: Int) {
        pages = max(0, n)
        save()
    }

    func select(_ id: UUID?, title: String? = nil) {
        bookID = id
        bookTitle = id == nil ? nil : title
        save()
    }

    private func save() {
        var d: [String: Any] = ["acc": accumulated, "pages": pages]
        if let s = startDate { d["start"] = s }
        if let b = bookID { d["book"] = b.uuidString }
        if let t = bookTitle { d["title"] = t }
        UserDefaults.standard.set(d, forKey: key)
        syncLiveActivity()
    }

    /// Show (or update, or end) the timer on the lock screen.
    private func syncLiveActivity() {
        TimerLiveActivity.sync(startDate: startDate, accumulated: accumulated, bookTitle: bookTitle)
    }
}

// MARK: - Goals

struct Goals: Codable, Equatable {
    var dayMinutes = 30
    var dayPages = 20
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
        // Goals saved before the pages ring existed have no page goal: give them the
        // default once. Setting it back to 0 afterwards sticks.
        let migrated = "goals.dayPagesDefaulted"
        if !UserDefaults.standard.bool(forKey: migrated) {
            UserDefaults.standard.set(true, forKey: migrated)
            if goals.dayPages == 0 {
                var g = goals
                g.dayPages = Goals().dayPages
                update(g)
            }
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
    var pages: Int? = nil
    var fromTimer = false
}

enum AppSheet: Identifiable {
    case log(LogDraft)
    /// The small sheet shown when a timed session ends.
    case finish(LogDraft)
    case book(Book?)
    case goals

    var id: String {
        switch self {
        case .log(let d): return "log-\(d.id)"
        case .finish(let d): return "finish-\(d.id)"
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
        if timer.hasProgress && timer.bookID != book?.uid {
            message = saveTimer(timer, ctx: ctx)
        }
        timer.select(book?.uid, title: book?.title)
        timer.start()
        return message
    }

    /// Save the timer's minutes and counted pages as an entry without opening the log sheet.
    static func saveTimer(_ timer: ReadingTimer, ctx: ModelContext) -> String? {
        let minutes = timer.minutes
        let pages = timer.pages
        let b = book(timer.bookID, in: ctx)
        timer.reset(keepBook: false)
        guard minutes >= 1 || pages > 0 else { return nil }
        let s = ReadingSession(day: Calc.day(.now), minutes: minutes, pages: pages)
        ctx.insert(s)
        s.book = b
        if let b {
            b.lastActivity = .now
            if pages > 0 {
                s.startPage = b.currentPage
                s.endPage = b.currentPage + pages
                b.currentPage += pages
            }
        }
        let what = [minutes >= 1 ? fmtMinutes(minutes) : nil, pages > 0 ? plural(pages, "page") : nil]
            .compactMap { $0 }.joined(separator: " · ")
        return "Saved \(what) to \(b.map { "“\($0.title)”" } ?? "your log")"
    }

    /// Save a new entry, or changes to an existing one, and update the book's progress.
    /// Returns the message to show.
    static func log(existing: ReadingSession? = nil, book b: Book?, day: Date = .now, minutes: Int, pages: Int,
                    startPage: Int, endPage: Int?, finished: Bool, ctx: ModelContext) -> String {
        let dayStart = Calc.day(day)
        let s: ReadingSession
        if let existing {
            s = existing
            s.day = dayStart
            s.minutes = minutes
            s.pages = pages
        } else {
            s = ReadingSession(day: dayStart, minutes: minutes, pages: pages)
            ctx.insert(s)
        }
        s.book = b
        s.startPage = b != nil ? startPage : nil
        s.endPage = endPage

        var message = existing == nil
            ? "Logged " + [minutes > 0 ? fmtMinutes(minutes) : nil, pages > 0 ? plural(pages, "page") : nil].compactMap { $0 }.joined(separator: " · ")
            : "Entry updated"

        if let b {
            b.lastActivity = .now
            if let endPage, endPage > b.currentPage || existing != nil { b.currentPage = endPage }
            if b.shelf == .want {
                b.shelf = .reading
                b.started = dayStart
            }
            if finished && b.shelf != .done {
                b.shelf = .done
                b.finished = dayStart
                if b.totalPages > 0 { b.currentPage = b.totalPages }
                message = "Finished “\(b.title)” — nice!"
            }
        }
        return message
    }

    /// Pause the timer and open the small finish sheet with its minutes and pages filled in.
    static func finishTimer(_ timer: ReadingTimer, router: Router, ctx: ModelContext) {
        timer.pause()
        router.sheet = .finish(LogDraft(book: book(timer.bookID, in: ctx),
                                     minutes: timer.hasTime ? max(1, timer.minutes) : nil,
                                     pages: timer.pages > 0 ? timer.pages : nil,
                                     fromTimer: true))
    }
}
