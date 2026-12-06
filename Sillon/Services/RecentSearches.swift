import Foundation
import Observation

/// What was opened from Search, newest first (like Spotify's "Recent searches").
enum RecentItem: Codable, Hashable {
    case song(String), album(String), artist(String), playlist(UUID)
}

@MainActor
@Observable
final class RecentSearches {
    static let key = "recentSearches"
    private(set) var items: [RecentItem]

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        items = data.flatMap { try? JSONDecoder().decode([RecentItem].self, from: $0) } ?? []
    }

    func add(_ item: RecentItem) {
        items.removeAll { $0 == item }
        items.insert(item, at: 0)
        if items.count > 15 { items.removeLast(items.count - 15) }
        save()
    }

    func remove(_ item: RecentItem) { items.removeAll { $0 == item }; save() }
    func clear() { items = []; save() }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: Self.key) }
}
