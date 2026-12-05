import SwiftUI

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var router = router
        ZStack {
            Theme.background.ignoresSafeArea()
            tabStack(.home) { HomeView() }
            tabStack(.search) { SearchView() }
            tabStack(.library) { LibraryView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if player.current != nil {
                    MiniPlayer()
                        .padding(.horizontal, 8)
                        .padding(.bottom, 4)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                TabBar()
            }
            .background(alignment: .bottom) {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.45), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.top, -30)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: player.current != nil)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fullScreenCover(isPresented: $router.showPlayer) { NowPlayingView() }
    }

    @ViewBuilder
    private func tabStack<C: View>(_ t: Tab, @ViewBuilder content: () -> C) -> some View {
        NavigationStack(path: router.binding(t)) {
            content()
                .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
        .opacity(router.tab == t ? 1 : 0)
        .allowsHitTesting(router.tab == t)
        .accessibilityHidden(router.tab != t)
    }
}

struct RouteView: View {
    let route: Route
    @Environment(Library.self) private var library
    var body: some View {
        switch route {
        case .album(let id):
            if let a = library.albums.first(where: { $0.id == id }) { AlbumView(album: a) } else { MissingView() }
        case .artist(let n):
            if let a = library.artist(named: n) { ArtistView(artist: a) } else { MissingView() }
        case .playlist(let id):
            if library.playlists.contains(where: { $0.id == id }) { PlaylistView(playlistID: id) } else { MissingView() }
        case .liked: LikedView()
        case .allSongs: AllSongsView()
        }
    }
}

struct MissingView: View {
    var body: some View {
        ContentUnavailableView("Introuvable", systemImage: "questionmark.circle", description: Text("Cet élément n'existe plus."))
    }
}

struct TabBar: View {
    @Environment(Router.self) private var router
    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Accueil", "house", "house.fill")
            item(.search, "Rechercher", "magnifyingglass", "magnifyingglass")
            item(.library, "Bibliothèque", "books.vertical", "books.vertical.fill")
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private func item(_ t: Tab, _ title: String, _ icon: String, _ sel: String) -> some View {
        let on = router.tab == t
        return Button { router.select(t) } label: {
            VStack(spacing: 4) {
                Image(systemName: on ? sel : icon)
                    .font(.system(size: 21, weight: on ? .bold : .regular))
                    .frame(height: 24)
                Text(title).font(.system(size: 10.5, weight: on ? .semibold : .regular))
            }
            .foregroundStyle(on ? .white : Theme.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("tab-\(title)")
    }
}
