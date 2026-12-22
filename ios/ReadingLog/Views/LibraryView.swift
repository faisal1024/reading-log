import SwiftData
import SwiftUI

enum LibraryFilter: String, CaseIterable, Identifiable {
    case reading = "Reading", want = "Want", done = "Finished", all = "All"
    var id: String { rawValue }
}

struct LibraryView: View {
    @Environment(Router.self) private var router
    @Environment(ReadingTimer.self) private var timer
    @Query(sort: \Book.lastActivity, order: .reverse) private var books: [Book]
    @State private var filter: LibraryFilter = .reading
    @State private var query = ""

    private var filtered: [Book] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = books.filter { b in
            let shelfOK: Bool
            switch filter {
            case .reading: shelfOK = b.shelf == .reading
            case .want: shelfOK = b.shelf == .want
            case .done: shelfOK = b.shelf == .done
            case .all: shelfOK = true
            }
            return shelfOK && (q.isEmpty || "\(b.title) \(b.author)".lowercased().contains(q))
        }
        if filter == .done {
            return list.sorted { ($0.finished ?? .distantPast) > ($1.finished ?? .distantPast) }
        }
        return list
    }

    private func count(_ f: LibraryFilter) -> Int {
        switch f {
        case .reading: return books.filter { $0.shelf == .reading }.count
        case .want: return books.filter { $0.shelf == .want }.count
        case .done: return books.filter { $0.shelf == .done }.count
        case .all: return books.count
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Shelf", selection: $filter) {
                        ForEach(LibraryFilter.allCases) { f in
                            Text("\(f.rawValue) \(count(f))").tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
                if filtered.isEmpty {
                    if books.isEmpty {
                        EmptyShelf().listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    } else {
                        ContentUnavailableView(query.isEmpty ? "Nothing on this shelf yet" : "No matches",
                                               systemImage: "books.vertical")
                            .listRowBackground(Color.clear)
                    }
                } else {
                    ForEach(filtered) { book in
                        NavigationLink(value: book) {
                            LibraryRow(book: book, live: timer.bookID == book.uid && timer.hasTime)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Title or author")
            .navigationTitle("Library")
            .bandNavigationBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.sheet = .book(nil) } label: { Label("Add book", systemImage: "plus") }
                }
            }
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .timerBar()
        }
    }
}

struct LibraryRow: View {
    let book: Book
    let live: Bool

    var body: some View {
        HStack(spacing: 14) {
            CoverView(book: book, compact: true).frame(width: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).font(.serif(.headline)).lineLimit(2)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                if book.shelf == .reading && book.totalPages > 0 {
                    Bar(value: book.progress, height: 6).padding(.top, 2)
                }
            }
            if live {
                Image(systemName: "timer").foregroundStyle(Color.gold).accessibilityLabel("Timer running")
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        var parts: [String] = []
        if !book.author.isEmpty { parts.append(book.author) }
        if book.totalPages > 0 { parts.append("\(book.totalPages) pages") }
        if book.totalMinutes > 0 { parts.append("\(fmtMinutes(book.totalMinutes)) read") }
        if book.shelf == .done, let f = book.finished {
            parts.append("Finished \(f.formatted(date: .abbreviated, time: .omitted))")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Book detail

struct BookDetailView: View {
    let book: Book
    @Environment(Router.self) private var router
    @Environment(Toaster.self) private var toaster
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        if book.isDeleted || book.modelContext == nil {
            ContentUnavailableView("Book removed", systemImage: "book.closed")
        } else {
            content
        }
    }

    private var content: some View {
        let sessions = (book.sessions ?? []).sorted { ($0.day, $0.created) > ($1.day, $1.created) }
        let pagesLogged = sessions.reduce(0) { $0 + $1.pages }
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 18) {
                    CoverView(book: book).frame(width: 120)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(book.title).font(.serif(.title2))
                        if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary) }
                        let meta = [book.year > 0 ? "\(book.year)" : nil, book.genres.isEmpty ? nil : book.genres.joined(separator: ", ")]
                            .compactMap { $0 }.joined(separator: " · ")
                        if !meta.isEmpty { Text(meta).font(.footnote).foregroundStyle(.secondary) }
                        Text(book.shelf.label)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Color.card, in: Capsule())
                    }
                }

                if book.totalPages > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Bar(value: book.progress, height: 10)
                        Text("Page \(book.currentPage) of \(book.totalPages) · \(book.percent)%")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 0) {
                    figure(fmtMinutes(book.totalMinutes), "time read")
                    figure("\(sessions.count)", sessions.count == 1 ? "session" : "sessions")
                    figure("\(pagesLogged)", "pages logged")
                }
                .padding(.vertical, 12)
                .overlay(alignment: .top) { Divider() }
                .overlay(alignment: .bottom) { Divider() }

                actions

                if !book.summary.isEmpty {
                    Text(book.summary).font(.body).foregroundStyle(.secondary)
                }

                if !sessions.isEmpty {
                    Text("Sessions").font(.serif(.title3))
                    VStack(spacing: 0) {
                        ForEach(sessions.prefix(30)) { s in
                            Button { router.sheet = .log(LogDraft(session: s)) } label: {
                                HStack {
                                    Text(s.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                    Spacer()
                                    Text(sessionText(s)).foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(Color.appBG)
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .bandNavigationBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = true } }
        }
        .sheet(isPresented: $editing) {
            BookEditor(book: book) {
                // Leave this screen first, then delete, so nothing shows a removed book.
                let doomed = book
                editing = false
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    ctx.delete(doomed)
                    toaster.show("Book removed")
                }
            }
        }
        .timerBar()
    }

    @ViewBuilder private var actions: some View {
        switch book.shelf {
        case .reading:
            VStack(spacing: 10) {
                BookTimerButton(book: book)
                HStack(spacing: 10) {
                    BookLogButton(book: book)
                    Button("Mark finished") {
                        book.shelf = .done
                        book.finished = .now
                        if book.totalPages > 0 { book.currentPage = book.totalPages }
                        toaster.show("Finished “\(book.title)” — nice!")
                    }
                    .buttonStyle(PillStyle(variant: .outline, small: true, fill: true))
                }
            }
        case .want:
            Button("Start reading") {
                book.shelf = .reading
                book.started = .now
                book.lastActivity = .now
            }
            .buttonStyle(PillStyle(variant: .primary, fill: true))
        case .done:
            if let f = book.finished {
                Label("Finished \(f.formatted(date: .long, time: .omitted))", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.good)
            }
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.serif(.title2))
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func sessionText(_ s: ReadingSession) -> String {
        [s.minutes > 0 ? fmtMinutes(s.minutes) : nil, s.pages > 0 ? plural(s.pages, "page") : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
