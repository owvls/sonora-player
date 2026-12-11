import SwiftUI
import UIKit

// MARK: - Buttons

/// Buttons: pressed, they snap to a 0.95 scale with no animation and no fade.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(nil, value: configuration.isPressed)
    }
}

/// Now-playing controls: 0.9 scale inside a UIView animation of
/// Duration.default (0.1 s, default ease-in-out curve).
struct PlayerPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeInOut(duration: Tokens.Motion.durationDefault), value: configuration.isPressed)
    }
}

/// Rows, tiles and cards: pressed, they scale to (w-8)/w by (h-8)/h
/// -- an inset of exactly 4pt on every side whatever the size -- on the
/// productiveShortest2 spring.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowPressBody(configuration: configuration)
    }

    private struct RowPressBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var size: CGSize = .zero

        var body: some View {
            let sx = size.width > 8 ? (size.width - 8) / size.width : 1
            let sy = size.height > 8 ? (size.height - 8) / size.height : 1
            configuration.label
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .scaleEffect(x: configuration.isPressed ? sx : 1, y: configuration.isPressed ? sy : 1)
                .animation(Tokens.Motion.productiveShortest2, value: configuration.isPressed)
        }
    }
}

/// A fresh UIImpactFeedbackGenerator per event.
enum Haptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

/// Chips are a flat dark fill with a faint lit edge along the top
/// (#616161 at the top rim fading to #2A2A2A).
struct GlassCapsule: View {
    var fill: Color = Tokens.backgroundChip
    var body: some View {
        Capsule()
            .fill(fill)
            .overlay(
                Capsule().strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1)
            )
    }
}

/// Chip: on highlight the fill swaps to its colour state's `press` value
/// (no scale).
struct Chip: View {
    let title: String
    var selected = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .typeScale(.bodySmall)
                .foregroundStyle(selected ? Color.black : Tokens.textBase)
                .padding(.horizontal, 14)
                .frame(height: Tokens.Space.chipHeight)
        }
        .buttonStyle(ChipPressStyle(selected: selected))
    }
}

struct ChipPressStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background {
            if selected {
                Capsule().fill(configuration.isPressed ? Tokens.accentPress : Tokens.essentialAccent)
            } else {
                GlassCapsule(fill: configuration.isPressed ? Tokens.tintedPress : Tokens.backgroundChip)
            }
        }
    }
}

/// Icon + label capsule (the Add / Edit row on a playlist page).
struct Pill: View {
    let title: String
    let icon: Glyph.Icon
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Glyph(icon, size: 15)
                Text(title).typeScale(.bodySmallBold)
            }
            .foregroundStyle(Tokens.textBase)
            .padding(.horizontal, 16)
            .frame(height: Tokens.Space.chipHeight)
            .background(Capsule().fill(Tokens.backgroundElevated))
        }
        .buttonStyle(PressableStyle())
    }
}

struct OutlinePill: View {
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .typeScale(.bodySmallBold)
                .foregroundStyle(Tokens.textBase)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }
}

struct AccentPlayButton: View {
    var size: CGFloat = Tokens.Space.playButton
    var playing: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Glyph(playing ? .pause : .play, size: size * 0.42)
                .foregroundStyle(.black)
                .offset(x: playing ? 0 : size * 0.03)
                .frame(width: size, height: size)
                .background(Circle().fill(Tokens.essentialAccent))
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                .id(playing)
        }
        .buttonStyle(PressableStyle(scale: 0.94))
    }
}

/// "+" in a circle, or a filled accent check once liked.
struct LikeButton: View {
    @EnvironmentObject private var library: MusicLibrary
    let track: Track
    var size: CGFloat = 22
    @State private var pulse = false

    var body: some View {
        Button {
            library.toggleLike(track.id)
            pulse.toggle()
        } label: {
            Group {
                if library.isLiked(track.id) {
                    Glyph(.heartActive, size: size)
                        .foregroundStyle(Tokens.essentialAccent)
                } else {
                    Glyph(.heart, size: size)
                        .foregroundStyle(Tokens.textBase)
                }
            }
            .scaleEffect(pulse ? 1.12 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: pulse)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Accent bars beside whatever is currently playing.
struct PlayingIndicator: View {
    var playing: Bool
    var size: CGFloat = 14
    var body: some View {
        Glyph(.chartBar, size: size)
            .foregroundStyle(Tokens.essentialAccent)
            .opacity(playing ? 1.0 : 0.55)
            .animation(playing ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default, value: playing)
    }
}

struct Avatar: View {
    @AppStorage("profileName") private var name = "Me"
    var size: CGFloat = Tokens.Space.avatar
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(AppFont.ui(size * 0.5, bold: true))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(Circle().fill(Tokens.avatar))
    }
}

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .typeScale(.titleSmall)
            .foregroundStyle(Tokens.textBase)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Space.gutter)
    }
}

