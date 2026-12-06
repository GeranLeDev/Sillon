import SwiftUI

struct TrackRowContent: View {
    let track: Track
    var showArt = true
    var number: Int? = nil
    var highlight = false
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    var body: some View {
        let isCurrent = player.current?.id == track.id
        HStack(spacing: 12) {
            if let number {
                Group {
                    if isCurrent { EqualizerBars(animating: player.isPlaying) }
                    else { Text("\(number)").font(.app(size: 15)).foregroundStyle(Theme.secondary) }
                }
                .frame(width: 22)
            }
            if showArt {
                Artwork(key: track.artworkKey, seed: track.album).frame(width: 48, height: 48)
            }
            // Proportions measured on Spotify for iPhone: 48 pt cover, 64 pt row; 18/15 pt in Figtree
            // gives the same text width as Spotify's 17/14.
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.app(size: 18, weight: .semibold))
                    .foregroundStyle(isCurrent || highlight ? Theme.accent : .white)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if library.isFavorite(track) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.accent)
                    }
                    Text(track.artist).font(.app(size: 15, weight: .medium)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isCurrent && number == nil { EqualizerBars(animating: player.isPlaying) }
        }
        .frame(minHeight: 48)
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

/// A song row: tap to play within `context`, "…" menu for everything else.
struct TrackRow: View {
    let track: Track
    let context: [Track]
    let contextName: String
    var showArt = true
    var number: Int? = nil
    var onRemove: (() -> Void)? = nil
    /// Called when the row starts playing (search remembers it).
    var onPlay: (() -> Void)? = nil
    @Environment(Player.self) private var player
    @State private var addTo: Track?

    var body: some View {
        HStack(spacing: 4) {
            Button {
                onPlay?()
                if player.current?.id == track.id { player.togglePlay() }
                else { player.play(context, startAt: track, context: contextName, shuffled: false) }
            } label: {
                TrackRowContent(track: track, showArt: showArt, number: number).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("track-\(track.title)")
            Menu {
                TrackMenuItems(track: track, addTo: $addTo, onRemove: onRemove)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.secondary).frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("menu-\(track.title)")
        }
        .contextMenu { TrackMenuItems(track: track, addTo: $addTo, onRemove: onRemove) }
        .sheet(item: $addTo) { AddToPlaylistSheet(track: $0) }
    }
}

struct TrackMenuItems: View {
    let track: Track
    @Binding var addTo: Track?
    var inPlayer = false
    var onRemove: (() -> Void)? = nil
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        Button { library.toggleFavorite(track) } label: {
            Label(library.isFavorite(track) ? "Retirer des Titres likés" : "Ajouter aux Titres likés",
                  systemImage: library.isFavorite(track) ? "checkmark.circle.fill" : "plus.circle")
        }
        Button { addTo = track } label: { Label("Ajouter à une playlist", systemImage: "text.badge.plus") }
        Button { player.play(library.radio(for: track), context: "Radio \(track.title)") } label: {
            Label("Lancer la radio", systemImage: "dot.radiowaves.left.and.right")
        }
        if !inPlayer {
            Button { player.playNext(track) } label: { Label("Lire ensuite", systemImage: "text.line.first.and.arrowtriangle.forward") }
            Button { player.addToQueue(track) } label: { Label("Ajouter à la file d'attente", systemImage: "text.line.last.and.arrowtriangle.forward") }
        }
        if let onRemove {
            Button(role: .destructive, action: onRemove) { Label("Retirer de cette playlist", systemImage: "minus.circle") }
        }
        Divider()
        if let a = library.album(for: track) {
            Button { router.open(.album(a.id)) } label: { Label("Voir l'album", systemImage: "square.stack") }
        }
        Button { router.open(.artist(track.artist)) } label: { Label("Voir l'artiste", systemImage: "person") }
        Divider()
        Button(role: .destructive) { library.deleteFile(track) } label: {
            Label("Supprimer du téléphone", systemImage: "trash")
        }
    }
}

struct AddToPlaylistSheet: View {
    let track: Track
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        NavigationStack {
            List {
                Button { naming = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus").font(.system(size: 22)).frame(width: 52, height: 52).background(Theme.elevated2, in: RoundedRectangle(cornerRadius: 4))
                        Text("Nouvelle playlist").font(.app(size: 16, weight: .semibold))
                    }
                }
                .listRowBackground(Color.clear)
                ForEach(library.playlists) { p in
                    Button { library.add(track, to: p); dismiss() } label: {
                        HStack(spacing: 12) {
                            PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name).frame(width: 52, height: 52)
                            VStack(alignment: .leading) {
                                Text(p.name).font(.app(size: 16, weight: .semibold))
                                Text("\(p.trackIDs.count) titres").font(.app(size: 13)).foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            if p.trackIDs.contains(track.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .foregroundStyle(.white)
            .navigationTitle("Ajouter à une playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Annuler") { dismiss() } } }
            .alert("Nommer la playlist", isPresented: $naming) {
                TextField("Ma playlist", text: $name)
                Button("Annuler", role: .cancel) {}
                Button("Créer") { library.createPlaylist(name, with: [track.id]); dismiss() }
            }
        }
        .presentationBackground(Theme.background)
    }
}

/// Square card used in horizontal shelves.
struct Card: View {
    let title: String
    let subtitle: String
    var art: AnyView
    var round = false
    var width: CGFloat = 148

