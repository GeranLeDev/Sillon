import AVFoundation
import CryptoKit
import Foundation
import Observation
import UIKit

/// Scans the Documents folder (filled from the Mac via Finder) and keeps
/// favourites, playlists and listening history.
@MainActor
@Observable
final class Library {
    nonisolated static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf", "alac"]
    nonisolated static let imageExtensions = ["jpg", "jpeg", "png", "heic", "webp"]

    private(set) var tracks: [Track] = []
    private(set) var albums: [Album] = []
    private(set) var artists: [Artist] = []
    private(set) var isScanning = false

    var favorites: [String] = [] { didSet { saveUser() } }        // newest first
    var playlists: [Playlist] = [] { didSet { saveUser() } }
    private(set) var recent: [String] = [] { didSet { saveUser() } } // track ids, newest first
    private var imports: [String: String] = [:] { didSet { saveUser() } }

    private var byID: [String: Track] = [:]
    private var cache: [String: CacheEntry] = [:]

    private struct CacheEntry: Codable { var track: Track; var signature: String }
    private struct UserData: Codable {
        var favorites: [String]; var playlists: [Playlist]; var recent: [String]
        /// Playlist file path → signature of its last import, so unchanged files keep the user's edits.
        var imports: [String: String]?
    }

    private let cacheURL = LibraryPaths.support.appendingPathComponent("library.json")
    private let userURL = LibraryPaths.support.appendingPathComponent("user.json")
    private var loadingUser = false

    init() {
        loadingUser = true
        if let d = try? Data(contentsOf: userURL), let u = try? JSONDecoder().decode(UserData.self, from: d) {
            favorites = u.favorites; playlists = u.playlists; recent = u.recent; imports = u.imports ?? [:]
        }
        loadingUser = false
        if let d = try? Data(contentsOf: cacheURL), let c = try? JSONDecoder().decode([String: CacheEntry].self, from: d) {
            cache = c
            apply(c.values.map(\.track))
        }
        writeReadme()
    }

    // MARK: Lookup

    func track(_ id: String) -> Track? { byID[id] }
    func tracks(_ ids: [String]) -> [Track] { ids.compactMap { byID[$0] } }
    func isFavorite(_ t: Track) -> Bool { favorites.contains(t.id) }
    var favoriteTracks: [Track] { tracks(favorites) }

    /// A radio built from one song: the song first, then a mix of the same artist and of
    /// songs that share a playlist with it (then the liked songs), topped up with the rest.
    func radio(for seed: Track, limit: Int = 50) -> [Track] {
        func primary(_ t: Track) -> String { t.artist.components(separatedBy: ", ").first ?? t.artist }
        let artist = primary(seed)
        var used: Set<String> = [seed.id]
        let sameArtist = tracks.filter { primary($0) == artist && used.insert($0.id).inserted }.shuffled()
        let around = Set([seed.id] + sameArtist.map(\.id))
        // Playlists keep a mood; the liked songs mix every style, so they only top up.
        let lists = playlists.map(\.trackIDs).filter { !around.isDisjoint(with: $0) }
        let fromLists = tracks(lists.flatMap { $0 }).filter { used.insert($0.id).inserted }.shuffled()
        let fromLiked = around.isDisjoint(with: favorites) ? []
            : tracks(favorites).filter { used.insert($0.id).inserted }.shuffled()
        let related = fromLists + fromLiked
        // One song of the artist for every two related songs, like a radio that keeps the mood.
        var mix: [Track] = [seed]
        var a = sameArtist.makeIterator(), r = related.makeIterator()
        while mix.count < limit {
            var added = false
            if let x = r.next() { mix.append(x); added = true }
            if mix.count < limit, let x = r.next() { mix.append(x); added = true }
            if mix.count < limit, let x = a.next() { mix.append(x); added = true }
            if !added { break }
        }
        if mix.count < min(limit, 20) {
            mix += tracks.filter { used.insert($0.id).inserted }.shuffled().prefix(min(limit, 20) - mix.count)
        }
        return mix
    }
    var recentTracks: [Track] { tracks(recent) }
    var recentlyAdded: [Track] { tracks.sorted { $0.dateAdded > $1.dateAdded } }

    func album(for t: Track) -> Album? { albums.first { $0.name == t.album && $0.artist == t.albumArtist } }
    func artist(named n: String) -> Artist? { artists.first { $0.name == n } }

    // MARK: User actions

    func toggleFavorite(_ t: Track) {
        if let i = favorites.firstIndex(of: t.id) { favorites.remove(at: i) } else { favorites.insert(t.id, at: 0) }
    }

