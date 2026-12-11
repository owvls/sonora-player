import SwiftUI

/// Hosts the player over everything else. It slides up from below with rounded
/// top corners and the home screen left in place behind it.
struct NowPlayingSheet: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var player: PlayerEngine

    var body: some View {
        GeometryReader { outer in
            let insets = outer.safeAreaInsets
            let fullHeight = outer.size.height + insets.top + insets.bottom
            if player.current != nil {
                NowPlayingView(insets: insets, screenHeight: fullHeight)
                    .frame(width: outer.size.width, height: fullHeight)
                    .offset(y: router.nowPlayingOpen ? 0 : fullHeight + 24)
                    .allowsHitTesting(router.nowPlayingOpen)
                    .ignoresSafeArea()
            }
        }
    }
}

struct NowPlayingView: View {
    let insets: EdgeInsets
    let screenHeight: CGFloat

    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router
    @State private var scrollY: CGFloat = 0

    var body: some View {
        if let track = player.current {
            ZStack(alignment: .top) {
                // Behind the content: clear above it (so a pull-down shows the
                // page underneath), base colour everywhere else.
                VStack(spacing: 0) {
                    Color.clear.frame(height: max(-scrollY, 0) + 40)
                    Tokens.backgroundBase
                }
                .allowsHitTesting(false)

                ScrollView {
                    VStack(spacing: 0) {
                        firstPage(track)
                            .frame(height: screenHeight)
                        NowPlayingCards(track: track)
                            .padding(.horizontal, Tokens.Space.gutter)
                            .padding(.bottom, insets.bottom + 40)
                    }
                    .background(alignment: .top) {
                        UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16, style: .continuous)
                            .fill(LinearGradient(stops: track.tint.nowPlayingStops,
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: screenHeight * 1.35)
                            .overlay(alignment: .bottom) {
                                LinearGradient(colors: [.clear, Tokens.backgroundBase],
                                               startPoint: .top, endPoint: .bottom)
                                    .frame(height: screenHeight * 0.3)
                            }
                    }
                }
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: CGFloat.self) { g in
                    g.contentOffset.y + g.contentInsets.top
                } action: { _, y in
                    scrollY = y
                }
                .onScrollPhaseChange { old, new, ctx in
                    // Pulled down from the top and let go: dismiss.
                    guard old == .interacting, new != .interacting else { return }
                    let y = ctx.geometry.contentOffset.y + ctx.geometry.contentInsets.top
                    let vy = ctx.velocity?.dy ?? 0
                    if y < -90 || (y < -24 && vy < -700) {
                        router.closeNowPlaying()
                    }
                }

                if scrollY > screenHeight * 0.72 {
                    compactHeader(track)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(Tokens.Motion.fade, value: scrollY > screenHeight * 0.72)
            .animation(.easeInOut(duration: 0.4), value: track.tint)
        }
    }

    // MARK: First screen

    private func firstPage(_ t: Track) -> some View {
        let inset = Tokens.Space.nowPlayingInset
        return VStack(spacing: 0) {
            header
                .padding(.top, insets.top)
                .frame(height: insets.top + 48)

            Spacer(minLength: 12)

            ArtworkView(track: t, cornerRadius: Tokens.Radius.art)
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.35), radius: 22, y: 12)
                .padding(.horizontal, inset)

            Spacer(minLength: 20)

            titleRow(t).padding(.horizontal, inset)

            Scrubber(progress: player.progress, duration: player.duration) { player.seek(to: $0) }
                .padding(.horizontal, inset)
                .padding(.top, 18)

            transport.padding(.horizontal, inset).padding(.top, 10)

            bottomRow(t).padding(.horizontal, inset).padding(.top, 18)
        }
        .padding(.bottom, insets.bottom + 30)
    }

    private var header: some View {
        HStack {
            Button { router.closeNowPlaying() } label: {
                Glyph(.chevronDown, size: 20)
                    .frame(width: 44, height: 44, alignment: .leading)
            }
            Spacer()
            Text(player.context.name.isEmpty ? (player.current?.album ?? "") : player.context.name)
                .typeScale(.bodySmallBold)
                .lineLimit(1)
            Spacer()
            Button {
                if let t = player.current {
                    router.trackMenu = TrackMenuRequest(track: t)
                }
            } label: {
                Glyph(.more, size: 18)
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
        }
        .foregroundStyle(Tokens.textBase)
        .buttonStyle(.plain)
        .padding(.horizontal, Tokens.Space.nowPlayingInset)
    }

    private func titleRow(_ t: Track) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                // The title lives in an overlay so its full width can never
                // push the layout: a long title used to stretch the whole page
                // past the screen edges, zooming the art and shoving the
                // controls off-screen. It now runs under the edge and fades.
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .overlay(alignment: .leading) {
                        Text(t.title)
                            .typeScale(.titleMedium)
                            .foregroundStyle(Tokens.textBase)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .clipped()
                    .mask(
                        LinearGradient(stops: [.init(color: .black, location: 0.86),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .leading, endPoint: .trailing)
                    )
                Button {
                    router.reveal(.artist(t.primaryArtist))
                } label: {
                    Text(t.artist)
                        .typeScale(.bodyMedium)
                        .foregroundStyle(Tokens.textOnTint)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
            }
            LikeButton(track: t, size: 28)
        }
    }

    private var transport: some View {
        HStack(spacing: 0) {
            toggle(player.shuffleMode == .smart ? .smartShuffle : .shuffle, on: player.isShuffled) { player.toggleShuffle() }
            Spacer()
            Button { player.previous() } label: {
                Glyph(.skipBack, size: 30)
            }
            Spacer()
            Button { player.togglePlayPause() } label: {
                Glyph(player.isPlaying ? .pause : .play, size: 28)
                    .foregroundStyle(.black)
                    .offset(x: player.isPlaying ? 0 : 2)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Color.white))
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    .id(player.isPlaying)
            }
            .buttonStyle(PlayerPressStyle())
            Spacer()
            Button { player.next() } label: {
                Glyph(.skipForward, size: 30)
            }
            Spacer()
            toggle(player.repeatMode == .one ? .repeatOnce : .repeatIcon, on: player.repeatMode != .off) {
                player.cycleRepeat()
            }
        }
        .foregroundStyle(Tokens.textBase)
        .buttonStyle(PlayerPressStyle())
    }

    /// Shuffle / repeat turn the accent colour with a dot under them when on.
    private func toggle(_ icon: Glyph.Icon, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Glyph(icon, size: 22)
                Circle().fill(on ? Tokens.essentialAccent : .clear).frame(width: 4, height: 4)
            }
            .foregroundStyle(on ? Tokens.essentialAccent : Tokens.textBase)
            .frame(width: 28)
            .padding(.top, 7)
        }
    }

    private func bottomRow(_ t: Track) -> some View {
        HStack(spacing: 20) {
            HStack(spacing: 8) {
                Glyph(.devicesAlt, size: 17)
                Text(t.qualityLabel).typeScale(.marginal)
            }
            .foregroundStyle(t.isLossless ? Tokens.essentialAccent : Tokens.textBase)
            Spacer()
            ShareLink(item: t.url) {
                Glyph(.shareIos, size: 19)
            }
            Button { router.queueOpen = true } label: {
                Glyph(.queue, size: 19)
            }
        }
        .foregroundStyle(Tokens.textBase)
        .buttonStyle(.plain)
    }

    /// Pinned bar once the controls have scrolled away (tint at
    /// lightness ~0.24, 2pt progress line on its bottom edge).
    private func compactHeader(_ t: Track) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                    Text(t.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textOnTint)
                }
                .lineLimit(1)
                Spacer()
                LikeButton(track: t, size: 26)
                Button { player.togglePlayPause() } label: {
                    Glyph(player.isPlaying ? .pause : .play, size: 24)
                        .foregroundStyle(Tokens.textBase)
                        .frame(width: 44, height: 44)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                        .id(player.isPlaying)
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, Tokens.Space.gutter)
            .padding(.trailing, 8)
            .padding(.top, insets.top + 8)
            .padding(.bottom, 10)

            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.2))
                    Rectangle().fill(Color.white)
                        .frame(width: g.size.width * CGFloat(player.duration > 0 ? min(player.progress / player.duration, 1) : 0))
                }
            }
            .frame(height: 2)
        }
        .background(t.tint.compactHeader)
        .onTapGesture { }
    }
}

