import SwiftUI

/// The stack of cards under the player: #282828, radius 16, 16 padding, 24
/// apart. Built from what's actually on the phone -- tags, albums, queue.
struct NowPlayingCards: View {
    let track: Track
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router

    private var artist: ArtistInfo? { library.artist(track.primaryArtist) }

    var body: some View {
        VStack(spacing: Tokens.Space.cardGap) {
            LyricsCard(track: track)
            aboutArtist
            credits
            upNext
            explore
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                    .fill(Tokens.backgroundElevated)
            )
    }

    private func heading(_ title: String, action: String? = nil, _ tap: @escaping () -> Void = {}) -> some View {
        HStack {
            Text(title).typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
            Spacer()
            if let action {
                Button(action: tap) {
                    Text(action).typeScale(.bodySmallBold).foregroundStyle(Tokens.essentialAccent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: About the artist

    private var aboutArtist: some View {
        let songs = artist?.tracks.count ?? 1
        let albums = artist?.albumKeys.count ?? 0
        let cover = library.coverTracks(.artist(track.primaryArtist)).first ?? track
        var line = "\(songs) " + (songs == 1 ? "song" : "songs")
        if albums > 0 { line += " · \(albums) " + (albums == 1 ? "album" : "albums") }
        line += " on this phone"
        return card {
            VStack(alignment: .leading, spacing: 0) {
                ArtworkView(track: cover, cornerRadius: 0)
                    .frame(height: 238)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            LinearGradient(colors: [.black.opacity(0.55), .clear],
                                           startPoint: .top, endPoint: .center)
                            Text("About the artist")
                                .typeScale(.bodyMediumBold)
                                .foregroundStyle(Tokens.textBase)
                                .padding(16)
                        }
                    }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: Tokens.Radius.card,
                                                      topTrailingRadius: Tokens.Radius.card,
                                                      style: .continuous))

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.primaryArtist)
                            .typeScale(.titleSmall)
                            .foregroundStyle(Tokens.textBase)
                            .lineLimit(1)
                        Text(line)
                            .typeScale(.bodySmall)
                            .foregroundStyle(Tokens.textSubdued)
                    }
                    Spacer()
                    OutlinePill(title: "View") { router.reveal(.artist(track.primaryArtist)) }
                }
                .padding(Tokens.Space.cardPadding)
            }
        }
    }

    // MARK: Credits

    private var credits: some View {
        card {
            VStack(alignment: .leading, spacing: 16) {
                heading("Credits", action: track.album.isEmpty ? nil : "Show album") {
                    router.reveal(.album(track.albumKey))
                }
                creditRow(track.artist, "Main Artist")
                if !track.album.isEmpty {
                    creditRow(track.album, track.year.map { "Album • \($0)" } ?? "Album")
                }
                if let g = track.genre { creditRow(g, "Genre") }
                creditRow(track.qualityLabel,
                          ByteCountFormatter.string(fromByteCount: track.fileSize, countStyle: .file) + " • " + clock(track.duration))
            }
            .padding(Tokens.Space.cardPadding)
        }
    }

    private func creditRow(_ title: String, _ role: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase).lineLimit(1)
            Text(role).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued).lineLimit(1)
        }
    }

    // MARK: Up next

    private var upNext: some View {
        card {
            VStack(alignment: .leading, spacing: 16) {
                heading("Up next", action: "Open Queue") { router.queueOpen = true }
                if let next = player.nextUp {
                    HStack(spacing: Tokens.Space.rowTextGap) {
                        ArtworkView(track: next).frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(next.title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                            Text(next.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { player.next() }
                } else {
                    Text("Nothing queued after this song.")
                        .typeScale(.bodySmall)
                        .foregroundStyle(Tokens.textSubdued)
                }
            }
            .padding(Tokens.Space.cardPadding)
        }
    }

    // MARK: Explore

    private var explore: some View {
        var tiles: [(String, LibraryItem)] = [("Songs by \(track.primaryArtist)", .artist(track.primaryArtist))]
        if !track.album.isEmpty { tiles.append((track.album, .album(track.albumKey))) }
        if let g = track.genre { tiles.append((g, .genre(g))) }
        if tiles.count < 3 && library.state.liked.count > 0 { tiles.append(("Favorites", .liked)) }

        return card {
            VStack(alignment: .leading, spacing: 16) {
                heading("Explore \(track.primaryArtist)")
                HStack(spacing: Tokens.Space.gutter) {
                    ForEach(Array(tiles.prefix(3).enumerated()), id: \.offset) { _, tile in
                        Button { router.reveal(tile.1) } label: {
                            CollectionArt(item: tile.1, cornerRadius: 0)
                                .frame(maxWidth: .infinity)
                                .frame(height: 170)
                                .overlay(alignment: .bottomLeading) {
                                    ZStack(alignment: .bottomLeading) {
                                        LinearGradient(colors: [.clear, .black.opacity(0.75)],
                                                       startPoint: .center, endPoint: .bottom)
                                        Text(tile.0)
                                            .typeScale(.bodyMediumBold)
                                            .foregroundStyle(Tokens.textBase)
                                            .lineLimit(3)
                                            .multilineTextAlignment(.leading)
                                            .padding(10)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.exploreTile, style: .continuous))
                        }
                        .buttonStyle(RowPressStyle())
                    }
                }
            }
            .padding(Tokens.Space.cardPadding)
        }
    }
}
