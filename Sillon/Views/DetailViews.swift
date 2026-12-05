import SwiftUI

/// Shared scaffold: colour-washed header + rows, nav bar title fading in on scroll.
private struct CollectionPage<Header: View, Rows: View>: View {
    let title: String
    @ViewBuilder var header: Header
    @ViewBuilder var rows: Rows
    @State private var scrolled = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                LazyVStack(alignment: .leading, spacing: 4) { rows }
                    .padding(.leading, 16)
                    .padding(.trailing, 6)
                    .padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 300 } action: { _, v in
            withAnimation(.easeOut(duration: 0.2)) { scrolled = v }
        }
        .background(Theme.background)
        .navigationTitle(scrolled ? title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(scrolled ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(Theme.elevated, for: .navigationBar)
    }
}

struct AlbumView: View {
    let album: Album
    var body: some View {
        CollectionPage(title: album.name) {
            CollectionHeader(colorKey: album.artworkKey, title: album.name, subtitle: album.artist,
                             meta: ["Album", album.year, titresCount(album.tracks.count), album.tracks.totalDurationText].compactMap { $0 }.joined(separator: " • "),
                             tracks: album.tracks, contextName: album.name) {
                Artwork(key: album.artworkKey, seed: album.name, cornerRadius: 4)
            }
        } rows: {
            ForEach(Array(album.tracks.enumerated()), id: \.element.id) { i, t in
                TrackRow(track: t, context: album.tracks, contextName: album.name, showArt: false, number: t.trackNumber ?? i + 1)
            }
        }
    }
}

struct ArtistView: View {
    let artist: Artist
    @Environment(Library.self) private var library
    var body: some View {
        let top = artist.tracks.sorted { $0.title < $1.title }
        CollectionPage(title: artist.name) {
            CollectionHeader(colorKey: artist.artworkKey, title: artist.name, subtitle: "",
                             meta: "\(titresCount(artist.tracks.count)) • \(artist.albums.count) album\(artist.albums.count > 1 ? "s" : "")",
                             tracks: top, contextName: artist.name) {
                Artwork(key: artist.artworkKey, seed: artist.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())
            }
        } rows: {
            Text("Titres").font(.system(size: 20, weight: .bold)).foregroundStyle(.white).padding(.top, 6)
            ForEach(top) { t in TrackRow(track: t, context: top, contextName: artist.name) }
            if !artist.albums.isEmpty {
                Text("Albums").font(.system(size: 20, weight: .bold)).foregroundStyle(.white).padding(.top, 14)
                ForEach(artist.albums) { a in
                    NavigationLink(value: Route.album(a.id)) {
                        LibraryRow(art: AnyView(Artwork(key: a.artworkKey, seed: a.name)), title: a.name,
                                   subtitle: ["Album", a.year].compactMap { $0 }.joined(separator: " • "))
                    }
                }
            }
        }
    }
}

struct LikedView: View {
    @Environment(Library.self) private var library
    var body: some View {
        let tracks = library.favoriteTracks
        CollectionPage(title: "Titres likés") {
            CollectionHeader(colorKey: nil, title: "Titres likés", subtitle: "", meta: titresCount(tracks.count),
                             tracks: tracks, contextName: "Titres likés") { LikedArtwork() }
        } rows: {
            if tracks.isEmpty {
                Text("Touche ⊕ sur un titre pour le retrouver ici.").font(.system(size: 14)).foregroundStyle(Theme.secondary).padding(.top, 20)
            }
            ForEach(tracks) { t in TrackRow(track: t, context: tracks, contextName: "Titres likés") }
        }
    }
}

struct AllSongsView: View {
    @Environment(Library.self) private var library
    var body: some View {
        let tracks = library.tracks
        CollectionPage(title: "Tous les titres") {
            CollectionHeader(colorKey: tracks.first?.artworkKey, title: "Tous les titres", subtitle: "",
                             meta: "\(titresCount(tracks.count)) • \(tracks.totalDurationText)", tracks: tracks, contextName: "Tous les titres") {
                PlaylistArtwork(keys: tracks.map(\.artworkKey), seed: "Tous")
            }
        } rows: {
            ForEach(tracks) { t in TrackRow(track: t, context: tracks, contextName: "Tous les titres") }
        }
    }
}

struct PlaylistView: View {
    let playlistID: UUID
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var name = ""
    @State private var adding = false

    var body: some View {
        if let p = library.playlists.first(where: { $0.id == playlistID }) {
            let tracks = library.tracks(p.trackIDs)
            CollectionPage(title: p.name) {
                CollectionHeader(colorKey: tracks.first?.artworkKey, title: p.name, subtitle: "",
                                 meta: "Playlist • \(titresCount(tracks.count))\(tracks.isEmpty ? "" : " • " + tracks.totalDurationText)",
                                 tracks: tracks, contextName: p.name, extraButtons:
                    AnyView(HStack(spacing: 20) {
                        Button { adding = true } label: { Image(systemName: "plus.circle").font(.system(size: 24)) }
                            .accessibilityIdentifier("playlist-add-songs")
                        Menu {
                            Button { name = p.name; renaming = true } label: { Label("Renommer", systemImage: "pencil") }
                            Button(role: .destructive) { dismiss(); library.delete(p) } label: { Label("Supprimer la playlist", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(height: 30) }
                    }.foregroundStyle(Theme.secondary))) {
                    PlaylistArtwork(keys: tracks.map(\.artworkKey), seed: p.name)
                }
            } rows: {
                if tracks.isEmpty {
                    Button { adding = true } label: {
                        Text("Ajouter des titres").font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                            .padding(.horizontal, 20).padding(.vertical, 10).background(.white, in: Capsule())
                    }
                    .buttonStyle(PressScale()).frame(maxWidth: .infinity).padding(.top, 20)
                }
                ForEach(tracks) { t in
                    TrackRow(track: t, context: tracks, contextName: p.name, onRemove: {
                        if let i = p.trackIDs.firstIndex(of: t.id) { library.remove(at: [i], from: p) }
                    })
                }
            }
            .alert("Renommer", isPresented: $renaming) {
                TextField("Nom", text: $name)
                Button("Annuler", role: .cancel) {}
                Button("OK") { library.rename(p, to: name) }
            }
            .sheet(isPresented: $adding) { AddSongsSheet(playlist: p) }
        } else {
            MissingView()
        }
    }
}

struct AddSongsSheet: View {
    let playlist: Playlist
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            let current = library.playlists.first { $0.id == playlist.id } ?? playlist
            let list = library.tracks.filter { query.isEmpty || "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(query) }
            List(list) { t in
                HStack {
                    TrackRowContent(track: t)
                    Button {
                        if let i = current.trackIDs.firstIndex(of: t.id) { library.remove(at: [i], from: current) } else { library.add(t, to: current) }
                    } label: {
                        Image(systemName: current.trackIDs.contains(t.id) ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 24)).foregroundStyle(current.trackIDs.contains(t.id) ? Theme.accent : .white)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("add-\(t.title)")
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher")
            .navigationTitle("Ajouter à \(current.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() }.bold().accessibilityIdentifier("add-done") } }
        }
        .presentationBackground(Theme.background)
    }
}
