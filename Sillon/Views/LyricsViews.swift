import SwiftUI

/// One line, Spotify-style: sung and current lines white, lines still to come dark.
private struct LyricRow: View {
    let line: LyricLine
    let state: State
    let size: CGFloat
    enum State { case past, current, upcoming, unsynced }

    var body: some View {
        Text(line.text.isEmpty ? "♪" : line.text)
            .font(.app(size: size, weight: .bold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .animation(.easeOut(duration: 0.25), value: state)
    }

    private var color: Color {
        switch state {
        case .past, .current, .unsynced: return .white
        case .upcoming: return .black.opacity(0.88)
        }
    }
}

private func lineState(_ i: Int, current: Int?, synced: Bool) -> LyricRow.State {
    guard synced else { return .unsynced }
    guard let current else { return .upcoming }
    return i < current ? .past : i == current ? .current : .upcoming
}

/// Card under the player: a few lines that follow the song; tap to open full screen.
struct LyricsCard: View {
    let lyrics: Lyrics
    let color: Color
    let open: () -> Void
    @Environment(Player.self) private var player

    var body: some View {
        let current = lyrics.index(at: player.currentTime)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Paroles").font(.app(size: 17, weight: .bold))
                Spacer()
                if let t = player.current {
                    ShareLink(item: shareText(t, lyrics: lyrics, at: player.currentTime)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .bold))
                            .frame(width: 32, height: 32).background(.black.opacity(0.22), in: Circle())
                    }
                }
                Button(action: open) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32).background(.black.opacity(0.22), in: Circle())
                }
                .accessibilityIdentifier("lyrics-expand")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(lyrics.lines) { l in
                            LyricRow(line: l, state: lineState(l.id, current: current, synced: lyrics.synced), size: 28).id(l.id)
                        }
                    }
                    .padding(.vertical, 12)
                }
                .scrollDisabled(true)
                .frame(height: 270)
                .mask(LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .black, location: 0.12),
                                             .init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .onChange(of: current) { _, c in
                    guard let c else { return }
                    withAnimation(.easeInOut(duration: 0.4)) { proxy.scrollTo(max(0, c - 1), anchor: .top) }
                }
                .onAppear { if let current { proxy.scrollTo(max(0, current - 1), anchor: .top) } }
            }
        }
        .padding(16)
        .foregroundStyle(.white)
        .background(color, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lyrics-card")
    }
}

/// Full-screen lyrics: follows the song, tap a line to jump to it.
struct LyricsFullView: View {
    let lyrics: Lyrics
    let color: Color
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var userScrolledAt: Date = .distantPast

    var body: some View {
        let current = lyrics.index(at: player.currentTime)
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.down").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 36) }
                    .accessibilityIdentifier("close-lyrics")
                Spacer()
                if let t = player.current {
                    VStack(spacing: 2) {
                        Text(t.title).font(.app(size: 15, weight: .bold)).lineLimit(1)
                        Text(t.artist).font(.app(size: 15, weight: .bold)).lineLimit(1)
                    }
                }
                Spacer()
                Color.clear.frame(width: 36, height: 36)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(lyrics.lines) { l in
                            LyricRow(line: l, state: lineState(l.id, current: current, synced: lyrics.synced), size: 28)
                                .id(l.id)
                                .contentShape(Rectangle())
                                .onTapGesture { if let time = l.time { player.seek(to: time); userScrolledAt = .distantPast } }
                        }
                        if !lyrics.synced {
                            Text("Ces paroles ne sont pas synchronisées.").font(.app(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 40)
                }
                .scrollIndicators(.hidden)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                             .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .onScrollPhaseChange { _, phase in if phase == .interacting { userScrolledAt = Date() } }
                .onChange(of: current) { _, c in
                    // Follow the song unless the user scrolled in the last few seconds.
                    guard let c, Date().timeIntervalSince(userScrolledAt) > 3 else { return }
                    withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(c, anchor: UnitPoint(x: 0.5, y: 0.3)) }
                }
                .onAppear { if let current { proxy.scrollTo(current, anchor: UnitPoint(x: 0.5, y: 0.3)) } }
            }

            VStack(spacing: 8) {
                Scrubber()
                ZStack {
                    Button { player.togglePlay() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 28, weight: .bold)).foregroundStyle(.black)
                            .offset(x: player.isPlaying ? 0 : 2)
                            .frame(width: 64, height: 64).background(.white, in: Circle())
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityIdentifier("lyrics-play")
                    if let t = player.current {
                        ShareLink(item: shareText(t, lyrics: lyrics, at: player.currentTime)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 22))
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .background(color.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lyrics-full")
    }
}

/// Text shared from the lyrics: the line being sung (or the first lines) and the song.
func shareText(_ t: Track, lyrics: Lyrics, at time: TimeInterval) -> String {
    let line = lyrics.index(at: time).map { lyrics.lines[$0].text }.flatMap { $0.isEmpty ? nil : $0 }
        ?? lyrics.lines.prefix(2).map(\.text).joined(separator: "\n")
    return "« \(line) »\n\(t.title) — \(t.artist)"
}

/// "À propos de l'artiste" card.
struct ArtistCard: View {
    let track: Track
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        let name = track.artist.components(separatedBy: ", ").first ?? track.artist
        let artist = library.artist(named: track.artist) ?? library.artist(named: name)
        let count = library.tracks.filter { $0.artist.hasPrefix(name) }.count
        Button { router.open(.artist(artist?.name ?? track.artist)) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Artwork(key: artist?.artworkKey ?? track.artworkKey, seed: name, cornerRadius: 0, symbol: "person.fill")
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    .overlay(alignment: .topLeading) {
                        Text("À propos de l'artiste").font(.app(size: 16, weight: .bold))
                            .padding(16).shadow(color: .black.opacity(0.6), radius: 6)
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(.app(size: 18, weight: .bold))
                    Text("\(titresCount(count)) dans ta bibliothèque").font(.app(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("artist-card")
    }
}

/// "À suivre" card: the next three songs.
struct UpNextCard: View {
    let openQueue: () -> Void
    @Environment(Player.self) private var player

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("À suivre").font(.app(size: 16, weight: .bold))
                Spacer()
                Button(action: openQueue) {
                    Text("Ouvrir la file").font(.app(size: 13, weight: .bold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .overlay(Capsule().stroke(.white.opacity(0.5)))
                }
            }
            ForEach(Array(player.upNext.prefix(3).enumerated()), id: \.offset) { i, t in
                HStack(spacing: 12) {
                    Artwork(key: t.artworkKey, seed: t.album).frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.title).font(.app(size: 16, weight: .semibold)).lineLimit(1)
                        Text(t.artist).font(.app(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture { player.jump(toUpNext: i) }
            }
        }
        .padding(16)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
