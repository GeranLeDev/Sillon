import SwiftUI

/// Shared scaffold: colour-washed header + rows. When the header scrolls away, the bar takes
/// the cover colour and shows the title and a small play button, like Spotify.
private struct CollectionPage<Header: View, Rows: View>: View {
    let title: String
    var tracks: [Track] = []
    var contextName: String = ""
    var colorKey: String? = nil
    var fixedTint: Color? = nil
    @ViewBuilder var header: Header
    @ViewBuilder var rows: Rows
    @State private var scrolled = false
    @State private var tint: Color = Theme.elevated2
    @Environment(Player.self) private var player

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
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 330 } action: { _, v in
            withAnimation(.easeOut(duration: 0.2)) { scrolled = v }
        }
        .task(id: colorKey) {
            if let fixedTint { tint = fixedTint; return }
            tint = await ArtworkStore.shared.color(for: colorKey) ?? Theme.elevated2
        }
        // The system bar ignores custom colours on iOS 26+, so paint the band under it ourselves.
        .overlay(alignment: .top) {
            Color.clear.frame(height: 0)
                .background(alignment: .bottom) {
                    tint.mix(with: .black, by: 0.4).ignoresSafeArea(edges: .top)
                }
                .opacity(scrolled ? 1 : 0)
                .allowsHitTesting(false)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title).font(.app(size: 16, weight: .bold)).lineLimit(1).opacity(scrolled ? 1 : 0)
            }
            if scrolled && !tracks.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    let here = player.contextName == contextName && player.isPlaying
                    PlayCircleButton(size: 34, isPlaying: here) {
                        if player.contextName == contextName, player.current != nil { player.togglePlay() }
                        else { player.play(tracks, context: contextName, shuffled: player.shuffle) }
                    }
                    .accessibilityIdentifier("bar-play")
                }
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct AlbumView: View {
    let album: Album
    var body: some View {
        CollectionPage(title: album.name, tracks: album.tracks, contextName: album.name, colorKey: album.artworkKey) {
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
        CollectionPage(title: artist.name, tracks: top, contextName: artist.name, colorKey: artist.artworkKey) {
            CollectionHeader(colorKey: artist.artworkKey, title: artist.name, subtitle: "",
                             meta: "\(titresCount(artist.tracks.count)) • \(artist.albums.count) album\(artist.albums.count > 1 ? "s" : "")",
                             tracks: top, contextName: artist.name) {
                Artwork(key: artist.artworkKey, seed: artist.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())
            }
        } rows: {
            Text("Titres").font(.app(size: 20, weight: .bold)).foregroundStyle(.white).padding(.top, 6)
            ForEach(top) { t in TrackRow(track: t, context: top, contextName: artist.name) }
            if !artist.albums.isEmpty {
                Text("Albums").font(.app(size: 20, weight: .bold)).foregroundStyle(.white).padding(.top, 14)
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
    @State private var sort = TrackSort.stored(for: "liked")
    var body: some View {
        let tracks = sort.apply(library.favoriteTracks)
        CollectionPage(title: "Titres likés", tracks: tracks, contextName: "Titres likés", fixedTint: Theme.likedTint) {
            CollectionHeader(colorKey: nil, fixedTint: Theme.likedTint, title: "Titres likés", subtitle: "", meta: titresCount(tracks.count),
                             tracks: tracks, contextName: "Titres likés") { LikedArtwork() }
        } rows: {
            if !tracks.isEmpty { SortBar(sort: $sort, liked: true) }
            if tracks.isEmpty {
                Text("Touche ⊕ sur un titre pour le retrouver ici.").font(.app(size: 14)).foregroundStyle(Theme.secondary).padding(.top, 20)
            }
            ForEach(tracks) { t in TrackRow(track: t, context: tracks, contextName: "Titres likés") }
        }
        .onChange(of: sort) { _, v in TrackSort.store(v, for: "liked") }
    }
}

struct AllSongsView: View {
    @Environment(Library.self) private var library
    var body: some View {
        let tracks = library.tracks
        CollectionPage(title: "Tous les titres", tracks: tracks, contextName: "Tous les titres", colorKey: tracks.first?.artworkKey) {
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
    @State private var sort = TrackSort.custom

    var body: some View {
        if let p = library.playlists.first(where: { $0.id == playlistID }) {
            let tracks = sort.apply(library.tracks(p.trackIDs))
            CollectionPage(title: p.name, tracks: tracks, contextName: p.name, colorKey: tracks.first?.artworkKey) {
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
                if tracks.count > 1 { SortBar(sort: $sort) }
                if tracks.isEmpty {
                    Button { adding = true } label: {
                        Text("Ajouter des titres").font(.app(size: 14, weight: .bold)).foregroundStyle(.black)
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
            .onAppear { sort = TrackSort.stored(for: p.id.uuidString) }
            .onChange(of: sort) { _, v in TrackSort.store(v, for: p.id.uuidString) }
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
