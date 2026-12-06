import AVFoundation
import MediaPlayer
import Observation
import UIKit

@MainActor
@Observable
final class Player {
    private(set) var queue: [Track] = []
    private(set) var index = 0
    private(set) var isPlaying = false
    private(set) var duration: TimeInterval = 0
    var currentTime: TimeInterval = 0
    private(set) var shuffle = false
    private(set) var repeatMode: RepeatMode = .off
    /// Name of what is playing ("Titres likés", an album…), shown in the full player.
    private(set) var contextName = ""
    /// Songs queued by hand ("Ajouter à la file") sit right after the current one.
    private(set) var manualCount = 0

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var upNext: [Track] { queue.indices.contains(index) ? Array(queue[(index + 1)...]) : [] }
    var isScrubbing = false
    /// Sleep timer: playback stops (with a short fade) at this time…
    private(set) var sleepDeadline: Date?
    /// …or when the current song ends.
    private(set) var sleepAtTrackEnd = false
    var sleepTimerActive: Bool { sleepDeadline != nil || sleepAtTrackEnd }
    /// Crossfade length in seconds (0 = off), set in Réglages.
    var crossfade: Double = UserDefaults.standard.double(forKey: "crossfade") {
        didSet { UserDefaults.standard.set(crossfade, forKey: "crossfade") }
    }
    /// True while the previous song fades out under the new one.
    private(set) var isCrossfading = false

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var original: [Track] = []
    @ObservationIgnored private weak var library: Library?
    @ObservationIgnored private var nowPlayingArtworkKey: String?
    /// Plays the end of the previous song during a crossfade.
    @ObservationIgnored private var tail: AVPlayer?
    @ObservationIgnored private var fadeTask: Task<Void, Never>?

