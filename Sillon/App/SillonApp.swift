import SwiftUI

@main
struct SillonApp: App {
    @State private var library: Library
    @State private var player: Player
    @State private var router = Router()
    @Environment(\.scenePhase) private var phase

    init() {
        let lib = Library()
        _library = State(initialValue: lib)
        _player = State(initialValue: Player(library: lib))
        UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor = UIColor(Theme.accent)
        // Sheet titles (queue, add to playlist) use Figtree too.
        let bold = UIFontDescriptor(fontAttributes: [.family: "Figtree", .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.bold]])
        UINavigationBar.appearance().titleTextAttributes = [.font: UIFont(descriptor: bold, size: 17)]
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(player)
                .environment(router)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task {
                    player.restoreSession()
                    await library.scan()
                    player.prune(using: library)
                    player.restoreSession()
                }
                .onChange(of: phase) { _, p in
                    if p == .active { Task { await library.scan(); player.prune(using: library) } }
                }
        }
    }
}

enum Tab: Hashable { case home, search, library }

enum Route: Hashable {
    case album(String)      // Album.id
    case artist(String)
    case playlist(UUID)
    case liked
    case allSongs
}

@MainActor
@Observable
final class Router {
    var tab: Tab = .home
    var paths: [Tab: NavigationPath] = [.home: NavigationPath(), .search: NavigationPath(), .library: NavigationPath()]
    var showPlayer = false

    func binding(_ t: Tab) -> Binding<NavigationPath> {
        Binding(get: { self.paths[t] ?? NavigationPath() }, set: { self.paths[t] = $0 })
    }

    func open(_ r: Route) {
        showPlayer = false
        paths[tab, default: NavigationPath()].append(r)
    }

    func select(_ t: Tab) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if tab == t { paths[t] = NavigationPath() } else { tab = t }
    }
}
