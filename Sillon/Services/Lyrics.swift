import Foundation

/// One line of lyrics. `time` is nil for lyrics that are not synced.
struct LyricLine: Identifiable, Hashable, Sendable {
    let id: Int
    let time: TimeInterval?
    let text: String
}

struct Lyrics: Hashable, Sendable {
    let lines: [LyricLine]
    var synced: Bool { lines.contains { $0.time != nil } }

    /// Index of the line being sung at `t`, or nil before the first line.
    func index(at t: TimeInterval) -> Int? {
        guard synced else { return nil }
        var found: Int?
        for (i, l) in lines.enumerated() {
            guard let lt = l.time else { continue }
            if lt <= t + 0.15 { found = i } else { break }
        }
        return found
    }

    /// Parses LRC ("[mm:ss.xx] text", several stamps per line allowed) or plain text.
    static func parse(_ raw: String) -> Lyrics? {
        var timed: [(TimeInterval, String)] = []
        var plain: [String] = []
        let stamp = /\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]/
        for rawLine in raw.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let matches = line.matches(of: stamp)
            if matches.isEmpty {
                // Skip LRC tags such as [ar:...] [ti:...] [length:...].
                if line.range(of: #"^\[[a-zA-Z]+:.*\]$"#, options: .regularExpression) == nil { plain.append(line) }
                continue
            }
            let text = line.replacing(stamp, with: "").trimmingCharacters(in: .whitespaces)
            for m in matches {
                let min = Double(m.output.1) ?? 0
                let sec = Double(m.output.2.replacingOccurrences(of: ":", with: ".")) ?? 0
                timed.append((min * 60 + sec, text))
            }
        }
        if !timed.isEmpty {
            let lines = timed.sorted { $0.0 < $1.0 }.enumerated().map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
            return Lyrics(lines: lines)
        }
        let text = plain.drop { $0.isEmpty }.reversed().drop { $0.isEmpty }.reversed()
        guard !text.isEmpty else { return nil }
        return Lyrics(lines: text.enumerated().map { LyricLine(id: $0.offset, time: nil, text: $0.element) })
    }
}

/// Finds lyrics for a song: a .lrc (or .txt) file next to the mp3 first, then LRCLIB
/// (lrclib.net, free and open). Online results — and misses — are cached on the phone.
actor LyricsStore {
    static let shared = LyricsStore()

    private var memory: [String: Lyrics?] = [:]
    private let cache: URL = {
        let u = LibraryPaths.support.appendingPathComponent("Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static let missMarker = "#SILLON-NO-LYRICS"

    func lyrics(for t: Track) async -> Lyrics? {
        if let hit = memory[t.id] { return hit }
        let found = await load(t)
        memory[t.id] = found
        return found
    }

    private func load(_ t: Track) async -> Lyrics? {
        let base = t.url.deletingPathExtension()
        for ext in ["lrc", "txt"] {
            if let s = try? String(contentsOf: base.appendingPathExtension(ext), encoding: .utf8), let l = Lyrics.parse(s) { return l }
        }
        let cached = cache.appendingPathComponent(cacheName(t))
        if let s = try? String(contentsOf: cached, encoding: .utf8) {
            return s == Self.missMarker ? nil : Lyrics.parse(s)
        }
        guard let fetched = await fetch(t) else { return nil }   // network error: try again next time
        try? (fetched.isEmpty ? Self.missMarker : fetched).write(to: cached, atomically: true, encoding: .utf8)
        return fetched.isEmpty ? nil : Lyrics.parse(fetched)
    }

    private func cacheName(_ t: Track) -> String {
        String(t.id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" }) + ".lrc"
    }

    /// Returns the lyrics text, "" when LRCLIB has none, nil on network failure.
    private func fetch(_ t: Track) async -> String? {
        let artist = t.artist.components(separatedBy: ", ").first ?? t.artist
        var exact = URLComponents(string: "https://lrclib.net/api/get")!
        exact.queryItems = [.init(name: "artist_name", value: artist), .init(name: "track_name", value: t.title),
                            .init(name: "album_name", value: t.album), .init(name: "duration", value: String(Int(t.duration.rounded())))]
        switch await request(exact.url!) {
        case .failure: return nil
        case .success(let data?):
            if let r = try? JSONDecoder().decode(Entry.self, from: data), let s = r.best { return s }
        case .success(nil): break
        }
        // No exact match (album or duration differ): search and keep the closest duration.
        var search = URLComponents(string: "https://lrclib.net/api/search")!
        search.queryItems = [.init(name: "artist_name", value: artist), .init(name: "track_name", value: t.title)]
        guard case .success(let data) = await request(search.url!) else { return nil }
        let results = (data.flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? [])
            .filter { $0.best != nil && abs(($0.duration ?? t.duration) - t.duration) < 8 }
            .sorted { ($0.syncedLyrics != nil ? 0 : 1, abs(($0.duration ?? 0) - t.duration)) < ($1.syncedLyrics != nil ? 0 : 1, abs(($1.duration ?? 0) - t.duration)) }
        return results.first?.best ?? ""
    }

    private struct Entry: Decodable {
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
        var best: String? {
            if instrumental == true { return nil }
            return [syncedLyrics, plainLyrics].compactMap { $0 }.first { !$0.isEmpty }
        }
    }

    private enum Failure: Error { case network }

    /// .success(nil) for 404, .failure when offline or the server fails.
    private func request(_ url: URL) async -> Result<Data?, Failure> {
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.setValue("Sillon/1.0 (local music player)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: r), let http = resp as? HTTPURLResponse else { return .failure(.network) }
        switch http.statusCode {
        case 200: return .success(data)
        case 404: return .success(nil)
        default: return .failure(.network)
        }
    }
}
