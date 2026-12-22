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
        _pagesText = State(initialValue: s.map { $0.pages > 0 ? "\($0.pages)" : "" } ?? "")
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
            .onAppear { if draft.session == nil && draft.minutes == nil { minutesFocused = true } }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let minutes = max(0, Int(minutesText) ?? 0)
        let pages = max(0, Int(pagesText) ?? 0)
        guard minutes > 0 || pages > 0 else { return }
        let b = selected
        let end = b != nil ? Int(endText) : nil
        let dayStart = Calc.day(day)
        let start = startPage

        let s: ReadingSession
        if let existing = draft.session {
            s = existing
            s.day = dayStart
            s.minutes = minutes
            s.pages = pages
        } else {
            s = ReadingSession(day: dayStart, minutes: minutes, pages: pages)
            ctx.insert(s)
        }
        s.book = b
        s.startPage = b != nil ? start : nil
        s.endPage = end

        var message = draft.session == nil
            ? "Logged " + [minutes > 0 ? fmtMinutes(minutes) : nil, pages > 0 ? plural(pages, "page") : nil].compactMap { $0 }.joined(separator: " · ")
            : "Entry updated"

        if let b {
            b.lastActivity = .now
            if let end, end > b.currentPage || draft.session != nil { b.currentPage = end }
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

        if draft.fromTimer { timer.reset(keepBook: false) }
        toaster.show(message)
        dismiss()
    }
}

// MARK: - Goals

struct GoalsSheet: View {
    @Environment(GoalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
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
