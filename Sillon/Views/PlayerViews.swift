import SwiftUI

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @State private var tint: Color = Theme.elevated2

    var body: some View {
        if let t = player.current {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Artwork(key: t.artworkKey, seed: t.album, cornerRadius: 4)
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.app(size: 13.5, weight: .semibold)).lineLimit(1)
                        Text(t.artist).font(.app(size: 12.5)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(t.id)
                    .transition(.opacity)
                    Button { library.toggleFavorite(t) } label: {
                        Image(systemName: library.isFavorite(t) ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 22))
                            .foregroundStyle(library.isFavorite(t) ? Theme.accent : .white)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityIdentifier("mini-like")
                    Button { player.togglePlay() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22))
                            .frame(width: 34, height: 34)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityIdentifier("mini-play")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                MiniProgress().padding(.horizontal, 8)
            }
            .foregroundStyle(.white)
            .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { router.showPlayer = true }
            .gesture(DragGesture(minimumDistance: 20).onEnded { v in
                if v.translation.width < -50 { player.next() } else if v.translation.width > 50 { player.previous() }
                else if v.translation.height < -30 { router.showPlayer = true }
            })
            .task(id: t.artworkKey) {
                let c = await ArtworkStore.shared.color(for: t.artworkKey)
                withAnimation(.easeInOut(duration: 0.4)) { tint = (c ?? Theme.elevated2).mix(with: .black, by: 0.35) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mini-player")
        }
    }
}

private struct MiniProgress: View {
    @Environment(Player.self) private var player
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.25))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white)
                        .frame(width: g.size.width * CGFloat(player.duration > 0 ? min(1, player.currentTime / player.duration) : 0))
                }
        }
        .frame(height: 2)
    }
}

