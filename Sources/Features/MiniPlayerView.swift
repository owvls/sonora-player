import SwiftUI

/// 56pt bar, 8pt in from each edge, radius 8, filled with the cover's tint at
/// lightness 0.25. 40pt art 8pt from the corner, 2pt progress hairline along
/// the bottom inset 8pt. Swipe sideways to skip, tap or swipe up to open.
struct MiniPlayerView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @State private var dragX: CGFloat = 0
    /// Past the skip / open threshold right now (the bar ticks a light haptic
    /// each time a drag crosses it, as NowPlaying_BarImpl does).
    @State private var armed = false

    private var fraction: Double {
        guard player.duration > 0 else { return 0 }
        return min(max(player.progress / player.duration, 0), 1)
    }

    var body: some View {
        if let track = player.current {
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    ArtworkView(track: track)
                        .frame(width: Tokens.Space.miniArt, height: Tokens.Space.miniArt)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .typeScale(.bodySmallBold)
                            .foregroundStyle(Tokens.textBase)
                        HStack(spacing: 0) {
                            Text(track.artist).foregroundStyle(Tokens.textOnTint)
                            if track.isLossless {
                                Text(" • ").foregroundStyle(Tokens.textOnTint)
                                Text("Lossless").foregroundStyle(Tokens.essentialAccent)
                            }
                        }
                        .typeScale(.bodySmall)
                    }
                    .lineLimit(1)
                    .padding(.leading, 9)
                    .offset(x: dragX)
                    .opacity(1.0 - Double(min(abs(dragX) / 160, 0.6)))

                    Spacer(minLength: 8)

                    LikeButton(track: track, size: 22)

                    Button {
                        player.togglePlayPause()
                    } label: {
                        Glyph(player.isPlaying ? .pause : .play, size: 22)
                            .foregroundStyle(Tokens.textBase)
                            .frame(width: 44, height: 44)
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                            .id(player.isPlaying)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, 8)
                .padding(.trailing, 4)
                .frame(height: Tokens.Space.miniHeight)

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(fraction))
                    }
                }
                .frame(height: 2)
                .padding(.horizontal, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.mini, style: .continuous)
                    .fill(track.tint.mini)
            )
            .animation(.easeInOut(duration: 0.35), value: track.tint)
            .contentShape(Rectangle())
            .onTapGesture { router.openNowPlaying() }
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { v in
                        let dx = v.translation.width, dy = v.translation.height
                        if abs(dx) > abs(dy) {
                            dragX = dx
                        }
                        let past = abs(dx) > abs(dy) ? abs(dx) > 70 : dy < -30
                        if past != armed {
                            armed = past
                            Haptics.impact(.light)
                        }
                    }
                    .onEnded { v in
                        let dx = v.translation.width, dy = v.translation.height
                        if abs(dx) > abs(dy) {
                            if dx < -70 { Haptics.impact(.medium); player.next() }
                            else if dx > 70 { Haptics.impact(.medium); player.previous(force: true) }
                        } else if dy < -30 {
                            router.openNowPlaying()
                        }
                        armed = false
                        withAnimation(Tokens.Motion.snap) { dragX = 0 }
                    }
            )
        }
    }
}
