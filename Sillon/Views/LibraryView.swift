import SwiftUI

enum LibrarySort: String, CaseIterable { case recent = "Récents", alpha = "Ordre alphabétique", size = "Nombre de titres" }

struct LibraryItem: Identifiable {
    let id: String
    let route: Route
    let title: String
    let subtitle: String
    let art: AnyView
    var pinned = false
    var round = false
    let count: Int
    let added: Date
    var playlist: Playlist? = nil
}

enum LibraryFilter: String, CaseIterable { case playlists = "Playlists", albums = "Albums", artists = "Artistes", songs = "Titres" }

struct LibraryView: View {
    @Environment(Library.self) private var library
    @State private var filter: LibraryFilter?
    @State private var naming = false
    @State private var importing = false
    @State private var name = ""
    @AppStorage("librarySort") private var sort: LibrarySort = .recent
    @AppStorage("libraryGrid") private var grid = false

    /// What the list shows: playlists always, then albums and artists by filter. Without a filter,
    /// single-song "albums" and artists stay out of the way (they are one tap away in their filter).
    private var items: [LibraryItem] {
        var pinned: [LibraryItem] = []
        var rest: [LibraryItem] = []
        let showAll = filter == nil
        if showAll || filter == .playlists {
            pinned.append(LibraryItem(id: "liked", route: .liked, title: "Titres likés", subtitle: "Playlist • \(titresCount(library.favorites.count))",
                                      art: AnyView(LikedArtwork()), pinned: true, count: library.favorites.count, added: .distantFuture))
            rest += library.playlists.map { p in
                let ts = library.tracks(p.trackIDs)
                return LibraryItem(id: "p" + p.id.uuidString, route: .playlist(p.id), title: p.name, subtitle: "Playlist • \(titresCount(ts.count))",
                                   art: AnyView(PlaylistArtwork(keys: ts.map(\.artworkKey), seed: p.name)), count: ts.count,
                                   added: max(p.created, ts.map(\.dateAdded).max() ?? .distantPast), playlist: p)
            }
        }
        if showAll || filter == .songs {
            rest.append(LibraryItem(id: "all", route: .allSongs, title: "Tous les titres", subtitle: titresCount(library.tracks.count),
                                    art: AnyView(PlaylistArtwork(keys: library.tracks.map(\.artworkKey), seed: "Tous")), count: library.tracks.count,
                                    added: library.tracks.map(\.dateAdded).max() ?? .distantPast))
        }
        if showAll || filter == .albums {
            rest += library.albums.filter { !showAll || $0.tracks.count >= 2 }.map { a in
                LibraryItem(id: "a" + a.id, route: .album(a.id), title: a.name, subtitle: "Album • \(a.artist)",
                            art: AnyView(Artwork(key: a.artworkKey, seed: a.name)), count: a.tracks.count,
                            added: a.tracks.map(\.dateAdded).max() ?? .distantPast)
            }
        }
        if filter == .artists {
            rest += library.artists.map { a in
                LibraryItem(id: "r" + a.name, route: .artist(a.name), title: a.name, subtitle: "Artiste • \(titresCount(a.tracks.count))",
                            art: AnyView(Artwork(key: a.artworkKey, seed: a.name, cornerRadius: 0, symbol: "person.fill")), round: true,
                            count: a.tracks.count, added: a.tracks.map(\.dateAdded).max() ?? .distantPast)
            }
        }
        switch sort {
        case .recent: rest.sort { $0.added > $1.added }
        case .alpha: rest.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .size: rest.sort { $0.count > $1.count }
        }
        return pinned + rest
    }

    @ViewBuilder private func menu(for item: LibraryItem) -> some View {
        if let p = item.playlist {
            Button(role: .destructive) { library.delete(p) } label: { Label("Supprimer la playlist", systemImage: "trash") }
        }
    }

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

                HStack {
                    Menu {
                        Picker("Trier par", selection: $sort) {
                            ForEach(LibrarySort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .bold))
                            Text(sort.rawValue).font(.system(size: 13.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                    }
                    .accessibilityIdentifier("library-sort")
                    Spacer()
                    Button { withAnimation(.snappy) { grid.toggle() } } label: {
                        Image(systemName: grid ? "list.bullet" : "square.grid.2x2").font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white).frame(width: 32, height: 32)
                    }
                    .accessibilityIdentifier("library-layout")
                }

                Group {
                if grid {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3), spacing: 18) {
                        ForEach(items) { item in
                            NavigationLink(value: item.route) {
                                VStack(alignment: item.round ? .center : .leading, spacing: 6) {
                                    item.art.aspectRatio(1, contentMode: .fit)
                                        .clipShape(item.round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 4)))
                                    Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    Text(item.subtitle).font(.system(size: 11.5)).foregroundStyle(Theme.secondary).lineLimit(1)
                                }
                                .foregroundStyle(.white)
                            }
                            .contextMenu { menu(for: item) }
                            .accessibilityIdentifier("lib-\(item.title)")
                        }
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(items) { item in
                            NavigationLink(value: item.route) {
                                LibraryRow(art: item.art, title: item.title, subtitle: item.subtitle, pinned: item.pinned)
                            }
                            .contextMenu { menu(for: item) }
                            .accessibilityIdentifier("lib-\(item.title)")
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
