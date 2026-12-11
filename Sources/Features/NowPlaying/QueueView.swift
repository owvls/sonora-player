import SwiftUI

/// The queue sheet: what's playing, then everything up next. Long-press a
/// row to drag it, swipe left to remove. Edit switches to selection mode
/// with Move up / Remove. Shuffle / Repeat / Timer tiles along the bottom.
struct QueueView: View {
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var selected: Set<Int> = []
    @State private var timerOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.top, 28)
                .padding(.bottom, 12)

            if let cur = player.current {
                currentRow(cur)
                    .padding(.horizontal, Tokens.Space.gutter)
                    .padding(.bottom, 4)
            }

            List {
                ForEach(Array(player.upcoming.enumerated()), id: \.offset) { i, t in
                    row(t, index: i)
                        .listRowInsets(EdgeInsets(top: 0, leading: Tokens.Space.gutter,
                                                  bottom: 0, trailing: Tokens.Space.gutter))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .onMove { from, to in
                    player.moveUpcoming(from: from, to: to)
                    selected = []
                }
                .onDelete { offsets in
                    player.removeUpcoming(at: offsets)
                    selected = []
                }
                Color.clear.frame(height: 120)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
        }
        .overlay(alignment: .bottom) { bottomBar }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet + 16)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $timerOpen) { SleepTimerSheet() }
        .animation(Tokens.Motion.productiveShort2, value: editing)
        .animation(Tokens.Motion.productiveShortest2, value: selected)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            if editing {
                HStack(spacing: 6) {
                    Text("Edit Queue").typeScale(.titleMedium).foregroundStyle(Tokens.textBase)
                    if !selected.isEmpty {
                        Text("(\(selected.count))").typeScale(.bodyMediumBold).foregroundStyle(Tokens.essentialAccent)
                    }
                }
                Spacer()
                Button {
                    editing = false
                    selected = []
                } label: {
                    Glyph(.x, size: 20)
                        .foregroundStyle(Tokens.textBase)
                        .frame(width: 44, height: 36)
                }
                .buttonStyle(PressableStyle())
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Queue").typeScale(.titleMedium).foregroundStyle(Tokens.textBase)
                    if !player.context.name.isEmpty {
                        Text("Playing \(player.context.name)")
                            .typeScale(.bodyMedium).foregroundStyle(Tokens.textSubdued).lineLimit(1)
                    }
                }
                Spacer()
                Button {
                    Haptics.impact(.light)        // QueueCell.setEditing fires a light impact
                    editing = true
                } label: {
                    Text("Edit")
                        .typeScale(.bodyMediumBold)
                        .foregroundStyle(Tokens.textBase)
                        .padding(.horizontal, 20)
                        .frame(height: 40)
                        .background(Capsule().fill(Tokens.tintedHighlight))
                }
                .buttonStyle(PressableStyle())
                .disabled(player.upcoming.isEmpty)
            }
        }
    }

    // MARK: Rows

    private func currentRow(_ t: Track) -> some View {
        HStack(spacing: Tokens.Space.rowTextGap) {
            ArtworkView(track: t).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    PlayingIndicator(playing: player.isPlaying, size: 12)
                    Text(t.title).typeScale(.bodyMedium).foregroundStyle(Tokens.essentialAccent)
                }
                Text(t.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Button { player.togglePlayPause() } label: {
                Glyph(player.isPlaying ? .pause : .play, size: 14)
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white))
            }
            .buttonStyle(PlayerPressStyle())
        }
        .frame(height: 64)
    }

    private func row(_ t: Track, index i: Int) -> some View {
        HStack(spacing: Tokens.Space.rowTextGap) {
            if editing {
                Button {
                    if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
                } label: {
                    ZStack {
                        if selected.contains(i) {
                            Circle().fill(Tokens.essentialAccent)
                            Glyph(.check, size: 11).foregroundStyle(.black)
                        } else {
                            Circle().strokeBorder(Tokens.textSubdued, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            ArtworkView(track: t).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(t.title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                HStack(spacing: 4) {
                    if player.smartPicks.contains(t.id) {
                        Glyph(.smartShuffle, size: 11).foregroundStyle(Tokens.essentialAccent)
                    }
                    Text(t.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Glyph(.menu, size: 18)
                .foregroundStyle(Tokens.textBase)
        }
        .frame(height: 64)
        .contentShape(Rectangle())
        .onTapGesture {
            if editing {
                if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
            } else if i < player.userQueue.count {
                // Skip ahead through the queued songs.
                for _ in 0...i { player.next() }
            } else {
                player.jump(toContextTrack: t)
            }
        }
    }

    // MARK: Bottom

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 12) {
            if editing {
                HStack(spacing: 12) {
                    if !selected.isEmpty {
                        Button { selected = [] } label: {
                            Glyph(.x, size: 16)
                                .foregroundStyle(Tokens.textBase)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Tokens.tintedHighlight))
                        }
                        .buttonStyle(PressableStyle())
                        .transition(.scale.combined(with: .opacity))
                    }
                    pill("Move up") {
                        player.moveUpcomingToTop(IndexSet(selected))
                        selected = []
                    }
                    pill("Remove") {
                        player.removeUpcoming(at: IndexSet(selected))
                        selected = []
                    }
                    Spacer()
                }
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.bottom, 28)
            } else {
                if player.isShuffled {
                    Button { player.reshuffle(); Haptics.impact(.light) } label: {
                        Text("Reshuffle")
                            .typeScale(.bodyMediumBold)
                            .foregroundStyle(Tokens.textBase)
                            .padding(.horizontal, 20)
                            .frame(height: 40)
                            .background(Capsule().fill(Tokens.elevatedHighlight))
                            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                    }
                    .buttonStyle(PressableStyle())
                }
                HStack(spacing: 8) {
                    tile(player.shuffleMode == .smart ? .smartShuffle : .shuffle,
                         player.shuffleMode == .smart ? "Smart Shuffle" : "Shuffle",
                         on: player.isShuffled) { player.toggleShuffle() }
                    tile(player.repeatMode == .one ? .repeatOnce : .repeatIcon, "Repeat",
                         on: player.repeatMode != .off) { player.cycleRepeat() }
                    tile(.stopwatch, "Timer", on: player.sleepEnd != nil || player.sleepAtTrackEnd) { timerOpen = true }
                }
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.bottom, 24)
                .background(
                    LinearGradient(colors: [Tokens.backgroundElevated.opacity(0), Tokens.backgroundElevated],
                                   startPoint: .top, endPoint: .center)
                        .padding(.top, -24)
                )
            }
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .typeScale(.bodyMediumBold)
                .foregroundStyle(selected.isEmpty ? Tokens.textSubdued.opacity(0.6) : Tokens.textBase)
                .padding(.horizontal, 20)
                .frame(height: 40)
                .background(Capsule().fill(Tokens.tintedHighlight))
        }
        .buttonStyle(PressableStyle())
        .disabled(selected.isEmpty)
    }

    private func tile(_ icon: Glyph.Icon, _ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Glyph(icon, size: 22)
                Text(title).typeScale(.bodySmall)
            }
            .foregroundStyle(on ? Tokens.essentialAccent : Tokens.textBase)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(RoundedRectangle(cornerRadius: Tokens.Layout.Corner.larger2).fill(Tokens.tintedHighlight))
        }
        .buttonStyle(PressableStyle())
    }
}
