import SwiftData
import SwiftUI

/// Log (or edit) a reading session: minutes, pages, or both.
struct LogSheet: View {
    let draft: LogDraft
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(ReadingTimer.self) private var timer
    @Environment(Toaster.self) private var toaster
    @Query(sort: \Book.lastActivity, order: .reverse) private var books: [Book]

    @State private var bookID: UUID?
    @State private var day: Date
    @State private var minutesText: String
    @State private var pagesText: String
    @State private var endText: String
    @State private var finished = false
    @State private var confirmDelete = false
    @FocusState private var minutesFocused: Bool

    init(draft: LogDraft) {
        self.draft = draft
        let s = draft.session
        _bookID = State(initialValue: s?.book?.uid ?? draft.book?.uid)
        _day = State(initialValue: s?.day ?? .now)
        _minutesText = State(initialValue: s.map { $0.minutes > 0 ? "\($0.minutes)" : "" } ?? draft.minutes.map { "\($0)" } ?? "")
        _pagesText = State(initialValue: s.map { $0.pages > 0 ? "\($0.pages)" : "" } ?? draft.pages.map { "\($0)" } ?? "")
        _endText = State(initialValue: s?.endPage.map { "\($0)" } ?? "")
    }

    private var selected: Book? { books.first { $0.uid == bookID } }
    private var choices: [Book] { books.filter { $0.shelf != .done || $0.uid == bookID } }

    private var startPage: Int {
        if let s = draft.session, s.book?.uid == bookID, let sp = s.startPage { return sp }
        return selected?.currentPage ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Book", selection: $bookID) {
                        Text("No particular book").tag(UUID?.none)
                        ForEach(choices) { b in Text(b.title).tag(UUID?.some(b.uid)) }
                    }
                    DatePicker("Date", selection: $day, in: ...Date.now, displayedComponents: .date)
                }

                Section("Time") {
                    LabeledContent("Minutes") {
                        TextField("0", text: $minutesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($minutesFocused)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([10, 15, 20, 30, 45, 60, 90], id: \.self) { m in
                                Button(fmtMinutes(m)) { minutesText = "\(m)" }
                                    .buttonStyle(PillStyle(variant: minutesText == "\(m)" ? .primary : .outline, small: true))
                            }
                            Button("+5") { minutesText = "\((Int(minutesText) ?? 0) + 5)" }
                                .buttonStyle(PillStyle(variant: .outline, small: true))
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    LabeledContent("Pages read") {
                        TextField("0", text: $pagesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    .onChange(of: pagesText) { _, v in
                        guard selected != nil else { return }
                        if let p = Int(v), p > 0 { endText = "\(startPage + p)" } else if v.isEmpty { endText = "" }
                    }
                    if let b = selected {
                        LabeledContent("Now on page") {
                            TextField("—", text: $endText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                        }
                        .onChange(of: endText) { _, v in
                            if let e = Int(v), e > startPage { pagesText = "\(e - startPage)" }
                            if let e = Int(v), b.totalPages > 0, e >= b.totalPages { finished = true }
                        }
                        if b.shelf != .done {
                            Toggle("I finished this book", isOn: $finished)
                        }
                    }
                } header: {
                    Text("Pages")
                } footer: {
                    if let b = selected {
                        Text("Starting from page \(startPage)\(b.totalPages > 0 ? " of \(b.totalPages)" : "").")
                    }
                }

                if draft.session != nil {
                    Section {
                        Button("Delete entry", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(draft.session == nil ? "Log reading" : "Edit entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled((Int(minutesText) ?? 0) <= 0 && (Int(pagesText) ?? 0) <= 0)
                }
            }
            .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete entry", role: .destructive) {
                    if let s = draft.session { ctx.delete(s) }
                    toaster.show("Entry deleted")
                    dismiss()
                }
            }
            .onChange(of: bookID) { _, _ in endText = "" }
            .onAppear {
                // Pages counted on the timer card: fill in the page you ended on too.
                if draft.session == nil, let p = draft.pages, p > 0, selected != nil {
                    endText = "\(startPage + p)"
                }
                if draft.session == nil && draft.minutes == nil && draft.pages == nil { minutesFocused = true }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let minutes = max(0, Int(minutesText) ?? 0)
        let pages = max(0, Int(pagesText) ?? 0)
        guard minutes > 0 || pages > 0 else { return }
        let b = selected
        let message = Reading.log(existing: draft.session, book: b, day: day, minutes: minutes, pages: pages,
                                  startPage: startPage, endPage: b != nil ? Int(endText) : nil,
                                  finished: finished, ctx: ctx)
        if draft.fromTimer { timer.reset(keepBook: false) }
        toaster.show(message)
        dismiss()
    }
}

// MARK: - Finish a timed session

/// Small bottom sheet after "Finish & log": check minutes and pages, then save with
/// the button at the bottom. Swiping it away keeps the paused timer.
struct FinishSheet: View {
    let draft: LogDraft
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(ReadingTimer.self) private var timer
    @Environment(Router.self) private var router
    @Environment(Toaster.self) private var toaster

    private enum Field { case minutes, pages, end }
    @FocusState private var focus: Field?
    @State private var minutes: Int
    @State private var pages: Int
    @State private var endText: String
    @State private var finished = false
    @State private var contentHeight: CGFloat = 340

    init(draft: LogDraft) {
        self.draft = draft
        let p = draft.pages ?? 0
        _minutes = State(initialValue: draft.minutes ?? 0)
        _pages = State(initialValue: p)
        _endText = State(initialValue: "\((draft.book?.currentPage ?? 0) + p)")
    }

    private var startPage: Int { draft.book?.currentPage ?? 0 }
    private var reachedEnd: Bool {
        guard let b = draft.book, b.totalPages > 0 else { return false }
        return pages > 0 && startPage + pages >= b.totalPages
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                HStack(spacing: 12) {
                    tile("Minutes", value: $minutes, step: 5, field: .minutes)
                    tile("Pages", value: $pages, step: 1, field: .pages)
                }
                if let b = draft.book {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Now on page")
                            Spacer()
                            TextField("0", text: $endText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.body.weight(.semibold))
                                .focused($focus, equals: .end)
                                .frame(width: 80)
                                .accessibilityLabel("Now on page")
                            if b.totalPages > 0 { Text("of \(b.totalPages)").foregroundStyle(.secondary) }
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                        .onTapGesture { focus = .end }
                        if b.shelf != .done {
                            Divider()
                            Toggle("I finished this book", isOn: $finished).frame(minHeight: 48)
                        }
                    }
                    .padding(.horizontal, 16)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Save") { save() }
                .buttonStyle(PillStyle(variant: .primary, fill: true))
                .disabled(minutes <= 0 && pages <= 0)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.appBG)
        }
        .background(Color.appBG)
        .onChange(of: endText) { _, v in
            if focus == .end { pages = max(0, (Int(v.prefix(5)) ?? 0) - startPage) }
        }
        .onChange(of: pages) { _, p in
            if focus != .end { endText = "\(startPage + p)" }
        }
        .onChange(of: focus) { old, _ in
            if old == .end { endText = "\(startPage + pages)" }
        }
        .onChange(of: reachedEnd, initial: true) { _, done in finished = done }
        .presentationDetents([.height(contentHeight + 72)])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: 14) {
            if let b = draft.book {
                CoverView(book: b, compact: true).frame(width: 46)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Session finished").font(.subheadline).foregroundStyle(.secondary)
                Text(draft.book?.title ?? "No particular book").font(.serif(.title3)).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("More") {
                router.sheet = .log(LogDraft(book: draft.book, minutes: minutes > 0 ? minutes : nil,
                                             pages: pages > 0 ? pages : nil, fromTimer: true))
            }
            .buttonStyle(PillStyle(variant: .outline, small: true))
            .accessibilityHint("Change the book or date")
        }
    }

    private func tile(_ label: String, value: Binding<Int>, step: Int, field: Field) -> some View {
        let text = Binding<String>(
            get: { value.wrappedValue > 0 ? "\(value.wrappedValue)" : "" },
            set: { value.wrappedValue = max(0, Int($0.prefix(4)) ?? 0) })
        return VStack(spacing: 8) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 40, weight: .bold, design: .serif))
                .focused($focus, equals: field)
                .accessibilityLabel(label)
            HStack(spacing: 8) {
                Button { focus = nil; value.wrappedValue = max(0, value.wrappedValue - step) } label: { Text("−\(step)") }
                    .buttonStyle(PillStyle(variant: .outline, small: true, fill: true))
                    .disabled(value.wrappedValue == 0)
                    .accessibilityLabel("\(step) fewer \(label.lowercased())")
                Button { focus = nil; value.wrappedValue += step } label: { Text("+\(step)") }
                    .buttonStyle(PillStyle(variant: .outline, small: true, fill: true))
                    .accessibilityLabel("\(step) more \(label.lowercased())")
            }
        }
        .padding(14)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
    }

    private func save() {
        guard minutes > 0 || pages > 0 else { return }
        let message = Reading.log(book: draft.book, minutes: minutes, pages: pages, startPage: startPage,
                                  endPage: draft.book != nil && pages > 0 ? startPage + pages : nil,
                                  finished: finished, ctx: ctx)
        timer.reset(keepBook: false)
        toaster.show(message)
        dismiss()
    }
}

