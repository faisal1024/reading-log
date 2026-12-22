import SwiftData
import SwiftUI

struct HistoryView: View {
    @Environment(Router.self) private var router
    @Environment(Toaster.self) private var toaster
    @Environment(\.modelContext) private var ctx
    @Query(sort: [SortDescriptor(\ReadingSession.day, order: .reverse),
                  SortDescriptor(\ReadingSession.created, order: .reverse)])
    private var sessions: [ReadingSession]

    private var days: [DayGroup] {
        var order: [Date] = []
        var groups: [Date: [ReadingSession]] = [:]
        for s in sessions {
            let d = Calc.day(s.day)
            if groups[d] == nil { order.append(d) }
            groups[d, default: []].append(s)
        }
        return order.map { DayGroup(day: $0, items: groups[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing logged yet", systemImage: "book")
                    } description: {
                        Text("Start a timer on a book or tap Log reading.")
                    } actions: {
                        Button("Log reading") { router.sheet = .log(LogDraft()) }
                            .buttonStyle(PillStyle(variant: .primary))
                    }
                } else {
                    List {
                        ForEach(days) { group in
                            Section {
                                ForEach(group.items) { s in
                                    Button { router.sheet = .log(LogDraft(session: s)) } label: { SessionRow(session: s) }
                                        .buttonStyle(.plain)
                                        .swipeActions {
                                            Button("Delete", role: .destructive) {
                                                ctx.delete(s)
                                                toaster.show("Entry deleted")
                                            }
                                        }
                                }
                            } header: {
                                HStack {
                                    Text(dayTitle(group.day))
                                    Spacer()
                                    Text(daySummary(group.items))
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .bandNavigationBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.sheet = .log(LogDraft()) } label: { Label("Log reading", systemImage: "plus") }
                }
            }
            .timerBar()
        }
    }

    private func dayTitle(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "Today" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        let sameYear = Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
        return sameYear ? d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
                        : d.formatted(.dateTime.month(.abbreviated).day().year())
    }

    private func daySummary(_ items: [ReadingSession]) -> String {
        let m = items.reduce(0) { $0 + $1.minutes }, p = items.reduce(0) { $0 + $1.pages }
        return [m > 0 ? fmtMinutes(m) : nil, p > 0 ? "\(p) pages" : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

struct DayGroup: Identifiable {
    let day: Date
    let items: [ReadingSession]
    var id: Date { day }
}

struct SessionRow: View {
    let session: ReadingSession

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3)
                .fill(session.book.map { Color(hexString: $0.colorHex) } ?? Color.secondary.opacity(0.3))
                .frame(width: 10, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.book?.title ?? "Unassigned reading").font(.body.weight(.semibold)).lineLimit(1)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit entry")
    }

    private var detail: String {
        [session.minutes > 0 ? fmtMinutes(session.minutes) : nil,
         session.pages > 0 ? plural(session.pages, "page") : nil,
         session.endPage.map { "to p. \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
}
