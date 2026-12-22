import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Environment(GoalStore.self) private var goalStore
    @Query private var sessions: [ReadingSession]
    @Query private var books: [Book]
    #if DEBUG
    // Screenshots: launch with -statsPeriod Month
    @State private var kind: PeriodKind = PeriodKind(rawValue: UserDefaults.standard.string(forKey: "statsPeriod") ?? "") ?? .week
    #else
    @State private var kind: PeriodKind = .week
    #endif
    @State private var offset = 0
    /// Label of the bar being pressed.
    @State private var pressed: String?

    var body: some View {
        let period = Calc.period(kind, offset: offset, sessions: sessions)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker("Period", selection: $kind) {
                        ForEach(PeriodKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) { _, _ in offset = 0 }

                    HStack {
                        Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                            .buttonStyle(PillStyle(variant: .soft, small: true))
                            .accessibilityLabel("Previous \(kind.rawValue.lowercased())")
                        Spacer()
                        Text(period.title).font(.headline)
                        Spacer()
                        Button { offset += 1 } label: { Image(systemName: "chevron.right") }
                            .buttonStyle(PillStyle(variant: .soft, small: true))
                            .disabled(offset >= 0)
                            .accessibilityLabel("Next \(kind.rawValue.lowercased())")
                    }

                    figures(period)
                    chart(period)

                    Text("Time by book").font(.serif(.title3))
                    byBook(period)

                    Text(period.calendarMonth.formatted(.dateTime.month(.wide).year())).font(.serif(.title3))
                    MonthGrid(month: period.calendarMonth, sessions: sessions, dailyGoal: goalStore.goals.dayMinutes)
                }
                .padding(20)
            }
            .background(Color.appBG)
            .navigationTitle("Stats")
            .bandNavigationBar()
            .timerBar()
        }
    }

    private func figures(_ p: Period) -> some View {
        let t = Calc.totals(sessions, p.start, p.end)
        let now = Date.now
        let endForAverage = min(p.end, Calc.cal.date(byAdding: .day, value: 1, to: Calc.day(now))!)
        let elapsedDays = max(0, Calc.cal.dateComponents([.day], from: p.start, to: endForAverage).day ?? 0)
        let streak = Calc.streaks(sessions)
        let items: [Figure] = [
            Figure(value: fmtMinutes(t.minutes), label: "time read", highlight: true),
            Figure(value: "\(t.pages)", label: "pages"),
            Figure(value: "\(Calc.finished(books, p.start, p.end))", label: "books finished"),
            Figure(value: "\(t.days) / \(elapsedDays)", label: "days read"),
            Figure(value: plural(streak.current, "day"), label: "current streak"),
            Figure(value: plural(streak.best, "day"), label: "best streak"),
        ]
        func perDay(_ total: Int) -> Int { elapsedDays > 0 ? Int((Double(total) / Double(elapsedDays)).rounded()) : 0 }
        return VStack(spacing: 16) {
            HStack(spacing: 12) {
                average(perDay(t.minutes), "minutes a day", icon: "clock.fill", color: .gold)
                average(perDay(t.pages), "pages a day", icon: "book.pages.fill", color: .good)
            }
            figureGrid(items)
        }
    }

    private func average(_ value: Int, _ label: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(color).frame(width: 16, height: 16)
                Text("Average").foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            Text("\(value)").font(.serif(.largeTitle))
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Average \(value) \(label)")
    }

    private func figureGrid(_ items: [Figure]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.value).font(.serif(.title2)).foregroundStyle(item.highlight ? Color.gold : .primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(item.label).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }

    private func chart(_ p: Period) -> some View {
        let goal = p.kind == .year ? goalStore.goals.monthMinutes : goalStore.goals.dayMinutes
        let showEvery = p.kind == .month ? 5 : 1
        let labels = p.buckets.filter { $0.id == 0 || ($0.id + 1) % showEvery == 0 }.map(\.label)
        return Chart {
            ForEach(p.buckets) { b in
                BarMark(x: .value("When", b.label), y: .value("Minutes", b.minutes))
                    .foregroundStyle(goal > 0 && b.minutes >= goal ? Color.gold : Color.bar)
                    .cornerRadius(4)
                    .opacity(pressed == nil || pressed == b.label ? 1 : 0.35)
                    .accessibilityLabel(bucketTitle(b, p.kind))
                    .accessibilityValue("\(plural(b.minutes, "minute")), \(plural(b.pages, "page"))")
            }
            if goal > 0 {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(Color.gold)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Goal \(p.kind == .year ? fmtGoalTime(goal) + "/mo" : "\(goal)m/day")")
                            .font(.caption.weight(.semibold)).foregroundStyle(Color.gold)
                    }
            }
        }
        .chartXSelection(value: $pressed)
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let b = p.buckets.first(where: { $0.label == pressed }),
                   let x = proxy.position(forX: b.label), let plot = proxy.plotFrame {
                    let half: CGFloat = 80
                    let center = geo[plot].minX + x
                    DayPopup(title: bucketTitle(b, p.kind), minutes: b.minutes, pages: b.pages)
                        .frame(width: half * 2)
                        .position(x: min(max(center, half), geo.size.width - half), y: 24)
                }
            }
            .allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: pressed) { _, new in new != nil }
        .chartXAxis {
            AxisMarks(values: labels) { _ in AxisValueLabel() }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { v in
                AxisGridLine()
                AxisValueLabel { if let m = v.as(Int.self) { Text(fmtMinutes(m)) } }
            }
        }
        .frame(height: 220)
        .accessibilityLabel("Minutes read per \(p.kind == .year ? "month" : "day")")
    }

    private func bucketTitle(_ b: Bucket, _ kind: PeriodKind) -> String {
        kind == .year ? b.start.formatted(.dateTime.month(.wide).year())
                      : b.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    @ViewBuilder private func byBook(_ p: Period) -> some View {
        let inRange = sessions.filter { Calc.inRange($0.day, p.start, p.end) && $0.minutes > 0 }
        let grouped = Dictionary(grouping: inRange) { $0.book?.uid }
        let rows = Array(grouped.map { entry in
            BookTime(id: entry.key?.uuidString ?? "none",
                     book: entry.value.first?.book,
                     minutes: entry.value.reduce(0) { $0 + $1.minutes })
        }
        .sorted { $0.minutes > $1.minutes }
        .prefix(8))
        if rows.isEmpty {
            Text("No minutes logged in this period.").foregroundStyle(.secondary)
        } else {
            let top = Double(rows.first?.minutes ?? 1)
            VStack(spacing: 14) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(row.book?.title ?? "Unassigned reading").font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text(fmtMinutes(row.minutes)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Bar(value: Double(row.minutes) / top,
                            color: row.book.map { Color(hexString: $0.colorHex) } ?? .secondary,
                            height: 10)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Shown above the chart while a bar is pressed.
struct DayPopup: View {
    let title: String
    let minutes: Int
    let pages: Int

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            if minutes == 0 && pages == 0 {
                Text("No reading").font(.subheadline.weight(.semibold))
            } else {
                Text("\(fmtMinutes(minutes)) · \(plural(pages, "page"))")
                    .font(.subheadline.weight(.bold)).monospacedDigit()
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.25)))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }
}

struct Figure: Identifiable {
    var id: String { label }
    let value: String
    let label: String
    var highlight = false
}

struct BookTime: Identifiable {
    let id: String
    let book: Book?
    let minutes: Int
}

struct MonthGrid: View {
    let month: Date
    let sessions: [ReadingSession]
    let dailyGoal: Int

    var body: some View {
        let cal = Calc.cal
        let start = Calc.month(of: month).0
        let count = cal.range(of: .day, in: .month, for: start)!.count
        let lead = (cal.component(.weekday, from: start) + 5) % 7
        var perDay: [Date: Int] = [:]
        var readDays = Set<Date>()
        for s in sessions {
            perDay[Calc.day(s.day), default: 0] += s.minutes
            if s.minutes > 0 || s.pages > 0 { readDays.insert(Calc.day(s.day)) }
        }
        let goal = max(dailyGoal, 1)
        let today = Calc.day(.now)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

        return LazyVGrid(columns: columns, spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 1) }
            ForEach(0..<count, id: \.self) { i in
                let d = cal.date(byAdding: .day, value: i, to: start)!
                let m = perDay[d] ?? 0
                let read = readDays.contains(d)
                let level = !read ? 0 : (m >= goal ? 3 : (m * 2 >= goal ? 2 : 1))
                Text("\(i + 1)")
                    .font(.caption.weight(level == 3 ? .bold : .regular))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .background(fill(level), in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(level >= 2 ? Color.goldInk : .secondary)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(d == today ? Color.primary : .clear, lineWidth: 2))
                    .accessibilityLabel("\(d.formatted(date: .abbreviated, time: .omitted)): \(read ? fmtMinutes(m) : "no reading")")
            }
        }
    }

    private func fill(_ level: Int) -> Color {
        switch level {
        case 3: return .gold
        case 2: return .gold.opacity(0.6)
        case 1: return .gold.opacity(0.3)
        default: return .card
        }
    }
}