// MARK: - Artwork

/// Cover art for one track. Fills whatever frame it's given and loads the
/// thumbnail off the main thread.
struct ArtworkView: View {
    let track: Track?
    var cornerRadius: CGFloat = Tokens.Radius.art
    var circle = false
    @State private var image: UIImage?

    init(track: Track?, cornerRadius: CGFloat = Tokens.Radius.art, circle: Bool = false) {
        self.track = track
        self.cornerRadius = cornerRadius
        self.circle = circle
        _image = State(initialValue: track.flatMap { ArtworkStore.shared.cached($0.id) })
    }

    var body: some View {
        Rectangle()
            .fill(Tokens.backgroundPlaceholder)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    GeometryReader { g in
                        Glyph(circle ? .artist : .playlist, size: max(g.size.width * 0.36, 8))
                            .foregroundStyle(Tokens.textSubdued)
                            .frame(width: g.size.width, height: g.size.height)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: circle ? 10_000 : cornerRadius, style: .continuous))
            .task(id: track?.id) {
                guard let track, track.hasArtwork else { image = nil; return }
                image = await ArtworkStore.shared.load(track.id)
            }
    }
}

/// A stored picture (custom playlist cover) by ArtworkStore id.
struct CoverImage: View {
    let id: String
    var cornerRadius: CGFloat = Tokens.Radius.art
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(Tokens.backgroundPlaceholder)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: id) { image = await ArtworkStore.shared.load(id) }
    }
}

struct LikedArt: View {
    var cornerRadius: CGFloat = Tokens.Radius.art
    var body: some View {
        Rectangle()
            .fill(Tokens.liked)
            .overlay {
                GeometryReader { g in
                    Glyph(.heartActive, size: g.size.width * 0.32)
                        .foregroundStyle(.white)
                        .frame(width: g.size.width, height: g.size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// A collection's cover: Liked gradient, a round artist photo, a single album
/// cover, or the 2x2 mosaic a playlist gets from its first four albums.
struct CollectionArt: View {
    @EnvironmentObject private var library: MusicLibrary
    let item: LibraryItem
    var cornerRadius: CGFloat = Tokens.Radius.art

    var body: some View {
        switch item {
        case .liked:
            LikedArt(cornerRadius: cornerRadius)
        case .artist:
            ArtworkView(track: library.coverTracks(item).first, circle: true)
        case .playlist(let id) where library.playlist(id)?.coverID != nil:
            CoverImage(id: library.playlist(id)?.coverID ?? "", cornerRadius: cornerRadius)
        default:
            let covers = library.coverTracks(item)
            if covers.count >= 4, case .playlist = item {
                Rectangle()
                    .fill(Tokens.backgroundPlaceholder)
                    .overlay {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                ArtworkView(track: covers[0], cornerRadius: 0)
                                ArtworkView(track: covers[1], cornerRadius: 0)
                            }
                            HStack(spacing: 0) {
                                ArtworkView(track: covers[2], cornerRadius: 0)
                                ArtworkView(track: covers[3], cornerRadius: 0)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                ArtworkView(track: covers.first, cornerRadius: cornerRadius)
            }
        }
    }
}

// MARK: - Layout helpers

private struct ChromeInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// Height of the mini player + tab bar, so scroll content can clear it.
    var chromeInset: CGFloat {
        get { self[ChromeInsetKey.self] }
        set { self[ChromeInsetKey.self] = newValue }
    }
}

// Hiding the navigation bar also kills the edge swipe-back gesture in UIKit;
// put it back so every pushed page can be swiped back.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

func clock(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t)
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}

func totalLength(_ tracks: [Track]) -> String {
    let s = Int(tracks.reduce(0) { $0 + $1.duration })
    let h = s / 3600, m = (s % 3600) / 60
    if h > 0 { return "\(h)h \(m)m" }
    return "\(m) min \(s % 60) sec"
}