    init(library: Library) {
        self.library = library
        player.automaticallyWaitsToMinimizeStalling = false
        configureSession()
        configureRemote()
        // Tests launch the app with "SillonMuted": playback runs as usual but makes no sound.
        if ProcessInfo.processInfo.arguments.contains(where: { $0.contains("SillonMuted") }) { player.isMuted = true }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.checkSleepTimer()
                self.checkCrossfade()
                guard !self.isScrubbing else { return }
                self.currentTime = t.seconds.isFinite ? t.seconds : 0
            }
        }
        NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] n in
            let ended = ObjectIdentifier(n.object as AnyObject)
            MainActor.assumeIsolated {
                guard let self, let item = self.player.currentItem, ObjectIdentifier(item) == ended else { return }
                self.itemEnded()
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveSession() }
        }
    }

    // MARK: Starting playback

    func play(_ tracks: [Track], startAt start: Track? = nil, context: String, shuffled: Bool = false) {
        endCrossfade()
        guard !tracks.isEmpty else { return }
        original = tracks
        contextName = context
        manualCount = 0
        shuffle = shuffled
        if shuffled {
            var rest = tracks.shuffled()
            if let s = start, let i = rest.firstIndex(of: s) { rest.swapAt(0, i) }
            queue = rest
            index = 0
        } else {
            queue = tracks
            index = start.flatMap { tracks.firstIndex(of: $0) } ?? 0
        }
        load(autoplay: true)
    }

    func playNext(_ t: Track) {
        guard current != nil else { play([t], context: t.title); return }
        queue.insert(t, at: index + 1)
        manualCount += 1
    }

    func addToQueue(_ t: Track) {
        guard current != nil else { play([t], context: t.title); return }
        queue.insert(t, at: index + 1 + manualCount)
        manualCount += 1
    }

    func jump(toUpNext offset: Int) {
        endCrossfade()
        let target = index + 1 + offset
        guard queue.indices.contains(target) else { return }
        manualCount = max(0, manualCount - (offset + 1))
        index = target
        load(autoplay: true)
    }

    func removeFromUpNext(at offsets: IndexSet) {
        let absolute = IndexSet(offsets.map { $0 + index + 1 })
        let manualRemoved = offsets.filter { $0 < manualCount }.count
        queue.remove(atOffsets: absolute)
        manualCount -= manualRemoved
    }

    func moveUpNext(from s: IndexSet, to d: Int) {
        var rest = upNext
        rest.move(fromOffsets: s, toOffset: d)
        queue.replaceSubrange((index + 1)..., with: rest)
    }

    // MARK: Sleep timer

    func setSleepTimer(minutes: Int) {
        sleepAtTrackEnd = false
        // Tests pass "SillonFastSleep" so that one minute lasts one second.
        let unit: TimeInterval = ProcessInfo.processInfo.arguments.contains { $0.contains("SillonFastSleep") } ? 1 : 60
        sleepDeadline = Date().addingTimeInterval(TimeInterval(minutes) * unit)
        player.volume = 1
    }

    func setSleepAtTrackEnd() {
        sleepDeadline = nil
        sleepAtTrackEnd = true
        player.volume = 1
    }

    func cancelSleepTimer() {
        sleepDeadline = nil
        sleepAtTrackEnd = false
        player.volume = 1
    }

    /// Called 4 times a second while playing: fades out over the last 8 seconds, then pauses.
    private func checkSleepTimer() {
        guard let d = sleepDeadline else { return }
        let left = d.timeIntervalSinceNow
        if left <= 0 {
            sleepDeadline = nil
            pause()
            player.volume = 1
        } else if left < 8 {
            player.volume = Float(left / 8)
        }
    }

    // MARK: Crossfade

    /// Starts the next song `crossfade` seconds before the end when it would follow anyway.
    private func checkCrossfade() {
        guard crossfade > 0, isPlaying, tail == nil, !isScrubbing, !sleepAtTrackEnd, repeatMode != .one,
              index + 1 < queue.count || repeatMode == .all,
              sleepDeadline.map({ $0.timeIntervalSinceNow > crossfade + 1 }) ?? true,
              let item = player.currentItem else { return }
        let dur = item.duration.seconds, t = player.currentTime().seconds
        guard dur.isFinite, t.isFinite, dur > crossfade * 2 + 1, t >= dur - crossfade else { return }
        startCrossfade(at: t)
    }

    /// A second player takes over the end of the song and fades out while the main
    /// player starts the next one and fades in. Lock screen, time and queue keep
    /// following the main player as usual.
    private func startCrossfade(at t: TimeInterval) {
        guard let cur = current else { return }
        let out = AVPlayer(playerItem: AVPlayerItem(url: cur.url))
        out.isMuted = player.isMuted
        out.volume = player.volume
        out.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        out.play()
        tail = out
        isCrossfading = true
        player.volume = 0
        advance()
        let length = crossfade
        fadeTask = Task { @MainActor [weak self] in
            let steps = max(1, Int(length * 20))
            for i in 1...steps {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, !Task.isCancelled else { return }
                let p = Float(i) / Float(steps)
                self.player.volume = p
                self.tail?.volume = 1 - p
            }
            self?.endCrossfade()
        }
    }

    private func endCrossfade() {
        fadeTask?.cancel()
        fadeTask = nil
        tail?.pause()
        tail = nil
        if isCrossfading { isCrossfading = false; player.volume = 1 }
    }

    // MARK: Transport

    func togglePlay() { isPlaying ? pause() : resume() }

    func resume() {
        guard current != nil else { return }
        if let d = sleepDeadline, d <= Date() { cancelSleepTimer() }
        if player.currentItem == nil { load(autoplay: true); return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        endCrossfade()
        player.pause()
        isPlaying = false
        updateNowPlaying()
        saveSession()
    }

    func next() {
        endCrossfade()
        advance()
    }

    private func advance() {
        guard !queue.isEmpty else { return }
        if manualCount > 0 { manualCount -= 1 }
        if index + 1 < queue.count {
            index += 1
        } else if repeatMode == .all {
            index = 0
        } else {
            index = 0
            load(autoplay: false)
            return
        }
        load(autoplay: true)
    }

    func previous() {
        endCrossfade()
        guard !queue.isEmpty else { return }
        if currentTime > 3 || index == 0 {
            seek(to: 0)
            if index == 0, repeatMode == .all, currentTime <= 3, queue.count > 1 { index = queue.count - 1; load(autoplay: isPlaying) }
            return
        }
        index -= 1
        load(autoplay: true)
    }

    func seek(to t: TimeInterval) {
        currentTime = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    func toggleShuffle() {
        guard let cur = current else { shuffle.toggle(); return }
        shuffle.toggle()
        let manual = Array(upNext.prefix(manualCount))
        if shuffle {
            let rest = original.filter { $0 != cur && !manual.contains($0) }.shuffled()
            queue = [cur] + manual + rest
        } else {
            let pos = original.firstIndex(of: cur) ?? 0
            let after = original.suffix(from: min(pos + 1, original.count)).filter { !manual.contains($0) }
            queue = [cur] + manual + after
        }
        index = 0
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off
    }

    // MARK: Internals

    private func itemEnded() {
        if sleepAtTrackEnd {
            // Stop here, ready to start the next song when the user comes back.
            sleepAtTrackEnd = false
            if index + 1 < queue.count { index += 1 } else { index = 0 }
            isPlaying = false
            load(autoplay: false)
            saveSession()
            return
        }
        if repeatMode == .one { seek(to: 0); player.play(); return }
        if index + 1 >= queue.count, repeatMode == .off {
            isPlaying = false
            index = 0
            load(autoplay: false)
            return
        }
        next()
    }

    private func load(autoplay: Bool) {
        guard let t = current else { return }
        let item = AVPlayerItem(url: t.url)
        player.replaceCurrentItem(with: item)
        currentTime = 0
        duration = t.duration
        if autoplay {
            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            isPlaying = true
            library?.markPlayed(t)
        } else {
            player.pause()
            isPlaying = false
        }
        updateNowPlaying()
        saveSession()
    }

    private func configureSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, policy: .longFormAudio)
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: s, queue: .main) { [weak self] n in
            let typeRaw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optsRaw = n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                guard let self, let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                if type == .began {
                    self.isPlaying = false
                } else if let optsRaw, AVAudioSession.InterruptionOptions(rawValue: optsRaw).contains(.shouldResume) {
                    self.resume()
                }
            }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: s, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                if let raw, AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable { self?.pause() }
            }
        }
    }

    private func configureRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlay(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.previous(); return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: e.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard let t = current else { center.nowPlayingInfo = nil; return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyAlbumTitle: t.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let key = t.artworkKey, let img = ArtworkStore.shared.image(for: key) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }

    // MARK: Session restore

    private struct Session: Codable { var ids: [String]; var original: [String]; var index: Int; var time: Double; var context: String; var shuffle: Bool; var repeatMode: RepeatMode }

    func saveSession() {
        let s = Session(ids: queue.map(\.id), original: original.map(\.id), index: index, time: currentTime,
                        context: contextName, shuffle: shuffle, repeatMode: repeatMode)
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: "session")
    }

    func restoreSession() {
        guard current == nil, let lib = library,
              let d = UserDefaults.standard.data(forKey: "session"),
              let s = try? JSONDecoder().decode(Session.self, from: d) else { return }
        let q = lib.tracks(s.ids)
        guard !q.isEmpty else { return }
        queue = q
        original = lib.tracks(s.original)
        index = min(s.index, q.count - 1)
        contextName = s.context
        shuffle = s.shuffle
        repeatMode = s.repeatMode
        load(autoplay: false)
        if s.time > 0 { seek(to: s.time) }
    }

    /// Drops songs whose files were removed from the phone and refreshes the others,
    /// so new tags or artwork from a rescan show up in the player.
    func prune(using lib: Library) {
        let cur = current
        queue = queue.compactMap { lib.track($0.id) }
        original = original.compactMap { lib.track($0.id) }
        if let cur, let i = queue.firstIndex(where: { $0.id == cur.id }) { index = i }
        else if current?.id != cur?.id { index = 0; if queue.isEmpty { player.replaceCurrentItem(with: nil); isPlaying = false } else { load(autoplay: false) } }
        updateNowPlaying()
    }
}
