import SwiftUI

enum LibraryFilter: String, CaseIterable { case playlists = "Playlists", albums = "Albums", artists = "Artistes", songs = "Titres" }

struct LibraryView: View {
    @Environment(Library.self) private var library
    @State private var filter: LibraryFilter?
    @State private var naming = false
    @State private var importing = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Bibliothèque").font(.system(size: 26, weight: .bold))
                    Spacer()
                    Menu {
                        Button { naming = true } label: { Label("Nouvelle playlist", systemImage: "music.note.list") }
                        Button { importing = true } label: { Label("Importer des fichiers", systemImage: "square.and.arrow.down") }
                    } label: {
                        Image(systemName: "plus").font(.system(size: 22, weight: .regular)).frame(width: 36, height: 36)
                    }
                    .accessibilityIdentifier("library-add")
                }
                .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if filter != nil {
                            Button { withAnimation(.snappy) { filter = nil } } label: {
                                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 32, height: 32).background(Theme.elevated2, in: Circle())
                            }
                        }
                        ForEach(LibraryFilter.allCases, id: \.self) { f in
                            if filter == nil || filter == f {
                                Button { withAnimation(.snappy) { filter = filter == f ? nil : f } } label: {
                                    Text(f.rawValue).font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(filter == f ? .black : .white)
                                        .padding(.horizontal, 14).frame(height: 32)
                                        .background(filter == f ? Theme.accent : Theme.elevated2, in: Capsule())
                                }
                                .accessibilityIdentifier("filter-\(f.rawValue)")
                            }
                        }
                    }
                }
                .foregroundStyle(.white)

                LazyVStack(alignment: .leading, spacing: 12) {
                    if filter == nil || filter == .playlists {
                        NavigationLink(value: Route.liked) {
                            LibraryRow(art: AnyView(LikedArtwork()), title: "Titres likés", subtitle: "Playlist • \(titresCount(library.favorites.count))", pinned: true)
                        }
                        ForEach(library.playlists) { p in
                            NavigationLink(value: Route.playlist(p.id)) {
                                LibraryRow(art: AnyView(PlaylistArtwork(keys: library.tracks(p.trackIDs).map(\.artworkKey), seed: p.name)), title: p.name, subtitle: "Playlist • \(titresCount(p.trackIDs.count))")
                            }
                            .contextMenu { Button(role: .destructive) { library.delete(p) } label: { Label("Supprimer la playlist", systemImage: "trash") } }
                        }
                    }
                    if filter == nil || filter == .songs {
                        NavigationLink(value: Route.allSongs) {
                            LibraryRow(art: AnyView(Artwork(key: nil, seed: "Tous", symbol: "music.note")), title: "Tous les titres", subtitle: titresCount(library.tracks.count))
                        }
                    }
                    if filter == nil || filter == .albums {
                        ForEach(library.albums) { a in
                            NavigationLink(value: Route.album(a.id)) {
                                LibraryRow(art: AnyView(Artwork(key: a.artworkKey, seed: a.name)), title: a.name, subtitle: "Album • \(a.artist)")
                            }
                        }
                    }
                    if filter == nil || filter == .artists {
                        ForEach(library.artists) { a in
                            NavigationLink(value: Route.artist(a.name)) {
                                LibraryRow(art: AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill").clipShape(Circle())), title: a.name, subtitle: "Artiste")
                            }
                        }
                    }
                }
                .buttonStyle(PressScale())
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await library.scan() }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Nommer la playlist", isPresented: $naming) {
            TextField("Ma playlist", text: $name)
            Button("Annuler", role: .cancel) { name = "" }
            Button("Créer") { library.createPlaylist(name); name = "" }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .image], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { Task { await library.importFiles(urls) } }
        }
    }
}

struct LibraryRow: View {
    let art: AnyView
    let title: String
    let subtitle: String
    var pinned = false
    var body: some View {
        HStack(spacing: 12) {
            art.frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .medium)).lineLimit(1)
                HStack(spacing: 4) {
                    if pinned { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Theme.accent).rotationEffect(.degrees(45)) }
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
    }
}