struct NowPlayingView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var tint: Color = Theme.elevated2
    @State private var dragY: CGFloat = 0
    @State private var showQueue = false
    @State private var addTo: Track?
    @State private var lyrics: Lyrics?
    @State private var showLyrics = false

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 16) {
                    if let t = player.current {
                        mainPanel(t, size: geo.size)
                            .frame(height: geo.size.height)
                            .padding(.horizontal, 24)
                        // Cards under the player, as on Spotify: lyrics, artist, up next.
                        VStack(spacing: 16) {
                            if let lyrics {
                                LyricsCard(lyrics: lyrics, color: Theme.lyricsColor(tint)) { showLyrics = true }
                            }
                            ArtistCard(track: t)
                            if !player.upNext.isEmpty { UpNextCard { showQueue = true } }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 32)
                    }
                }
                .foregroundStyle(.white)
            }
            .scrollIndicators(.hidden)
            .background {
                LinearGradient(colors: [tint, tint.mix(with: .black, by: 0.75), .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
                    .background(Color.black.ignoresSafeArea())
            }
        }
        .offset(y: max(0, dragY))
        .task(id: player.current?.artworkKey) {
            let c = await ArtworkStore.shared.color(for: player.current?.artworkKey)
            withAnimation(.easeInOut(duration: 0.5)) { tint = c ?? Theme.elevated2 }
        }
        .task(id: player.current?.id) {
            lyrics = nil
            guard let t = player.current else { return }
            let l = await LyricsStore.shared.lyrics(for: t)
            if player.current?.id == t.id { withAnimation(.easeOut(duration: 0.25)) { lyrics = l } }
        }
        .sheet(isPresented: $showQueue) { QueueView().presentationDetents([.large]).presentationBackground(Theme.background) }
        .sheet(item: $addTo) { AddToPlaylistSheet(track: $0) }
        .fullScreenCover(isPresented: $showLyrics) {
            if let lyrics { LyricsFullView(lyrics: lyrics, color: Theme.lyricsColor(tint)) }
        }
        .onChange(of: player.current == nil) { _, empty in if empty { dismiss() } }
        // Invisible marker read by the end-to-end tests while two songs overlap.
        .overlay(alignment: .topLeading) {
            if player.isCrossfading { Color.clear.frame(width: 1, height: 1).accessibilityIdentifier("crossfading") }
        }
    }

    /// Pull the top part down to close the player.
    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 15).onChanged { v in
            if v.translation.height > abs(v.translation.width) { dragY = v.translation.height }
        }.onEnded { v in
            if v.translation.height > 140 || v.predictedEndTranslation.height > 400 { dismiss() }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { dragY = 0 }
        }
    }

    private func mainPanel(_ t: Track, size: CGSize) -> some View {
        // Header, title, scrubber and controls need about 370 pt; the cover gets the rest.
        let side = max(160, min(size.width - 48, size.height - 370))
        return VStack(spacing: 0) {
            header.contentShape(Rectangle()).gesture(dismissDrag)
            Spacer(minLength: 16)
            Artwork(key: t.artworkKey, seed: t.album, cornerRadius: 8)
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                .scaleEffect(player.isPlaying ? 1 : 0.9)
                .animation(.spring(response: 0.45, dampingFraction: 0.75), value: player.isPlaying)
                .gesture(DragGesture(minimumDistance: 25).onChanged { v in
                    if v.translation.height > abs(v.translation.width) { dragY = v.translation.height }
                }.onEnded { v in
                    if abs(v.translation.width) > abs(v.translation.height) {
                        if v.translation.width < -60 { player.next() } else if v.translation.width > 60 { player.previous() }
                    } else if v.translation.height > 140 || v.predictedEndTranslation.height > 400 { dismiss() }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { dragY = 0 }
                })
                .id(t.id)
                .transition(.opacity)
                .frame(width: side, height: side)
            Spacer(minLength: 24)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.title).font(.app(size: 22, weight: .bold)).lineLimit(1)
                    Button { router.open(.artist(t.artist)) } label: {
                        Text(t.artist).font(.app(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                }
                Spacer()
                Button { library.toggleFavorite(t) } label: {
                    Image(systemName: library.isFavorite(t) ? "checkmark.circle.fill" : "plus.circle")
                        .font(.system(size: 26))
                        .foregroundStyle(library.isFavorite(t) ? Theme.accent : .white)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("player-like")
            }
            Scrubber().padding(.top, 18)
            controls.padding(.top, 6)
            HStack {
                Image(systemName: "hifispeaker").font(.system(size: 17)).foregroundStyle(.white.opacity(0.7))
                if player.sleepTimerActive {
                    Menu { SleepTimerItems() } label: { SleepTimerBadge() }
                        .padding(.leading, 20)
                        .accessibilityIdentifier("sleep-badge")
                }
                Spacer()
                ShareLink(item: "\(t.title) — \(t.artist)") {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 19))
                }
                .padding(.trailing, 22)
                Button { showQueue = true } label: {
                    Image(systemName: "list.bullet").font(.system(size: 19))
                }
                .accessibilityIdentifier("open-queue")
            }
            .padding(.top, 14)
            // Hint that there is more below (lyrics, artist), like Spotify's peek.
            Image(systemName: "chevron.compact.down").font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white.opacity(lyrics == nil ? 0.25 : 0.6))
                .padding(.top, 6)
                .padding(.bottom, 4)
        }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "chevron.down").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 36) }
                .accessibilityIdentifier("close-player")
            Spacer()
            VStack(spacing: 2) {
                Text("EN LECTURE DEPUIS").font(.app(size: 10.5, weight: .medium)).tracking(1).foregroundStyle(.white.opacity(0.7))
                Text(player.contextName).font(.app(size: 13, weight: .bold)).lineLimit(1)
            }
            Spacer()
            if let t = player.current {
                Menu {
                    TrackMenuItems(track: t, addTo: $addTo, inPlayer: true)
                    Divider()
                    Menu { SleepTimerItems() } label: { Label("Minuteur de sommeil", systemImage: "moon") }
                } label: { Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 36) }
                .accessibilityIdentifier("player-menu")
            }
        }
        .padding(.top, 6)
    }

    private var controls: some View {
        HStack {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle").font(.system(size: 21))
                    .foregroundStyle(player.shuffle ? Theme.accent : .white)
                    .overlay(alignment: .bottom) { if player.shuffle { Circle().fill(Theme.accent).frame(width: 4, height: 4).offset(y: 10) } }
            }
            .accessibilityIdentifier("shuffle")
            Spacer()
            Button { player.previous() } label: { Image(systemName: "backward.end.fill").font(.system(size: 30)) }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("previous")
            Spacer()
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold)).foregroundStyle(.black)
                    .offset(x: player.isPlaying ? 0 : 2)
                    .frame(width: 68, height: 68).background(.white, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("player-play")
            Spacer()
            Button { player.next() } label: { Image(systemName: "forward.end.fill").font(.system(size: 30)) }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("next")
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat").font(.system(size: 21))
                    .foregroundStyle(player.repeatMode == .off ? .white : Theme.accent)
                    .overlay(alignment: .bottom) { if player.repeatMode != .off { Circle().fill(Theme.accent).frame(width: 4, height: 4).offset(y: 10) } }
            }
            .accessibilityIdentifier("repeat")
        }
    }
}

