import SwiftUI

struct SearchView: View {
    @Environment(Library.self) private var library
    @State private var query = ""
    @FocusState private var focused: Bool

    private func match(_ s: String) -> Bool {
        s.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Rechercher").font(.system(size: 26, weight: .bold)).padding(.top, 8)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .semibold)).foregroundStyle(.black)
                    TextField("", text: $query, prompt: Text("Que souhaitez-vous écouter ?").foregroundStyle(Color(white: 0.35)))
                        .foregroundStyle(.black)
                        .font(.system(size: 15, weight: .medium))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .focused($focused)
                        .accessibilityIdentifier("search-field")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark").foregroundStyle(.black) }
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(.white, in: RoundedRectangle(cornerRadius: 6))

                if query.isEmpty { browse } else { results }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var browse: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !library.artists.isEmpty {
                Text("Parcourir vos artistes").font(.system(size: 16, weight: .bold))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    NavigationLink(value: Route.allSongs) { BrowseTile(title: "Tous les titres", color: Theme.accent.mix(with: .black, by: 0.3), artKey: library.tracks.first?.artworkKey) }
                    NavigationLink(value: Route.liked) { BrowseTile(title: "Titres likés", color: Color(red: 0.35, green: 0.25, blue: 0.80), artKey: library.favoriteTracks.first?.artworkKey) }
                    ForEach(library.artists) { a in
                        NavigationLink(value: Route.artist(a.name)) { BrowseTile(title: a.name, color: Theme.tileColor(a.name), artKey: a.artworkKey) }
                    }
                }
            }
        }
    }

    @ViewBuilder private var results: some View {
        let songs = library.tracks.filter { match($0.title) || match($0.artist) || match($0.album) }
        let albums = library.albums.filter { match($0.name) || match($0.artist) }
        let artists = library.artists.filter { match($0.name) }
        let playlists = library.playlists.filter { match($0.name) }

        if songs.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty {
            VStack(spacing: 8) {
                Text("Aucun résultat pour « \(query) »").font(.system(size: 18, weight: .bold))
                Text("Vérifie l'orthographe ou essaie un autre mot-clé.").font(.system(size: 14)).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity).padding(.top, 60)
        }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(artists) { a in
                NavigationLink(value: Route.artist(a.name)) {
                    resultRow(AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())), a.name, "Artiste")
                }
            }
            ForEach(albums) { a in
                NavigationLink(value: Route.album(a.id)) {
                    resultRow(AnyView(Artwork(key: a.artworkKey, seed: a.name)), a.name, "Album • \(a.artist)")
                }
            }
            ForEach(playlists) { p in
                NavigationLink(value: Route.playlist(p.id)) {
                    resultRow(AnyView(PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name)), p.name, "Playlist")
                }
            }
            ForEach(songs) { t in
                TrackRow(track: t, context: songs, contextName: "Recherche « \(query) »")
            }
        }
    }

    private func resultRow(_ art: AnyView, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            art.frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15.5, weight: .medium)).lineLimit(1)
                Text(sub).font(.system(size: 13)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(Theme.tertiary)
        }
        .foregroundStyle(.white)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct BrowseTile: View {
    let title: String
    let color: Color
    let artKey: String?
    var body: some View {
        ZStack(alignment: .topLeading) {
            color
            Artwork(key: artKey, seed: title)
                .frame(width: 64, height: 64)
                .rotationEffect(.degrees(25))
                .shadow(color: .black.opacity(0.3), radius: 4, x: 2, y: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: 14, y: 6)
            Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(.white).lineLimit(2).padding(12)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
