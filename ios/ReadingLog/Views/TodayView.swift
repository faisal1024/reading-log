import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(Router.self) private var router
    @Environment(GoalStore.self) private var goalStore
    @Query private var sessions: [ReadingSession]
    @Query(sort: \Book.lastActivity, order: .reverse) private var books: [Book]

    private var reading: [Book] { books.filter { $0.shelf == .reading } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    hero
                    GoalsSection(sessions: sessions, books: books)
                    currentlyReading
                }
                .padding(.bottom, 32)
            }
            .background {
                VStack(spacing: 0) { Color.band; Color.appBG }.ignoresSafeArea()
            }
            .navigationTitle("Reading Log")
            .navigationBarTitleDisplayMode(.inline)
            .bandNavigationBar()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { router.sheet = .goals } label: { Label("Settings", systemImage: "gearshape") }
                        .tint(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.sheet = .log(LogDraft())
                    } label: {
                        Label("Log reading", systemImage: "plus.circle.fill")
                    }
                    .tint(.gold)
                }
            }
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
        }
    }

    // MARK: Hero

    private var hero: some View {
        let today = Calc.day(.now)
        let tomorrow = Calc.cal.date(byAdding: .day, value: 1, to: today)!
        let t = Calc.totals(sessions, today, tomorrow)
        let g = goalStore.goals
        let streak = Calc.streaks(sessions).current
        let hasGoal = g.dayMinutes > 0 || g.dayPages > 0
        let reached = hasGoal && t.minutes >= g.dayMinutes && t.pages >= g.dayPages
        let headline = reached ? "Goal reached today" : (t.minutes > 0 || t.pages > 0 ? "Keep going" : "Today’s reading")

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).font(.serif(.largeTitle))
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .foregroundStyle(Color.mist)
            }
            HStack(alignment: .top, spacing: 16) {
                DayRing(value: t.minutes, goal: g.dayMinutes, unit: "min", name: "minutes", color: .gold)
                DayRing(value: t.pages, goal: g.dayPages, unit: t.pages == 1 ? "page" : "pages", name: "pages", color: .pageMint)
            }
            HStack(spacing: 16) {
                fact(plural(streak, "day"), "current streak")
                fact("\(reading.count)", reading.count == 1 ? "book on the go" : "books on the go")
            }
            TimerCard()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.band)
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.serif(.title2))
            Text(label).font(.footnote).foregroundStyle(Color.mist)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Currently reading

    private var currentlyReading: some View {
        VStack(spacing: 16) {
            HStack {
                SectionTitle(text: "Currently reading")
                Button("Add book") { router.sheet = .book(nil) }
                    .buttonStyle(PillStyle(variant: .outline, small: true))
            }
            if reading.isEmpty {
                EmptyShelf()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 24) {
                    ForEach(reading) { BookCard(book: $0) }
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

/// Today's minutes or pages in a ring that fills toward the daily goal.
struct DayRing: View {
    let value: Int
    let goal: Int
    let unit: String
    let name: String
    let color: Color
    @Environment(Router.self) private var router

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Ring(progress: goal > 0 ? Double(value) / Double(goal) : 0, color: color, lineWidth: 11)
                VStack(spacing: 0) {
                    Text("\(value)").font(.system(size: 36, weight: .bold, design: .serif))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(unit).font(.footnote).foregroundStyle(Color.mist)
                }
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: 116)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(goal > 0 ? "\(value) of \(goal) \(name) read today" : "\(value) \(name) read today")
            if goal > 0 {
                Text(value >= goal ? "Goal of \(goal) reached" : "Goal \(goal)")
                    .font(.footnote).foregroundStyle(Color.mist)
                    .frame(minHeight: 32)
                    .accessibilityHidden(true)
            } else {
                Button("Set a goal") { router.sheet = .goals }
                    .font(.footnote.weight(.semibold)).foregroundStyle(color)
                    .buttonStyle(.plain)
                    .frame(minWidth: 88, minHeight: 32)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Set a daily \(name) goal")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// A sideways row of small covers; tap one to choose the book being timed.
struct BookPickerRow: View {
    let books: [Book]
    let current: Book?
    @Environment(ReadingTimer.self) private var timer

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !books.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(books) { b in cover(b).id(b.uid) }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                    }
                    // Let covers scroll to the card's edges.
                    .padding(.horizontal, -20)
                    .onAppear { if let id = timer.bookID { proxy.scrollTo(id, anchor: .center) } }
                    .onChange(of: timer.bookID) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }
            HStack(spacing: 4) {
                Text(current?.title ?? (books.isEmpty ? "No particular book" : "Tap a book to choose it"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(current == nil ? Color.mist : .white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if current != nil {
                    Button { timer.select(nil) } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mist)
                            .frame(width: 44, height: 36, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Time without a book")
                }
            }
            .frame(minHeight: 36)
        }
        .sensoryFeedback(.selection, trigger: timer.bookID)
    }

    private func cover(_ b: Book) -> some View {
        let selected = timer.bookID == b.uid
        return Button { timer.select(b.uid, title: b.title) } label: {
            CoverView(book: b, compact: true)
                .frame(width: 60)
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 9, topTrailingRadius: 9)
                        .strokeBorder(selected ? Color.gold : .clear, lineWidth: 3)
                        .padding(-5)
                }
                .opacity(selected || current == nil ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct EmptyShelf: View {
    @Environment(Router.self) private var router

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(hex: [0x1e4d3b, 0xc9961c, 0x2f7d5b, 0x8a5a44][i]))
                        .frame(width: 20, height: [76, 62, 84, 56][i])
                }
            }
            .accessibilityHidden(true)
            Text("What are you reading?").font(.serif(.title3))
            Text("Add a book to track pages and progress, or just start the timer above and log minutes.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Add your first book") { router.sheet = .book(nil) }
                .buttonStyle(PillStyle(variant: .primary))
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 24))
    }
}