struct Scrubber: View {
    @Environment(Player.self) private var player
    @State private var dragging = false
    @State private var value: Double = 0

    var body: some View {
        let shown = dragging ? value : player.currentTime
        let dur = max(player.duration, 0.01)
        VStack(spacing: 6) {
            GeometryReader { g in
                let x = g.size.width * CGFloat(min(1, shown / dur))
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25)).frame(height: dragging ? 6 : 4)
                    Capsule().fill(dragging ? Theme.accent : .white).frame(width: x, height: dragging ? 6 : 4)
                    Circle().fill(.white).frame(width: dragging ? 16 : 12, height: dragging ? 16 : 12).offset(x: x - (dragging ? 8 : 6))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    if !dragging { dragging = true; player.isScrubbing = true }
                    value = Double(min(max(0, v.location.x / g.size.width), 1)) * dur
                }.onEnded { _ in
                    player.seek(to: value)
                    player.isScrubbing = false
                    dragging = false
                })
                .animation(.easeOut(duration: 0.15), value: dragging)
            }
            .frame(height: 20)
            HStack {
                Text(shown.clock)
                Spacer()
                Text("-" + max(0, dur - shown).clock)
            }
            .font(.app(size: 11.5, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
        }
        .accessibilityIdentifier("scrubber")
    }
}

struct QueueView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let t = player.current {
                    Section {
                        TrackRowContent(track: t, showArt: true, highlight: true)
                    } header: { sectionTitle("En cours de lecture") }
                }
                if !player.upNext.isEmpty {
                    Section {
                        ForEach(Array(player.upNext.enumerated()), id: \.offset) { i, t in
                            TrackRowContent(track: t, showArt: true)
                                .contentShape(Rectangle())
                                .onTapGesture { player.jump(toUpNext: i) }
                        }
                        .onDelete { player.removeFromUpNext(at: $0) }
                        .onMove { player.moveUpNext(from: $0, to: $1) }
                    } header: { sectionTitle(player.manualCount > 0 ? "À suivre" : "Suivant dans : \(player.contextName)") }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("File d'attente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() }.bold() } }
        }
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s).font(.app(size: 17, weight: .bold)).foregroundStyle(.white).textCase(nil)
    }
}


/// Choices of the sleep timer, as on Spotify.
struct SleepTimerItems: View {
    @Environment(Player.self) private var player
    var body: some View {
        ForEach([5, 10, 15, 30, 45, 60], id: \.self) { m in
            Button(m == 60 ? "1 heure" : "\(m) minutes") { player.setSleepTimer(minutes: m) }
        }
        Button("Fin du titre") { player.setSleepAtTrackEnd() }
        if player.sleepTimerActive {
            Button("Désactiver le minuteur", role: .destructive) { player.cancelSleepTimer() }
        }
    }
}

/// Moon and time left, shown under the controls while the timer runs.
struct SleepTimerBadge: View {
    @Environment(Player.self) private var player
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 5) {
                Image(systemName: "moon.fill").font(.system(size: 15))
                if let d = player.sleepDeadline {
                    Text(max(0, d.timeIntervalSince(ctx.date)).clock).font(.app(size: 13, weight: .bold).monospacedDigit())
                } else {
                    Text("Fin du titre").font(.app(size: 13, weight: .bold))
                }
            }
            .foregroundStyle(Theme.accent)
        }
    }
}
