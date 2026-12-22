#if DEBUG
import Foundation
import SwiftData

/// Sample library for App Store screenshots. Debug builds only; launch with
/// `-seedSampleData` (and optionally `-startTab library|stats|history`).
enum SampleData {
    static func seedIfAsked(_ ctx: ModelContext, router: Router) {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-startTab"), i + 1 < args.count {
            switch args[i + 1] {
            case "library": router.tab = .library
            case "stats": router.tab = .stats
            case "history": router.tab = .history
            default: router.tab = .today
            }
        }
        guard args.contains("-seedSampleData") else { return }
        let existing = (try? ctx.fetch(FetchDescriptor<Book>())) ?? []
        guard existing.isEmpty else { return }

        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func day(_ ago: Int) -> Date { cal.date(byAdding: .day, value: -ago, to: today)! }

        let specs: [(String, String, Int, Int, Shelf, String)] = [
            ("The Count of Monte Cristo", "Alexandre Dumas", 1276, 412, .reading, "#1e4d3b"),
            ("Meditations", "Marcus Aurelius", 254, 188, .reading, "#c9961c"),
            ("Walden", "Henry David Thoreau", 352, 96, .reading, "#3d6b8c"),
            ("Pride and Prejudice", "Jane Austen", 432, 432, .done, "#a8463d"),
            ("Frankenstein", "Mary Shelley", 280, 280, .done, "#38384f"),
            ("The Odyssey", "Homer", 541, 541, .done, "#8a5a44"),
            ("Moby-Dick", "Herman Melville", 635, 0, .want, "#5b4b8a"),
            ("War and Peace", "Leo Tolstoy", 1225, 0, .want, "#d17a22"),
        ]
        var books: [Book] = []
        for (i, s) in specs.enumerated() {
            let b = Book(title: s.0, author: s.1, totalPages: s.2, colorHex: s.5)
            b.currentPage = s.3
            b.shelf = s.4
            b.added = day(60 - i)
            if s.4 != .want { b.started = day(55 - i * 6) }
            if s.4 == .done { b.finished = day(30 - i * 4) }
            b.lastActivity = day(i)
            ctx.insert(b)
            books.append(b)
        }

        // About two months of reading, a few days off, today already started.
        let minutes = [22, 35, 41, 18, 0, 50, 32, 27, 45, 38, 0, 30, 55, 24, 36, 40, 29, 0, 33, 47,
                       31, 26, 44, 39, 20, 0, 52, 34, 28, 42, 37, 25, 48, 0, 30, 35, 41, 22, 58, 33,
                       27, 0, 39, 31, 45, 26, 36, 0, 40, 29, 34, 21, 47, 38, 0, 32, 43, 30, 25, 36]
        for (ago, m) in minutes.enumerated() where m > 0 {
            let b = books[ago < 12 ? ago % 3 : 3 + (ago % 3)]
            let s = ReadingSession(day: day(ago), minutes: m, pages: Int(Double(m) * 0.9))
            ctx.insert(s)
            s.book = b
        }
        try? ctx.save()
    }
}
#endif
