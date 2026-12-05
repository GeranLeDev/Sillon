import Foundation

/// A song found in the app's Documents folder.
struct Track: Identifiable, Hashable, Codable {
    /// Path relative to Documents — stable across launches.
    let id: String
    var title: String
    var artist: String
    var album: String
    var albumArtist: String
    var trackNumber: Int?
    var year: String?
    var duration: TimeInterval
    /// Cached artwork file name (inside Caches/Artwork), if any.
    var artworkKey: String?
    var fileModified: Date
    var dateAdded: Date

    var url: URL { LibraryPaths.documents.appendingPathComponent(id) }
}

struct Album: Identifiable, Hashable {
    var id: String { "\(artist)\u{1F}\(name)" }
    let name: String
    let artist: String
    let tracks: [Track]
    var artworkKey: String? { tracks.first(where: { $0.artworkKey != nil })?.artworkKey }
    var year: String? { tracks.compactMap(\.year).first }
}

struct Artist: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let tracks: [Track]
    let albums: [Album]
    var artworkKey: String? { albums.first(where: { $0.artworkKey != nil })?.artworkKey ?? tracks.first?.artworkKey }
}

struct Playlist: Identifiable, Hashable, Codable {
    var id = UUID()
    var name: String
    var trackIDs: [String]
    var created = Date()
    /// Path (relative to Documents) of the .m3u8 file this playlist was imported from, if any.
    var source: String? = nil
}

enum RepeatMode: Int, Codable { case off, all, one }

enum LibraryPaths {
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let support: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sillon", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static let artwork: URL = {
        let u = support.appendingPathComponent("Artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
}

extension TimeInterval {
    var clock: String {
        guard isFinite, self >= 0 else { return "0:00" }
        let s = Int(self.rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}