    func markPlayed(_ t: Track) {
        var r = recent.filter { $0 != t.id }
        r.insert(t.id, at: 0)
        recent = Array(r.prefix(50))
    }

    @discardableResult
    func createPlaylist(_ name: String, with ids: [String] = []) -> Playlist {
        let p = Playlist(name: name.isEmpty ? "Ma playlist n° \(playlists.count + 1)" : name, trackIDs: ids)
        playlists.insert(p, at: 0)
        return p
    }

    func add(_ t: Track, to p: Playlist) {
        guard let i = playlists.firstIndex(where: { $0.id == p.id }), !playlists[i].trackIDs.contains(t.id) else { return }
        playlists[i].trackIDs.append(t.id)
    }

    func remove(at offsets: IndexSet, from p: Playlist) {
        guard let i = playlists.firstIndex(where: { $0.id == p.id }) else { return }
        playlists[i].trackIDs.remove(atOffsets: offsets)
    }

    func move(from s: IndexSet, to d: Int, in p: Playlist) {
        guard let i = playlists.firstIndex(where: { $0.id == p.id }) else { return }
        playlists[i].trackIDs.move(fromOffsets: s, toOffset: d)
    }

    func rename(_ p: Playlist, to name: String) {
        guard let i = playlists.firstIndex(where: { $0.id == p.id }), !name.isEmpty else { return }
        playlists[i].name = name
    }

    func delete(_ p: Playlist) { playlists.removeAll { $0.id == p.id } }

    /// Deletes the song file (and its sidecar image) from the phone.
    func deleteFile(_ t: Track) {
        let fm = FileManager.default
        try? fm.removeItem(at: t.url)
        if let img = Self.sidecarImage(for: t.url) { try? fm.removeItem(at: img) }
        favorites.removeAll { $0 == t.id }
        recent.removeAll { $0 == t.id }
        for i in playlists.indices { playlists[i].trackIDs.removeAll { $0 == t.id } }
        cache[t.id] = nil
        apply(cache.values.map(\.track))
        saveCache()
    }

    /// Copies files picked from the Files app into Documents.
    func importFiles(_ urls: [URL]) async {
        let fm = FileManager.default
        for u in urls {
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            let dest = LibraryPaths.documents.appendingPathComponent(u.lastPathComponent)
            try? fm.removeItem(at: dest)
            try? fm.copyItem(at: u, to: dest)
        }
        await scan()
    }

