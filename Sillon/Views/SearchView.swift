import SwiftUI

struct SearchView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var query = ""
    @State private var recents = RecentSearches()
    @FocusState private var focused: Bool

    private func match(_ s: String) -> Bool {
        s.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Rechercher").font(.app(size: 26, weight: .bold)).padding(.top, 8)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .semibold)).foregroundStyle(.black)
                    TextField("", text: $query, prompt: Text("Que souhaitez-vous écouter ?").foregroundStyle(Color(white: 0.35)))
                        .foregroundStyle(.black)
                        .font(.app(size: 15, weight: .medium))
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

                if query.isEmpty {
                    if !recentRows.isEmpty { recentSection }
                    browse
                } else { results }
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
                Text("Parcourir vos artistes").font(.app(size: 16, weight: .bold))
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
                Text("Aucun résultat pour « \(query) »").font(.app(size: 18, weight: .bold))
                Text("Vérifie l'orthographe ou essaie un autre mot-clé.").font(.app(size: 14)).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity).padding(.top, 60)
        }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(artists) { a in
                NavigationLink(value: Route.artist(a.name)) {
                    resultRow(AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())), a.name, "Artiste")
                }
                .simultaneousGesture(TapGesture().onEnded { recents.add(.artist(a.name)) })
                .accessibilityIdentifier("result-\(a.name)")
            }
            ForEach(albums) { a in
                NavigationLink(value: Route.album(a.id)) {
                    resultRow(AnyView(Artwork(key: a.artworkKey, seed: a.name)), a.name, "Album • \(a.artist)")
                }
                .simultaneousGesture(TapGesture().onEnded { recents.add(.album(a.id)) })
                .accessibilityIdentifier("result-\(a.name)")
            }
            ForEach(playlists) { p in
                NavigationLink(value: Route.playlist(p.id)) {
                    resultRow(AnyView(PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name)), p.name, "Playlist")
                }
                .simultaneousGesture(TapGesture().onEnded { recents.add(.playlist(p.id)) })
                .accessibilityIdentifier("result-\(p.name)")
            }
            ForEach(songs) { t in
                TrackRow(track: t, context: songs, contextName: "Recherche « \(query) »", onPlay: { recents.add(.song(t.id)) })
            }
        }
    }

    /// Recent items that still exist in the library, with how to show and open them.
    private var recentRows: [(item: RecentItem, art: AnyView, title: String, sub: String, route: Route?, track: Track?)] {
        recents.items.compactMap { item in
            switch item {
            case .song(let id):
                guard let t = library.track(id) else { return nil }
                return (item, AnyView(Artwork(key: t.artworkKey, seed: t.album)), t.title, "Titre • \(t.artist)", nil, t)
            case .album(let id):
                guard let a = library.albums.first(where: { $0.id == id }) else { return nil }
                return (item, AnyView(Artwork(key: a.artworkKey, seed: a.name)), a.name, "Album • \(a.artist)", .album(id), nil)
            case .artist(let name):
                guard let a = library.artist(named: name) else { return nil }
                return (item, AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())), a.name, "Artiste", .artist(name), nil)
            case .playlist(let id):
                guard let p = library.playlists.first(where: { $0.id == id }) else { return nil }
                return (item, AnyView(PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name)), p.name, "Playlist", .playlist(id), nil)
            }
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recherches récentes").font(.app(size: 18, weight: .bold)).padding(.bottom, 4)
            ForEach(recentRows, id: \.item) { r in
                HStack(spacing: 0) {
                    Group {
                        if let route = r.route {
                            NavigationLink(value: route) { recentRow(r.art, r.title, r.sub) }
                                .simultaneousGesture(TapGesture().onEnded { recents.add(r.item) })
                        } else if let t = r.track {
                            Button { recents.add(r.item); player.play([t], context: t.title) } label: { recentRow(r.art, r.title, r.sub) }
                        }
                    }
                    .accessibilityIdentifier("recent-\(r.title)")
                    Button { withAnimation(.snappy) { recents.remove(r.item) } } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.secondary)
                            .frame(width: 40, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("recent-remove-\(r.title)")
                }
            }
            Button { withAnimation(.snappy) { recents.clear() } } label: {
                Text("Effacer les recherches récentes").font(.app(size: 14, weight: .bold))
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .overlay(Capsule().stroke(Theme.secondary))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .accessibilityIdentifier("recent-clear")
        }
        .padding(.bottom, 12)
    }

    private func recentRow(_ art: AnyView, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            art.frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.app(size: 16, weight: .semibold)).lineLimit(1)
                Text(sub).font(.app(size: 14, weight: .medium)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
    }

    private func resultRow(_ art: AnyView, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            art.frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.app(size: 15.5, weight: .medium)).lineLimit(1)
                Text(sub).font(.app(size: 13)).foregroundStyle(Theme.secondary).lineLimit(1)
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
            Text(title).font(.app(size: 16, weight: .bold)).foregroundStyle(.white).lineLimit(2).padding(12)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
