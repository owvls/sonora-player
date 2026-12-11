import SwiftUI

/// List row: 48pt art (optional), 16pt title (accent while playing), 13pt grey
/// subtitle with the accent "on this phone" badge, ellipsis menu. 64pt pitch.
struct TrackRow: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    let track: Track
    var showArt = true
    var number: Int?
    var playlistID: UUID?
    /// Non-nil while the page is in Select mode: whether this row is picked.
    var selection: Bool? = nil
    var onTap: () -> Void

    var body: some View {
        let playing = player.current == track
        HStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: Tokens.Space.rowTextGap) {
                    if let on = selection {
                        ZStack {
                            if on {
                                Circle().fill(Tokens.essentialAccent)
                                Glyph(.check, size: 11).foregroundStyle(.black)
                            } else {
                                Circle().strokeBorder(Tokens.textSubdued, lineWidth: 1.5)
                            }
                        }
                        .frame(width: 22, height: 22)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    content(playing)
                }
            }
            .buttonStyle(RowPressStyle())
            if selection == nil { menuButton }
        }
        .frame(height: showArt ? Tokens.Space.listRow : 56)
        .padding(.leading, Tokens.Space.gutter)
        .padding(.trailing, 6)
    }

    private func content(_ playing: Bool) -> some View {
        HStack(spacing: Tokens.Space.rowTextGap) {
            if let number {
                Group {
                    if playing {
                        PlayingIndicator(playing: player.isPlaying, size: 12)
                    } else {
                        Text("\(number)").typeScale(.bodyMedium).foregroundStyle(Tokens.textSubdued)
                    }
                }
                .frame(width: 22)
            }
            if showArt {
                ArtworkView(track: track)
                    .frame(width: Tokens.Space.listArt, height: Tokens.Space.listArt)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .typeScale(.bodyMedium)
                    .foregroundStyle(playing ? Tokens.essentialAccent : Tokens.textBase)
                HStack(spacing: 5) {
                    Glyph(.downloaded, size: 13)
                        .foregroundStyle(Tokens.essentialAccent)
                    Text(track.artist)
                        .typeScale(.bodySmall)
                        .foregroundStyle(Tokens.textSubdued)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private var menuButton: some View {
        Button {
            router.trackMenu = TrackMenuRequest(track: track, playlistID: playlistID)
        } label: {
            Glyph(.more, size: 20)
                .foregroundStyle(Tokens.textSubdued)
                .frame(width: 40, height: 44)
        }
        .buttonStyle(.plain)
    }
}