// MARK: - Goals

struct GoalsSheet: View {
    @Environment(GoalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(ReadingReminders.enabledKey) private var remindersOn = true
    @State private var notificationsDenied = false
    @State private var g = Goals()

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("Remind me if I haven’t read", isOn: $remindersOn)
                    if remindersOn && notificationsDenied {
                        Button("Allow notifications in Settings") {
                            if let url = URL(string: "app-settings:") { openURL(url) }
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text(remindersOn && notificationsDenied
                         ? "Notifications are turned off for Reading Log, so reminders can’t appear."
                         : "At 6 PM and again at 8 PM, only on days you haven’t logged any reading.")
                }
                .task(id: remindersOn) {
                    if remindersOn { await ReadingReminders.requestPermission() }
                    notificationsDenied = await ReadingReminders.isDenied()
                }

                Section {
                    field("Minutes", $g.dayMinutes)
                    field("Pages", $g.dayPages)
                } header: { Text("Every day") }

                Section("Every month") {
                    hours("Hours", $g.monthMinutes)
                    field("Pages", $g.monthPages)
                    field("Books finished", $g.monthBooks)
                }

                Section {
                    hours("Hours", $g.yearMinutes)
                    field("Pages", $g.yearPages)
                    field("Books finished", $g.yearBooks)
                } header: {
                    Text("This year")
                } footer: {
                    Text("Set a goal to 0 to hide it.")
                }
            }
            .navigationTitle("Goals & settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.update(g); dismiss() }
                }
            }
            .onAppear { g = store.goals }
        }
    }

    private func field(_ label: String, _ value: Binding<Int>) -> some View {
        LabeledContent(label) {
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }
    }

    /// Edits a minutes value in hours.
    private func hours(_ label: String, _ minutes: Binding<Int>) -> some View {
        let h = Binding<Double>(
            get: { Double(minutes.wrappedValue) / 60 },
            set: { minutes.wrappedValue = max(0, Int(($0 * 60).rounded())) }
        )
        return LabeledContent(label) {
            TextField("0", value: h, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }
}