/// 4pt track, white fill on 25% white, 12pt thumb that grows while dragged;
/// elapsed on the left, time remaining (negative) on the right.
struct Scrubber: View {
    let progress: Double
    let duration: Double
    var onSeek: (Double) -> Void
    @State private var dragging: Double?

    var body: some View {
        let value = dragging ?? progress
        let frac = duration > 0 ? min(max(value / duration, 0), 1) : 0
        VStack(spacing: -2) {
            GeometryReader { g in
                let w = g.size.width
                let thumb: CGFloat = dragging == nil ? 12 : 16
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25)).frame(height: 4)
                    Capsule().fill(Color.white).frame(width: w * CGFloat(frac), height: 4)
                    Circle().fill(Color.white)
                        .frame(width: thumb, height: thumb)
                        .offset(x: w * CGFloat(frac) - thumb / 2)
                }
                .frame(height: 22)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            dragging = Double(min(max(v.location.x / w, 0), 1)) * duration
                        }
                        .onEnded { _ in
                            if let d = dragging { onSeek(d) }
                            dragging = nil
                        }
                )
                .animation(Tokens.Motion.press, value: dragging == nil)
            }
            .frame(height: 22)

            HStack {
                Text(clock(value))
                Spacer()
                Text("-" + clock(max(duration - value, 0)))
            }
            .typeScale(.marginal)
            .monospacedDigit()
            .foregroundStyle(Tokens.textOnTint)
        }
    }
}