    var body: some View {
        VStack(alignment: round ? .center : .leading, spacing: 8) {
            art.frame(width: width, height: width)
                .clipShape(round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 6, style: .continuous)))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            VStack(alignment: round ? .center : .leading, spacing: 2) {
                Text(title).font(.app(size: 13.5, weight: .semibold)).lineLimit(round ? 1 : 2)
                Text(subtitle).font(.app(size: 12.5)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            .multilineTextAlignment(round ? .center : .leading)
        }
        .frame(width: width, alignment: round ? .center : .leading)
        .foregroundStyle(.white)
    }
}

struct Shelf<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.app(size: 22, weight: .bold)).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) { content }.padding(.horizontal, 16)
            }
            .scrollClipDisabled()
        }
    }
}

/// Big header used by album / playlist / artist pages, with a colour wash from the cover.
struct CollectionHeader<Art: View>: View {
    let colorKey: String?
    var fixedTint: Color? = nil
    let title: String
    let subtitle: String
    let meta: String
    var tracks: [Track]
    var contextName: String
    var extraButtons: AnyView? = nil
    @ViewBuilder var art: Art
    @Environment(Player.self) private var player
    @State private var tint: Color = Theme.elevated2

    var body: some View {
        let playingHere = player.contextName == contextName && player.isPlaying
        VStack(alignment: .leading, spacing: 14) {
            art
                .frame(width: 240, height: 240)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                // Spotify-style: the cover shrinks and fades as it scrolls under the bar.
                .visualEffect { content, proxy in
                    let y = proxy.frame(in: .scrollView).minY
                    let p = min(max(-y / 260, 0), 1)
                    return content
                        .scaleEffect(1 - 0.3 * p, anchor: .bottom)
                        .opacity(1 - p)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            Text(title).font(.app(size: 25, weight: .bold)).lineLimit(2)
            if !subtitle.isEmpty { Text(subtitle).font(.app(size: 14, weight: .semibold)) }
            Text(meta).font(.app(size: 13)).foregroundStyle(Theme.secondary)
            HStack(spacing: 22) {
                if let extraButtons { extraButtons }
                Spacer()
                HStack(spacing: 22) {
                Button { player.play(tracks, context: contextName, shuffled: true) } label: {
                    Image(systemName: "shuffle").font(.system(size: 22)).foregroundStyle(player.shuffle && player.contextName == contextName ? Theme.accent : Theme.secondary)
                }
                .accessibilityIdentifier("shuffle-collection")
                PlayCircleButton(isPlaying: playingHere) {
                    if player.contextName == contextName, player.current != nil { player.togglePlay() }
                    else { player.play(tracks, context: contextName, shuffled: player.shuffle) }
                }
                .accessibilityIdentifier("play-collection")
                }
                .disabled(tracks.isEmpty)
                .opacity(tracks.isEmpty ? 0.4 : 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .foregroundStyle(.white)
        .background(alignment: .top) {
            LinearGradient(colors: [tint, tint.mix(with: Theme.background, by: 0.6), Theme.background], startPoint: .top, endPoint: .bottom)
                .frame(height: 760).padding(.top, -400)
        }
        .task(id: colorKey) {
            if let fixedTint { tint = fixedTint; return }
            let c = await ArtworkStore.shared.color(for: colorKey)
            withAnimation(.easeOut(duration: 0.3)) { tint = c ?? Theme.elevated2 }
        }
    }
}

extension Array where Element == Track {
    var totalDurationText: String {
        let s = Int(reduce(0) { $0 + $1.duration })
        let h = s / 3600, m = s / 60 % 60
        return h > 0 ? "\(h) h \(m) min" : "\(m) min \(s % 60) s"
    }
}

func titresCount(_ n: Int) -> String { n == 1 ? "1 titre" : "\(n) titres" }

/// Order of the songs in a playlist, remembered per playlist.
enum TrackSort: String, CaseIterable {
    case custom, recent, title, artist, album

    func label(liked: Bool) -> String {
        switch self {
        case .custom: return liked ? "Ajout récent" : "Ordre personnalisé"
        case .recent: return "Ajout récent"
        case .title: return "Titre"
        case .artist: return "Artiste"
        case .album: return "Album"
        }
    }

    /// `tracks` come in the playlist's own order (oldest added first; newest first for liked songs).
    func apply(_ tracks: [Track]) -> [Track] {
        func by(_ k: (Track) -> String) -> [Track] {
            tracks.sorted { k($0).localizedStandardCompare(k($1)) == .orderedAscending }
        }
        switch self {
        case .custom: return tracks
        case .recent: return tracks.reversed()
        case .title: return by(\.title)
        case .artist: return by { "\($0.artist) \($0.album) \($0.title)" }
        case .album: return by { "\($0.album) \(String(format: "%03d", $0.trackNumber ?? 0)) \($0.title)" }
        }
    }

    private static let key = "playlistSort"
    static func stored(for id: String) -> TrackSort {
        (UserDefaults.standard.dictionary(forKey: key)?[id] as? String).flatMap(TrackSort.init) ?? .custom
    }
    static func store(_ s: TrackSort, for id: String) {
        var d = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        d[id] = s.rawValue
        UserDefaults.standard.set(d, forKey: key)
    }
}

/// "Trier" button above the songs of a playlist.
struct SortBar: View {
    @Binding var sort: TrackSort
    var liked = false

    var body: some View {
        let options = liked ? TrackSort.allCases.filter { $0 != .recent } : TrackSort.allCases
        Menu {
            Picker("Trier par", selection: $sort) {
                ForEach(options, id: \.self) { Text($0.label(liked: liked)).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .bold))
                Text(sort.label(liked: liked)).font(.app(size: 14, weight: .semibold))
            }
            .foregroundStyle(Theme.secondary)
            .padding(.vertical, 6)
        }
        .accessibilityIdentifier("sort-tracks")
    }
}
