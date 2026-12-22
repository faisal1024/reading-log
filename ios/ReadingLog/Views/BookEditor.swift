import SwiftData
import SwiftUI

/// Add or edit a book. Search fills in the details and cover from Open Library.
struct BookEditor: View {
    let book: Book?
    /// When set, the caller handles deleting (used by the book's own screen).
    var onDelete: (() -> Void)? = nil

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(Toaster.self) private var toaster
    @Query private var allBooks: [Book]

    @State private var title = ""
    @State private var author = ""
    @State private var totalText = ""
    @State private var currentText = ""
    @State private var shelf: Shelf = .reading
    @State private var color = Palette.covers[0]
    @State private var coverURL = ""
    @State private var year = 0
    @State private var genres: [String] = []
    @State private var summary = ""

    @State private var query = ""
    @State private var results: [BookHit] = []
    @State private var searching = false
    @State private var searchNote = ""
    @State private var confirmDelete = false

    init(book: Book?, onDelete: (() -> Void)? = nil) {
        self.book = book
        self.onDelete = onDelete
        if let b = book {
            _title = State(initialValue: b.title)
            _author = State(initialValue: b.author)
            _totalText = State(initialValue: b.totalPages > 0 ? "\(b.totalPages)" : "")
            _currentText = State(initialValue: b.currentPage > 0 ? "\(b.currentPage)" : "")
            _shelf = State(initialValue: b.shelf)
            _color = State(initialValue: b.colorHex)
            _coverURL = State(initialValue: b.coverURL)
            _year = State(initialValue: b.year)
            _genres = State(initialValue: b.genres)
            _summary = State(initialValue: b.summary)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search title, author or ISBN", text: $query)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.search)
                            .onSubmit { Task { await search(query) } }
                        if searching { ProgressView() }
                    }
                    ForEach(results) { hit in
                        Button { Task { await pick(hit) } } label: { HitRow(hit: hit) }
                            .buttonStyle(.plain)
                    }
                } header: {
                    Text(book == nil ? "Find your book" : "Find cover & details")
                } footer: {
                    if !searchNote.isEmpty { Text(searchNote) }
                }
                .task(id: query) {
                    let q = query.trimmingCharacters(in: .whitespaces)
                    guard q.count >= 3 else { results = []; return }
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled else { return }
                    await search(q)
                }

                if !coverURL.isEmpty || year > 0 || !genres.isEmpty || !summary.isEmpty {
                    Section("Details") {
                        HStack(alignment: .top, spacing: 14) {
                            if let url = URL(string: coverURL), coverURL.hasPrefix("https://") {
                                AsyncImage(url: url) { phase in
                                    if let image = phase.image { image.resizable().scaledToFill() } else { Color.card }
                                }
                                .frame(width: 64, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                let meta = [year > 0 ? "\(year)" : nil, genres.isEmpty ? nil : genres.joined(separator: ", ")]
                                    .compactMap { $0 }.joined(separator: " · ")
                                if !meta.isEmpty { Text(meta).font(.footnote).foregroundStyle(.secondary) }
                                if !summary.isEmpty { Text(summary).font(.footnote).lineLimit(6) }
                            }
                        }
                        if !coverURL.isEmpty {
                            Button("Remove cover", role: .destructive) { coverURL = "" }
                        }
                    }
                }

                Section("Book") {
                    TextField("Title", text: $title)
                    TextField("Author", text: $author)
                    LabeledContent("Total pages") {
                        TextField("Unknown", text: $totalText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Current page") {
                        TextField("0", text: $currentText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    Picker("Shelf", selection: $shelf) {
                        ForEach(Shelf.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Cover colour") {
                    HStack(spacing: 10) {
                        ForEach(Palette.covers, id: \.self) { hex in
                            Circle()
                                .fill(Color(hexString: hex))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().strokeBorder(Color.primary, lineWidth: hex == color ? 3 : 0).padding(-4))
                                .onTapGesture { color = hex }
                                .accessibilityLabel("Colour \(hex)")
                                .accessibilityAddTraits(hex == color ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.vertical, 6)
                }

                if book != nil {
                    Section {
                        Button("Delete book", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(book == nil ? "Add a book" : "Edit book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this book?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete book", role: .destructive) { delete() }
            } message: {
                Text("Its reading sessions stay in your history.")
            }
            .onAppear {
                if book == nil { color = Palette.covers[allBooks.count % Palette.covers.count] }
            }
        }
    }

    private func search(_ q: String) async {
        searching = true
        defer { searching = false }
        do {
            results = try await OpenLibrary.search(q)
            searchNote = results.isEmpty ? "No matches. Try adding the author’s name." : ""
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            searchNote = "Couldn’t search right now. Check your connection, or type the details below."
        }
    }

    private func pick(_ hit: BookHit) async {
        title = hit.title
        if !hit.author.isEmpty { author = hit.author }
        if let p = hit.pages { totalText = "\(p)" }
        coverURL = hit.cover
        year = hit.year ?? 0
        genres = hit.genres
        summary = ""
        results = []
        query = ""
        searchNote = hit.pages != nil ? "Check the page count matches your edition." : ""
        if let s = await OpenLibrary.summary(workKey: hit.workKey), title == hit.title { summary = s }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        guard !cleanTitle.isEmpty else { return }
        let total = Int(totalText) ?? 0
        let current = Int(currentText) ?? 0
        let target: Book
        if let b = book {
            target = b
        } else {
            target = Book(title: cleanTitle, colorHex: color)
            ctx.insert(target)
        }
        let wasDone = target.shelf == .done
        target.title = cleanTitle
        target.author = author.trimmingCharacters(in: .whitespaces)
        target.totalPages = max(0, total)
        target.currentPage = total > 0 ? min(max(0, current), total) : max(0, current)
        target.shelf = shelf
        target.colorHex = color
        target.coverURL = coverURL
        target.year = year
        target.genres = genres
        target.summary = summary
        target.lastActivity = .now
        if shelf == .reading && target.started == nil { target.started = .now }
        if shelf == .done && !wasDone {
            target.finished = .now
            if target.totalPages > 0 { target.currentPage = target.totalPages }
        }
        if shelf != .done { target.finished = nil }
        toaster.show(book == nil ? "Added “\(cleanTitle)”" : "Book updated")
        dismiss()
    }

    private func delete() {
        guard let b = book else { return }
        if let onDelete {
            onDelete()
        } else {
            dismiss()
            let doomed = b
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                ctx.delete(doomed)
                toaster.show("Book removed")
            }
        }
    }
}

struct HitRow: View {
    let hit: BookHit
    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let url = URL(string: hit.thumb), !hit.thumb.isEmpty {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { Color.card }
                    }
                } else {
                    Color.card
                }
            }
            .frame(width: 40, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text([hit.author.isEmpty ? nil : hit.author,
                      hit.year.map { "\($0)" },
                      hit.pages.map { "\($0) pages" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}
