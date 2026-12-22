import Foundation

enum PeriodKind: String, CaseIterable, Identifiable {
    case week = "Week", month = "Month", year = "Year"
    var id: String { rawValue }
}

struct Bucket: Identifiable {
    let id: Int
    let label: String
    let start: Date
    let end: Date
    var minutes = 0
    var pages = 0
    var isCurrent = false
}

struct Period {
    let kind: PeriodKind
    let start: Date
    let end: Date
    let title: String
    var buckets: [Bucket]
    let calendarMonth: Date
}

struct Totals { var minutes = 0, pages = 0, days = 0 }

enum Calc {
    /// Weeks start on Monday.
    static var cal: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }

    static func day(_ d: Date) -> Date { cal.startOfDay(for: d) }

    static func inRange(_ d: Date, _ start: Date, _ end: Date) -> Bool { d >= start && d < end }

    static func totals(_ sessions: [ReadingSession], _ start: Date, _ end: Date) -> Totals {
        var t = Totals()
        var days = Set<Date>()
        for s in sessions where inRange(s.day, start, end) {
            t.minutes += s.minutes
            t.pages += s.pages
            days.insert(day(s.day))
        }
        t.days = days.count
        return t
    }

    static func finished(_ books: [Book], _ start: Date, _ end: Date) -> Int {
        books.filter { b in
            guard b.shelf == .done, let f = b.finished else { return false }
            return inRange(f, start, end)
        }.count
    }

    static func month(of d: Date) -> (Date, Date) {
        let iv = cal.dateInterval(of: .month, for: d)!
        return (iv.start, iv.end)
    }

    static func year(of d: Date) -> (Date, Date) {
        let iv = cal.dateInterval(of: .year, for: d)!
        return (iv.start, iv.end)
    }

    static func readDays(_ sessions: [ReadingSession]) -> Set<Date> {
        Set(sessions.filter { $0.minutes > 0 || $0.pages > 0 }.map { day($0.day) })
    }

    static func streaks(_ sessions: [ReadingSession]) -> (current: Int, best: Int) {
        let days = readDays(sessions)
        var current = 0
        var cursor = day(.now)
        if !days.contains(cursor) { cursor = cal.date(byAdding: .day, value: -1, to: cursor)! }
        while days.contains(cursor) {
            current += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor)!
        }
        var best = 0, run = 0
        var prev: Date?
        for d in days.sorted() {
            if let p = prev, cal.date(byAdding: .day, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return (current, best)
    }

    static func period(_ kind: PeriodKind, offset: Int, sessions: [ReadingSession]) -> Period {
        let now = Date.now
        var buckets: [Bucket] = []
        let start: Date, end: Date, title: String, calMonth: Date

        switch kind {
        case .week:
            let ref = cal.date(byAdding: .weekOfYear, value: offset, to: now)!
            let iv = cal.dateInterval(of: .weekOfYear, for: ref)!
            start = iv.start; end = iv.end
            for i in 0..<7 {
                let d = cal.date(byAdding: .day, value: i, to: start)!
                let e = cal.date(byAdding: .day, value: 1, to: d)!
                buckets.append(Bucket(id: i, label: d.formatted(.dateTime.weekday(.abbreviated)), start: d, end: e))
            }
            let last = cal.date(byAdding: .day, value: -1, to: end)!
            let f = Date.FormatStyle().month(.abbreviated).day()
            title = offset == 0 ? "This week" : "\(start.formatted(f)) – \(last.formatted(f))"
            calMonth = start
        case .month:
            let ref = cal.date(byAdding: .month, value: offset, to: now)!
            let bounds = month(of: ref)
            start = bounds.0; end = bounds.1
            let count = cal.range(of: .day, in: .month, for: start)!.count
            for i in 0..<count {
                let d = cal.date(byAdding: .day, value: i, to: start)!
                let e = cal.date(byAdding: .day, value: 1, to: d)!
                buckets.append(Bucket(id: i, label: "\(i + 1)", start: d, end: e))
            }
            title = start.formatted(.dateTime.month(.wide).year())
            calMonth = start
        case .year:
            let ref = cal.date(byAdding: .year, value: offset, to: now)!
            let bounds = year(of: ref)
            start = bounds.0; end = bounds.1
            for i in 0..<12 {
                let d = cal.date(byAdding: .month, value: i, to: start)!
                let e = cal.date(byAdding: .month, value: 1, to: d)!
                buckets.append(Bucket(id: i, label: d.formatted(.dateTime.month(.abbreviated)), start: d, end: e))
            }
            title = start.formatted(.dateTime.year())
            calMonth = offset == 0 ? now : cal.date(byAdding: .month, value: 11, to: start)!
        }

        for s in sessions where inRange(s.day, start, end) {
            if let i = buckets.firstIndex(where: { inRange(s.day, $0.start, $0.end) }) {
                buckets[i].minutes += s.minutes
                buckets[i].pages += s.pages
            }
        }
        for i in buckets.indices { buckets[i].isCurrent = inRange(now, buckets[i].start, buckets[i].end) }
        return Period(kind: kind, start: start, end: end, title: title, buckets: buckets, calendarMonth: calMonth)
    }
}
