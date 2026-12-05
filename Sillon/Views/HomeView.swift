import SwiftUI

struct HomeView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "Bonjour"
        case 12..<18: return "Bon après-midi"
        default: return "Bonsoir"
        }
    }

    /// Up to 6 quick-access tiles: liked songs, playlists, then recently played albums.
    private var quick: [QuickItem] {
        var items: [QuickItem] = []
        if !library.favorites.isEmpty { items.append(.liked) }
        var seen = Set<String>()
        for t in library.recentTracks {
            if let a = library.album(for: t), seen.insert(a.id).inserted { items.append(.album(a)) }
        }
        items += library.playlists.prefix(3).map { .playlist($0) }
        for a in library.albums where seen.insert(a.id).inserted { items.append(.album(a)) }
        return Array(items.prefix(6))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Text(greeting).font(.system(size: 26, weight: .bold))
                    Spacer()
                    if library.isScanning { ProgressView().tint(Theme.secondary) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if library.tracks.isEmpty && !library.isScanning {
                    EmptyLibraryView()
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(quick) { QuickTile(item: $0) }
                    }
                    .padding(.horizontal, 16)

                    if !library.recentTracks.isEmpty {
                        Shelf(title: "Écoutés récemment") {
                            ForEach(library.recentTracks.prefix(12)) { t in
                                Button { player.play(library.recentTracks, startAt: t, context: "Écoutés récemment") } label: {
                                    Card(title: t.title, subtitle: t.artist, art: AnyView(Artwork(key: t.artworkKey, seed: t.album)), width: 128)
                                }
                                .buttonStyle(PressScale())
                            }
                        }
                    }

                    Shelf(title: "Ajouts récents") {
                        ForEach(library.recentlyAdded.prefix(12)) { t in
                            Button { player.play(library.recentlyAdded, startAt: t, context: "Ajouts récents") } label: {
                                Card(title: t.title, subtitle: t.artist, art: AnyView(Artwork(key: t.artworkKey, seed: t.album)))
                            }
                            .buttonStyle(PressScale())
                        }
                    }

                    if !library.albums.isEmpty {
                        Shelf(title: "Vos albums") {
                            ForEach(library.albums) { a in
                                NavigationLink(value: Route.album(a.id)) {
                                    Card(title: a.name, subtitle: a.artist, art: AnyView(Artwork(key: a.artworkKey, seed: a.name)))
                                }
                                .buttonStyle(PressScale())
                            }
                        }
                    }

                    if !library.artists.isEmpty {
                        Shelf(title: "Vos artistes") {
                            ForEach(library.artists) { a in
                                NavigationLink(value: Route.artist(a.name)) {
                                    Card(title: a.name, subtitle: "Artiste", art: AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill")), round: true, width: 128)
                                }
                                .buttonStyle(PressScale())
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await library.scan() }
        .background {
            LinearGradient(colors: [Theme.accent.opacity(0.18), Theme.background], startPoint: .top, endPoint: .center).ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

enum QuickItem: Identifiable {
    case liked, album(Album), playlist(Playlist)
    var id: String {
        switch self {
        case .liked: return "liked"
        case .album(let a): return "a" + a.id
        case .playlist(let p): return "p" + p.id.uuidString
        }
    }
}

struct QuickTile: View {
    let item: QuickItem
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 8) {
                art.frame(width: 56, height: 56)
                Text(title).font(.system(size: 13, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if player.contextName == contextName && player.isPlaying {
                    EqualizerBars(animating: true).padding(.trailing, 8)
                }
            }
            .foregroundStyle(.white)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(PressScale())
    }

    private var route: Route {
        switch item {
        case .liked: return .liked
        case .album(let a): return .album(a.id)
        case .playlist(let p): return .playlist(p.id)
        }
    }
    private var title: String {
        switch item {
        case .liked: return "Titres likés"
        case .album(let a): return a.name
        case .playlist(let p): return p.name
        }
    }
    private var contextName: String {
        switch item {
        case .liked: return "Titres likés"
        case .album(let a): return a.name
        case .playlist(let p): return p.name
        }
    }
    @ViewBuilder private var art: some View {
        switch item {
        case .liked: LikedArtwork(cornerRadius: 0)
        case .album(let a): Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0)
        case .playlist(let p): PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name, cornerRadius: 0)
        }
    }
}

struct EmptyLibraryView: View {
    @Environment(Library.self) private var library
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "music.note.house").font(.system(size: 40)).foregroundStyle(Theme.accent)
            Text("Ajoute ta musique").font(.system(size: 22, weight: .bold))
            VStack(alignment: .leading, spacing: 10) {
                step(1, "Branche ton iPhone à ton Mac et ouvre le Finder.")
                step(2, "Clique sur ton iPhone, puis l'onglet « Fichiers ».")
                step(3, "Glisse tes .mp3 sur « Sillon ». Mets une image du même nom pour la pochette : titre.mp3 + titre.jpg.")
                step(4, "Reviens ici : les titres apparaissent tout seuls.")
            }
            Button { importing = true } label: {
                Text("Importer depuis Fichiers").font(.system(size: 15, weight: .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 22).padding(.vertical, 12).background(.white, in: Capsule())
            }
            .buttonStyle(PressScale())
            .padding(.top, 6)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .image], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { Task { await library.importFiles(urls) } }
        }
    }

    private func step(_ n: Int, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black).frame(width: 22, height: 22).background(Theme.accent, in: Circle())
            Text(s).font(.system(size: 14.5)).foregroundStyle(Theme.secondary)
        }
    }
}