struct BookCard: View {
    let book: Book
    @Environment(Router.self) private var router
    @Environment(ReadingTimer.self) private var timer

    var body: some View {
        let live = timer.bookID == book.uid && timer.hasTime
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: book) {
                CoverView(book: book, showPercent: true)
                    .overlay {
                        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6, bottomTrailingRadius: 14, topTrailingRadius: 14)
                            .strokeBorder(live ? Color.gold : .clear, lineWidth: 3)
                            .padding(-4)
                    }
            }
            .buttonStyle(.plain)
            if book.totalPages > 0 { Bar(value: book.progress) }
            Text(meta).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            BookTimerButton(book: book)
            HStack(spacing: 8) {
                BookLogButton(book: book)
                Button("Edit") { router.sheet = .book(book) }
                    .buttonStyle(PillStyle(variant: .outline, small: true))
            }
        }
    }

    private var meta: String {
        let page = book.totalPages > 0 ? "Page \(book.currentPage) of \(book.totalPages)" : "Page \(book.currentPage)"
        let m = book.totalMinutes
        return m > 0 ? "\(page) · \(fmtMinutes(m))" : page
    }
}

struct TimerCard: View {
    @Environment(ReadingTimer.self) private var timer
    @Environment(Router.self) private var router
    @Environment(Toaster.self) private var toaster
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Book.lastActivity, order: .reverse) private var books: [Book]

    var body: some View {
        let reading = books.filter { $0.shelf == .reading }
        let current = books.first { $0.uid == timer.bookID }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Reading timer").font(.subheadline).foregroundStyle(Color.mist)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(clockString(timer.elapsed(at: context.date)))
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(timer.isRunning ? Color.gold : .white)
                        .contentTransition(.numericText())
                }
                .accessibilityAddTraits(.updatesFrequently)
            }
            BookPickerRow(books: reading, current: current)
            PageCounter(book: current)
            HStack(spacing: 10) {
                Button(timer.isRunning ? "Pause" : (timer.hasTime ? "Resume" : "Start")) {
                    timer.isRunning ? timer.pause() : timer.start()
                }
                .buttonStyle(PillStyle(variant: .primary, fill: true))
                Button("Finish & log") { Reading.finishTimer(timer, router: router, ctx: ctx) }
                    .buttonStyle(PillStyle(variant: .onDark, fill: true))
                    .disabled(!timer.hasProgress)
                Button {
                    timer.reset()
                    toaster.show("Timer reset")
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(PillStyle(variant: .onDark))
                .disabled(!timer.hasProgress)
                .accessibilityLabel("Reset timer")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.14)))
    }
}

/// Count pages as you read: +1 per page, − to undo a mis-tap,
/// tap the page number to type the page you're on.
struct PageCounter: View {
    let book: Book?
    @Environment(ReadingTimer.self) private var timer
    @State private var editing = false
    @State private var pageText = ""

    private var title: String {
        guard let b = book else { return plural(timer.pages, "page") }
        let page = b.currentPage + timer.pages
        return b.totalPages > 0 ? "Page \(page) of \(b.totalPages)" : "Page \(page)"
    }

