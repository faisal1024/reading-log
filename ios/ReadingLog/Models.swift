import Foundation
import SwiftData

enum Shelf: String, CaseIterable, Identifiable, Codable {
    case reading, want, done
    var id: String { rawValue }
    var label: String {
        switch self {
        case .reading: return "Reading now"
        case .want: return "Want to read"
        case .done: return "Finished"
        }
    }
}

@Model
final class Book {
    var uid: UUID = UUID()
    var title: String = ""
    var author: String = ""
    /// 0 means the page count is unknown.
    var totalPages: Int = 0
    var currentPage: Int = 0
    var shelfRaw: String = Shelf.reading.rawValue
    var colorHex: String = "#1e4d3b"
    var coverURL: String = ""
    var year: Int = 0
    var genres: [String] = []
    var summary: String = ""
    var added: Date = Date()
    var started: Date?
    var finished: Date?
    var lastActivity: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \ReadingSession.book)
    var sessions: [ReadingSession]? = []

    init(title: String, author: String = "", totalPages: Int = 0, colorHex: String) {
        self.title = title
        self.author = author
        self.totalPages = totalPages
        self.colorHex = colorHex
    }

    var shelf: Shelf {
        get { Shelf(rawValue: shelfRaw) ?? .reading }
        set { shelfRaw = newValue.rawValue }
    }

    var progress: Double {
        totalPages > 0 ? min(1, Double(currentPage) / Double(totalPages)) : 0
    }

    var percent: Int { Int((progress * 100).rounded()) }

    var totalMinutes: Int { (sessions ?? []).reduce(0) { $0 + $1.minutes } }
}

@Model
final class ReadingSession {
    var uid: UUID = UUID()
    /// Start of the day the reading happened.
    var day: Date = Date()
    var minutes: Int = 0
    var pages: Int = 0
    var startPage: Int?
    var endPage: Int?
    var created: Date = Date()
    var book: Book?

    init(day: Date, minutes: Int, pages: Int) {
        self.day = day
        self.minutes = minutes
        self.pages = pages
    }
}
