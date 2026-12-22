import Foundation

struct BookHit: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var author: String
    var pages: Int?
    var year: Int?
    var cover: String
    var thumb: String
    var genres: [String]
    var workKey: String
}

/// Book search and covers from Open Library (free, no key needed).
enum OpenLibrary {
    private struct Response: Decodable { let docs: [Doc] }
    private struct Doc: Decodable {
        let key: String?
        let title: String?
        let author_name: [String]?
        let first_publish_year: Int?
        let number_of_pages_median: Int?
        let cover_i: Int?
        let subject: [String]?
    }

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 15)
        r.setValue("ReadingLogApp/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        return r
    }

    static func search(_ query: String) async throws -> [BookHit] {
        var c = URLComponents(string: "https://openlibrary.org/search.json")!
        c.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,number_of_pages_median,cover_i,subject"),
        ]
        let (data, response) = try await URLSession.shared.data(for: request(c.url!))
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw URLError(.badServerResponse) }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return decoded.docs.compactMap { d in
            guard let title = d.title, !title.isEmpty else { return nil }
            let cover = d.cover_i.map { "https://covers.openlibrary.org/b/id/\($0)-L.jpg?default=false" } ?? ""
            let thumb = d.cover_i.map { "https://covers.openlibrary.org/b/id/\($0)-S.jpg?default=false" } ?? ""
            return BookHit(title: title,
                           author: (d.author_name ?? []).prefix(2).joined(separator: ", "),
                           pages: d.number_of_pages_median.flatMap { $0 > 0 && $0 < 10000 ? $0 : nil },
                           year: d.first_publish_year,
                           cover: cover, thumb: thumb,
                           genres: Array((d.subject ?? []).prefix(3)),
                           workKey: d.key ?? "")
        }
    }

    /// A short description of the work, if Open Library has one.
    static func summary(workKey: String) async -> String? {
        guard workKey.hasPrefix("/works/"), let url = URL(string: "https://openlibrary.org\(workKey).json") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(for: request(url)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var text: String?
        if let s = json["description"] as? String { text = s }
        if let d = json["description"] as? [String: Any], let s = d["value"] as? String { text = s }
        guard var t = text else { return nil }
        // Drop source links and trailing notes Open Library often appends.
        for marker in ["([source]", "----------", "\r\n\r\n("] {
            if let r = t.range(of: marker) { t = String(t[..<r.lowerBound]) }
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : String(t.prefix(700))
    }
}
