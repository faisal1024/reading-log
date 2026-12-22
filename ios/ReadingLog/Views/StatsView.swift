import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Environment(GoalStore.self) private var goalStore
    @Query private var sessions: [ReadingSession]
    @Query private var books: [Book]
    @State private var kind: PeriodKind = .week
    @State private var offset = 0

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
            Figure(value: elapsedDays > 0 ? fmtMinutes(t.minutes / elapsedDays) : "0m", label: "daily average"),
            Figure(value: "\(t.days) / \(elapsedDays)", label: "days read"),
            Figure(value: plural(streak.current, "day"), label: "streak · best \(streak.best)"),
        ]
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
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
                    .opacity(b.isCurrent || b.minutes > 0 ? 1 : 0.6)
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