    private var subtitle: String {
        if timer.pages > 0 { return book == nil ? "this session" : "+\(timer.pages) this session" }
        return book == nil ? "Tap +1 for each page" : "Tap +1 per page · tap here to type"
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if let b = book {
                    pageText = "\(b.currentPage + timer.pages)"
                    editing = true
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).monospacedDigit().foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text(subtitle).font(.caption).foregroundStyle(Color.mist).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(subtitle)")
            .accessibilityHint(book == nil ? "" : "Type the page you're on")

            Button { withAnimation(.snappy) { timer.addPages(-1) } } label: {
                Image(systemName: "minus").frame(minWidth: 20)
            }
            .buttonStyle(PillStyle(variant: .onDark))
            .disabled(timer.pages == 0)
            .accessibilityLabel("One page less")

            Button { withAnimation(.snappy) { timer.addPages(1) } } label: {
                Text("+1").font(.headline).frame(minWidth: 36)
            }
            .buttonStyle(PillStyle(variant: .primary))
            .accessibilityLabel("Add one page")
        }
        .padding(.leading, 14).padding(.trailing, 6)
        .frame(minHeight: 60)
        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .sensoryFeedback(.selection, trigger: timer.pages)
        .alert("What page are you on?", isPresented: $editing) {
            TextField("Page", text: $pageText).keyboardType(.numberPad)
            Button("Set") {
                if let p = Int(pageText), let b = book { timer.setPages(p - b.currentPage) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You started this session on page \(book?.currentPage ?? 0).")
        }
    }
}

// MARK: - Goals

struct GoalsSection: View {
    let sessions: [ReadingSession]
    let books: [Book]
    @Environment(GoalStore.self) private var goalStore
    @Environment(Router.self) private var router

    var body: some View {
        let g = goalStore.goals
        let now = Date.now
        let today = Calc.day(now)
        let tomorrow = Calc.cal.date(byAdding: .day, value: 1, to: today)!
        let month = Calc.month(of: now), year = Calc.year(of: now)
        let mS = month.0, mE = month.1, yS = year.0, yE = year.1
        let td = Calc.totals(sessions, today, tomorrow)
        let tm = Calc.totals(sessions, mS, mE)
        let ty = Calc.totals(sessions, yS, yE)
        let monthFrac = now.timeIntervalSince(mS) / mE.timeIntervalSince(mS)
        let yearFrac = now.timeIntervalSince(yS) / yE.timeIntervalSince(yS)
        let fm = Calc.finished(books, mS, mE), fy = Calc.finished(books, yS, yE)

        VStack(spacing: 16) {
            HStack {
                SectionTitle(text: "Goals")
                Button("Edit goals") { router.sheet = .goals }
                    .buttonStyle(PillStyle(variant: .outline, small: true))
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    GoalCard(title: "Today", rows: [
                        GoalRow(label: "Time", value: td.minutes, goal: g.dayMinutes, show: fmtMinutes),
                        GoalRow(label: "Pages", value: td.pages, goal: g.dayPages, show: { "\($0)" }),
                    ])
                    GoalCard(title: now.formatted(.dateTime.month(.wide)), rows: [
                        GoalRow(label: "Time", value: tm.minutes, goal: g.monthMinutes, show: fmtGoalTime, pace: monthFrac),
                        GoalRow(label: "Pages", value: tm.pages, goal: g.monthPages, show: { "\($0)" }, pace: monthFrac),
                        GoalRow(label: "Books finished", value: fm, goal: g.monthBooks, show: { "\($0)" }),
                    ])
                    GoalCard(title: now.formatted(.dateTime.year()), rows: [
                        GoalRow(label: "Time", value: ty.minutes, goal: g.yearMinutes, show: fmtGoalTime, pace: yearFrac),
                        GoalRow(label: "Pages", value: ty.pages, goal: g.yearPages, show: { "\($0)" }, pace: yearFrac),
                        GoalRow(label: "Books finished", value: fy, goal: g.yearBooks, show: { "\($0)" }, pace: yearFrac, unit: "book"),
                    ])
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

struct GoalRow: Identifiable {
    let id = UUID()
    let label: String
    let value: Int
    let goal: Int
    let show: (Int) -> String
    var pace: Double? = nil
    var unit: String? = nil

    var paceText: String? {
        guard let pace, goal > 0, value < goal else { return nil }
        let expected = Double(goal) * pace
        if Double(value) >= expected { return "Ahead of pace" }
        let gap = Int((expected - Double(value)).rounded(.up))
        if let unit { return "\(plural(gap, unit)) behind pace" }
        return "\(show(gap)) behind pace"
    }
}

struct GoalCard: View {
    let title: String
    let rows: [GoalRow]

    var body: some View {
        let active = rows.filter { $0.goal > 0 }
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.serif(.title3))
            if active.isEmpty {
                Text("No goals set.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(active) { row in
                let p = Double(row.value) / Double(row.goal)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(row.label).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(row.show(row.value)) / \(row.show(row.goal))").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Bar(value: p, color: p >= 1 ? .gold : .bar, height: 10)
                    if let pace = row.paceText {
                        Text(pace).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: 280, alignment: .topLeading)
        .frame(minHeight: 200, alignment: .topLeading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
    }
}
