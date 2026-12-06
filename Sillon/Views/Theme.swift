import SwiftUI

extension Font {
    /// Interface font: Figtree (SIL Open Font License), a free geometric sans close to Spotify's look.
    static func app(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Figtree", size: size).weight(weight)
    }
}

enum Theme {
    static let accent = Color(red: 0.98, green: 0.66, blue: 0.20)      // ambre "Sillon"
    static let background = Color(red: 0.07, green: 0.07, blue: 0.07)
    static let elevated = Color(red: 0.13, green: 0.13, blue: 0.13)
    static let elevated2 = Color(red: 0.17, green: 0.17, blue: 0.17)
    static let secondary = Color(white: 0.70)
    static let tertiary = Color(white: 0.48)
    /// Lyrics background: the cover colour as a muted tone that carries white and black text.
    static func lyricsColor(_ tint: Color) -> Color {
        let ui = UIColor(tint)
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        // Measured on Spotify: a muted, fairly light tone (about 45 % saturation, 68 % brightness).
        if sat < 0.12 { return Color(white: 0.38) }
        return Color(hue: h, saturation: min(max(sat, 0.38), 0.55), brightness: min(max(b, 0.58), 0.70))
    }
    static let likedTint = Color(red: 0.32, green: 0.22, blue: 0.78)

    static let tilePalette: [Color] = [
        Color(red: 0.86, green: 0.16, blue: 0.48), Color(red: 0.15, green: 0.40, blue: 0.86),
        Color(red: 0.52, green: 0.23, blue: 0.86), Color(red: 0.90, green: 0.40, blue: 0.13),
        Color(red: 0.10, green: 0.55, blue: 0.48), Color(red: 0.73, green: 0.18, blue: 0.20),
        Color(red: 0.30, green: 0.47, blue: 0.20), Color(red: 0.55, green: 0.35, blue: 0.25),
    ]
    /// Same value on every launch (unlike hashValue), for stable colours and mix order.
    static func stableHash(_ s: String) -> Int { abs(s.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }) }
    static func tileColor(_ s: String) -> Color { tilePalette[stableHash(s) % tilePalette.count] }
}

/// Cover image with a soft placeholder; loads off the main thread.
struct Artwork: View {
    let key: String?
    var seed: String = ""
    var cornerRadius: CGFloat = 4
    var symbol = "music.note"
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(Theme.elevated2)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.tileColor(seed).opacity(0.55), Theme.elevated2],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: symbol).font(.system(size: 22, weight: .regular)).foregroundStyle(Theme.tertiary)
                            .imageScale(.large)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            // Clipping hides the overflow of a filled image but not its touch area: limit it too.
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: key) {
                guard let key else { image = nil; return }
                if let c = ArtworkStore.shared.cached(key) { image = c; return }
                let i = await ArtworkStore.shared.load(key)
                withAnimation(.easeOut(duration: 0.2)) { image = i }
            }
    }
}

/// Gradient square used for "Titres likés".
struct LikedArtwork: View {
    var cornerRadius: CGFloat = 4
    var body: some View {
        LinearGradient(colors: [Color(red: 0.27, green: 0.15, blue: 0.74), Color(red: 0.55, green: 0.68, blue: 0.86)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { GeometryReader { g in Image(systemName: "heart.fill").font(.system(size: g.size.width * 0.34)).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity) } }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Mosaic of up to four covers for playlists.
struct PlaylistArtwork: View {
    let keys: [String?]
    let seed: String
    var cornerRadius: CGFloat = 4
    var body: some View {
        let ks = Array(Set(keys.compactMap { $0 })).sorted().prefix(4)
        Group {
            if ks.count >= 4 {
                GeometryReader { g in
                    let s = g.size.width / 2
                    VStack(spacing: 0) {
                        HStack(spacing: 0) { Artwork(key: ks[0], cornerRadius: 0).frame(width: s, height: s); Artwork(key: ks[1], cornerRadius: 0).frame(width: s, height: s) }
                        HStack(spacing: 0) { Artwork(key: ks[2], cornerRadius: 0).frame(width: s, height: s); Artwork(key: ks[3], cornerRadius: 0).frame(width: s, height: s) }
                    }
                }
            } else {
                Artwork(key: ks.first, seed: seed, cornerRadius: 0, symbol: "music.note.list")
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct PlayCircleButton: View {
    var size: CGFloat = 54
    var isPlaying: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.40, weight: .bold))
                .foregroundStyle(.black)
                .offset(x: isPlaying ? 0 : size * 0.03)
                .frame(width: size, height: size)
                .background(Theme.accent, in: Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScale())
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Animated bars shown next to the song that is playing.
struct EqualizerBars: View {
    var animating: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !animating)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<3, id: \.self) { i in
                    let h = animating ? 0.35 + 0.65 * abs(sin(t * (3.1 + Double(i) * 1.7) + Double(i))) : 0.35
                    Capsule().fill(Theme.accent).frame(width: 2.5, height: 12 * h)
                }
            }
            .frame(width: 13, height: 12, alignment: .bottom)
        }
    }
}