    // MARK: Scanning

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        let old = cache
        let fresh = await Task.detached(priority: .userInitiated) { () -> [String: CacheEntry] in
            await Self.scanDocuments(previous: old)
        }.value
        cache = fresh
        apply(fresh.values.map(\.track))
        saveCache()
        cleanArtwork()
        let files = await Task.detached(priority: .userInitiated) { Self.playlistFiles() }.value
        importPlaylists(files)
    }

    // MARK: Playlist files (.m3u / .m3u8)

    struct PlaylistFile: Sendable {
        var path: String        // relative to Documents
        var name: String
        var liked: Bool         // "#SILLON-LIKED": merge into liked songs instead of a playlist
        var entries: [String]   // track ids, in order
        var modified: Double
    }

    /// Reads every .m3u/.m3u8 file in Documents. Entries are paths relative to the file.
    nonisolated static func playlistFiles() -> [PlaylistFile] {
        let root = LibraryPaths.documents.standardizedFileURL
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey],
                                                      options: [.skipsHiddenFiles]) else { return [] }
        var out: [PlaylistFile] = []
        for case let u as URL in en where ["m3u", "m3u8"].contains(u.pathExtension.lowercased()) {
            guard let text = try? String(contentsOf: u, encoding: .utf8) else { continue }
            var name = u.deletingPathExtension().lastPathComponent
            var liked = false
            var entries: [String] = []
            let dir = u.deletingLastPathComponent()
            for raw in text.components(separatedBy: .newlines) {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.isEmpty { continue }
                if line.hasPrefix("#PLAYLIST:") { name = String(line.dropFirst(10)).trimmingCharacters(in: .whitespaces); continue }
                if line == "#SILLON-LIKED" { liked = true; continue }
                if line.hasPrefix("#") { continue }
                let target = line.hasPrefix("/") ? URL(fileURLWithPath: line) : dir.appendingPathComponent(line)
                entries.append(relativePath(target, root: root))
            }
            let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
            out.append(PlaylistFile(path: relativePath(u, root: root), name: name, liked: liked, entries: entries, modified: mod))
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Creates or refreshes playlists from playlist files. A file is re-applied only when it
    /// or the set of songs it can resolve changed, so edits made in the app are kept otherwise.
    func importPlaylists(_ files: [PlaylistFile]) {
        for f in files {
            let ids = f.entries.filter { byID[$0] != nil }
            let signature = "\(f.modified)|\(ids.count)"
            guard imports[f.path] != signature else { continue }
            if f.liked {
                favorites += ids.filter { !favorites.contains($0) }
            } else if let i = playlists.firstIndex(where: { $0.source == f.path }) {
                playlists[i].name = f.name
                playlists[i].trackIDs = ids
            } else {
                var p = Playlist(name: f.name, trackIDs: ids)
                p.source = f.path
                playlists.insert(p, at: 0)
            }
            imports[f.path] = signature
        }
    }

    nonisolated private static func scanDocuments(previous: [String: CacheEntry]) async -> [String: CacheEntry] {
        let root = LibraryPaths.documents.standardizedFileURL
        let files = audioFiles(in: root)

        var out: [String: CacheEntry] = [:]
        for u in files {
            let id = relativePath(u, root: root)
            let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let side = sidecarImage(for: u)
            let sideMod = side.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
            let sig = "\(mod.timeIntervalSince1970)|\(side?.lastPathComponent ?? "-")|\(sideMod?.timeIntervalSince1970 ?? 0)"
            if let prev = previous[id], prev.signature == sig { out[id] = prev; continue }
            let added = previous[id]?.track.dateAdded ?? Date()
            if let t = await readTrack(url: u, id: id, modified: mod, sidecar: side, added: added) {
                out[id] = CacheEntry(track: t, signature: sig)
            }
        }
        return out
    }

    /// Synchronous so the directory enumerator is not iterated from an async context.
    nonisolated private static func audioFiles(in root: URL) -> [URL] {
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                                                      options: [.skipsHiddenFiles]) else { return [] }
        var files: [URL] = []
        for case let u as URL in en where audioExtensions.contains(u.pathExtension.lowercased()) { files.append(u) }
        return files
    }

    nonisolated private static func relativePath(_ u: URL, root: URL) -> String {
        let p = u.standardizedFileURL.resolvingSymlinksInPath().path
        let r = root.resolvingSymlinksInPath().path
        return p.hasPrefix(r + "/") ? String(p.dropFirst(r.count + 1)) : u.lastPathComponent
    }

    /// `song.mp3` → `song.jpg` (or png…) in the same folder, else `cover.jpg` / `folder.jpg`.
    nonisolated static func sidecarImage(for audio: URL) -> URL? {
        let fm = FileManager.default
        let dir = audio.deletingLastPathComponent()
        let base = audio.deletingPathExtension().lastPathComponent
        let names = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        let lower = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for ext in imageExtensions {
            if let n = lower["\(base.lowercased()).\(ext)"] { return dir.appendingPathComponent(n) }
        }
        return nil
    }

    nonisolated private static func folderImage(for audio: URL) -> URL? {
        let fm = FileManager.default
        let dir = audio.deletingLastPathComponent()
        guard dir.standardizedFileURL != LibraryPaths.documents.standardizedFileURL else { return nil }
        let names = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        let lower = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for b in ["cover", "folder", "front", "album"] {
            for ext in imageExtensions { if let n = lower["\(b).\(ext)"] { return dir.appendingPathComponent(n) } }
        }
        return nil
    }

    nonisolated private static func readTrack(url: URL, id: String, modified: Date, sidecar: URL?, added: Date) async -> Track? {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
        var items: [AVMetadataItem] = (try? await asset.load(.commonMetadata)) ?? []
        items += (try? await asset.load(.metadata)) ?? []

        func string(_ ids: [AVMetadataIdentifier]) async -> String? {
            for i in ids {
                for it in AVMetadataItem.metadataItems(from: items, filteredByIdentifier: i) {
                    if let s = try? await it.load(.stringValue), !s.trimmingCharacters(in: .whitespaces).isEmpty {
                        return s.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            }
            return nil
        }
        func data(_ ids: [AVMetadataIdentifier]) async -> Data? {
            for i in ids {
                for it in AVMetadataItem.metadataItems(from: items, filteredByIdentifier: i) {
                    if let d = try? await it.load(.dataValue), !d.isEmpty { return d }
                }
            }
            return nil
        }

        let fileTitle = url.deletingPathExtension().lastPathComponent
        let title = await string([.commonIdentifierTitle, .id3MetadataTitleDescription, .iTunesMetadataSongName]) ?? fileTitle
        let artist = await string([.commonIdentifierArtist, .id3MetadataLeadPerformer, .iTunesMetadataArtist]) ?? "Artiste inconnu"
        let album = await string([.commonIdentifierAlbumName, .id3MetadataAlbumTitle, .iTunesMetadataAlbum]) ?? "Single"
        let albumArtist = await string([.id3MetadataBand, .iTunesMetadataAlbumArtist]) ?? artist
        let trackStr = await string([.id3MetadataTrackNumber])
        let trackNumber = trackStr.flatMap { Int($0.split(separator: "/").first ?? "") }
        let year = await string([.id3MetadataYear, .id3MetadataRecordingTime, .commonIdentifierCreationDate, .iTunesMetadataReleaseDate])
            .map { String($0.prefix(4)) }

        var imgData: Data?
        if let s = sidecar { imgData = try? Data(contentsOf: s) }
        if imgData == nil { imgData = await data([.commonIdentifierArtwork, .id3MetadataAttachedPicture, .iTunesMetadataCoverArt]) }
        if imgData == nil, let f = folderImage(for: url) { imgData = try? Data(contentsOf: f) }

        var key: String?
        if let d = imgData, let img = UIImage(data: d) {
            let k = SHA256.hash(data: d).prefix(12).map { String(format: "%02x", $0) }.joined() + ".jpg"
            let dest = LibraryPaths.artwork.appendingPathComponent(k)
            if !FileManager.default.fileExists(atPath: dest.path) {
                try? img.downscaled(maxSide: 900).jpegData(compressionQuality: 0.88)?.write(to: dest)
            }
            key = k
        }

        return Track(id: id, title: title, artist: artist, album: album, albumArtist: albumArtist,
                     trackNumber: trackNumber, year: year, duration: duration.isFinite ? duration : 0,
                     artworkKey: key, fileModified: modified, dateAdded: added)
    }

    private func apply(_ list: [Track]) {
        tracks = list.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        byID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })

        let groupedAlbums = Dictionary(grouping: tracks) { "\($0.albumArtist)\u{1F}\($0.album)" }
        albums = groupedAlbums.values.map { ts in
            let sorted = ts.sorted { ($0.trackNumber ?? 999, $0.title) < ($1.trackNumber ?? 999, $1.title) }
            return Album(name: ts[0].album, artist: ts[0].albumArtist, tracks: sorted)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let groupedArtists = Dictionary(grouping: tracks) { $0.artist }
        artists = groupedArtists.map { name, ts in
            Artist(name: name, tracks: ts, albums: albums.filter { a in a.tracks.contains { $0.artist == name } })
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Persistence

    private func saveCache() {
        if let d = try? JSONEncoder().encode(cache) { try? d.write(to: cacheURL, options: .atomic) }
    }

    private func saveUser() {
        guard !loadingUser else { return }
        let u = UserData(favorites: favorites, playlists: playlists, recent: recent, imports: imports)
        if let d = try? JSONEncoder().encode(u) { try? d.write(to: userURL, options: .atomic) }
    }

    private func cleanArtwork() {
        let used = Set(cache.values.compactMap(\.track.artworkKey))
        let fm = FileManager.default
        for n in (try? fm.contentsOfDirectory(atPath: LibraryPaths.artwork.path)) ?? [] where !used.contains(n) {
            try? fm.removeItem(at: LibraryPaths.artwork.appendingPathComponent(n))
        }
    }

    private func writeReadme() {
        let u = LibraryPaths.documents.appendingPathComponent("LISEZ-MOI.txt")
        guard !FileManager.default.fileExists(atPath: u.path) else { return }
        let text = """
        Glissez ici vos fichiers .mp3 (ou .m4a, .wav, .flac…) depuis le Finder de votre Mac.

        Pochette : mettez une image du même nom à côté du son
          ma-chanson.mp3  +  ma-chanson.jpg
        Sinon, la pochette intégrée au fichier est utilisée, ou cover.jpg dans un dossier d'album.

        Les sous-dossiers sont acceptés. Rouvrez Sillon pour voir les nouveaux titres.
        """
        try? text.write(to: u, atomically: true, encoding: .utf8)
    }
}

extension UIImage {
    func downscaled(maxSide: CGFloat) -> UIImage {
        let m = max(size.width, size.height)
        guard m > maxSide else { return self }
        let s = maxSide / m
        let newSize = CGSize(width: (size.width * s).rounded(), height: (size.height * s).rounded())
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: f).image { _ in draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
