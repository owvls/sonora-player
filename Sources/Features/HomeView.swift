import SwiftUI

private enum HomeFilter: String, CaseIterable {
    case all = "All", playlists = "Playlists", albums = "Albums", artists = "Artists"
}

struct HomeView: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.chromeInset) private var chromeInset
    @State private var filter: HomeFilter = .all
    @State private var scroll = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            if library.tracks.isEmpty && !library.isScanning {
                EmptyLibrary()
            } else {
                VStack(alignment: .leading, spacing: Tokens.Space.sectionGap) {
                    switch filter {
                    case .all:
                        shortcutGrid
                        if let top = topArtist { moreBy(top) }
                        shelf("Recently added", items: library.albums.sorted { $0.added > $1.added }.prefix(10).map { LibraryItem.album($0.key) })
                        if !library.state.playlists.isEmpty {
                            shelf("Your playlists", items: library.state.playlists.map { LibraryItem.playlist($0.id) })
                        }
                        artistShelf("Your artists", library.artists.sorted { $0.tracks.count > $1.tracks.count }.prefix(12).map { $0 })
                        ForEach(library.genres.prefix(2)) { g in
                            shelf("More \(g.name)", items: albumItems(in: g.tracks))
                        }
                    case .playlists:
                        shelf("Your playlists", items: [.liked] + library.state.playlists.map { LibraryItem.playlist($0.id) })
                    case .albums:
                        shelf("Recently added", items: library.albums.sorted { $0.added > $1.added }.prefix(12).map { LibraryItem.album($0.key) })
                        shelf("All albums", items: library.albums.map { LibraryItem.album($0.key) })
                    case .artists:
                        artistShelf("Your artists", library.artists)
                    }
                }
                .padding(.top, 8)
            }
        }
        .scrollPosition($scroll)
        .onChange(of: router.scrollToTop[.home]) { _, _ in
            withAnimation { scroll.scrollTo(edge: .top) }
        }
        .onScrollPhaseChange { old, new in
            // Home_EvoPage: light impact once the scroll-to-top animation lands.
            if old == .animating && new == .idle { Haptics.impact(.light) }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
        .background(Tokens.backgroundBase)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .refreshable { await library.scan() }
    }

    // Pinned row: avatar + filter chips, 8pt above and below (tiles cut at 96pt).
    private var header: some View {
        HStack(spacing: 16) {
            Button { router.profileOpen = true } label: { Avatar() }
                .buttonStyle(PressableStyle())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.chipGap) {
                    ForEach(HomeFilter.allCases, id: \.self) { f in
                        Chip(title: f.rawValue, selected: filter == f) {
                            withAnimation(Tokens.Motion.fade) { filter = f }
                        }
                    }
                }
                .padding(.trailing, Tokens.Space.gutter)
            }
        }
        .padding(.leading, Tokens.Space.gutter)
        .padding(.vertical, 8)
        .background(Tokens.backgroundBase)
    }

    // MARK: Shortcut tiles

    private var shortcuts: [LibraryItem] {
        var out = library.recentItems
        let fill: [LibraryItem] = [.liked] + library.state.playlists.map { LibraryItem.playlist($0.id) }
            + library.albums.sorted { $0.added > $1.added }.map { LibraryItem.album($0.key) }
        for item in fill where !out.contains(item) { out.append(item) }
        return Array(out.prefix(8))
    }

    /// 2-up grid of 48pt tiles: art flush left, 13 bold title, #2A2A2A, radius 4.
    private var shortcutGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Tokens.Space.tileGap),
                            GridItem(.flexible(), spacing: Tokens.Space.tileGap)],
                  spacing: Tokens.Space.tileGap) {
            ForEach(shortcuts, id: \.self) { item in
                Button { router.open(item) } label: {
                    HStack(spacing: 0) {
                        CollectionArt(item: item, cornerRadius: 0)
                            .frame(width: Tokens.Space.tileHeight, height: Tokens.Space.tileHeight)
                        Text(library.title(item))
                            .typeScale(.bodySmallBold)
                            .foregroundStyle(Tokens.textBase)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 8)
                        Spacer(minLength: 0)
                        if player.isContext(item) {
                            PlayingIndicator(playing: player.isPlaying, size: 12)
                                .padding(.trailing, 10)
                        }
                    }
                    .frame(height: Tokens.Space.tileHeight)
                    .background(Tokens.backgroundTile)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous))
                }
                .buttonStyle(RowPressStyle())
            }
        }
        .padding(.horizontal, Tokens.Space.gutter)
    }

    // MARK: Shelves

    private func albumItems(in tracks: [Track]) -> [LibraryItem] {
        var keys: [String] = []
        for t in tracks where !t.album.isEmpty && !keys.contains(t.albumKey) {
            keys.append(t.albumKey)
        }
        return keys.prefix(10).map { LibraryItem.album($0) }
    }

    private var topArtist: ArtistInfo? {
        library.artists.filter { $0.albumKeys.count > 1 }.max { $0.tracks.count < $1.tracks.count }
    }

    /// Section with a small cover beside a two-line heading ("More by / Name").
    private func moreBy(_ artist: ArtistInfo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { router.open(.artist(artist.name)) } label: {
                HStack(spacing: 12) {
                    CollectionArt(item: .artist(artist.name))
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("More by").typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        Text(artist.name).typeScale(.titleMedium).foregroundStyle(Tokens.textBase).lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, Tokens.Space.gutter)
            }
            .buttonStyle(.plain)
            cardRow(artist.albumKeys.sorted().map { LibraryItem.album($0) })
        }
    }

    private func shelf(_ title: String, items: [LibraryItem]) -> some View {
        Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    SectionHeader(title: title)
                    cardRow(items)
                }
            }
        }
    }

    private func cardRow(_ items: [LibraryItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: Tokens.Space.shelfGap) {
                ForEach(items, id: \.self) { item in
                    Button { router.open(item) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            CollectionArt(item: item)
                                .frame(width: Tokens.Space.shelfItem, height: Tokens.Space.shelfItem)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(library.title(item))
                                    .typeScale(.bodySmallBold)
                                    .foregroundStyle(Tokens.textBase)
                                Text(library.subtitle(item))
                                    .typeScale(.bodySmall)
                                    .foregroundStyle(Tokens.textSubdued)
                            }
                            .lineLimit(1)
                        }
                        .frame(width: Tokens.Space.shelfItem, alignment: .leading)
                    }
                    .buttonStyle(RowPressStyle())
                }
            }
            .padding(.horizontal, Tokens.Space.gutter)
        }
    }

    private func artistShelf(_ title: String, _ artists: [ArtistInfo]) -> some View {
        Group {
            if !artists.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    SectionHeader(title: title)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: Tokens.Space.shelfGap) {
                            ForEach(artists) { a in
                                Button { router.open(.artist(a.name)) } label: {
                                    VStack(spacing: 8) {
                                        CollectionArt(item: .artist(a.name))
                                            .frame(width: Tokens.Space.shelfItem, height: Tokens.Space.shelfItem)
                                        Text(a.name)
                                            .typeScale(.bodySmallBold)
                                            .foregroundStyle(Tokens.textBase)
                                            .lineLimit(1)
                                    }
                                    .frame(width: Tokens.Space.shelfItem)
                                }
                                .buttonStyle(RowPressStyle())
                            }
                        }
                        .padding(.horizontal, Tokens.Space.gutter)
                    }
                }
            }
        }
    }
}

struct EmptyLibrary: View {
    @EnvironmentObject private var router: Router

    var body: some View {
        VStack(spacing: 14) {
            Glyph(.playlist, size: 44)
                .foregroundStyle(Tokens.textSubdued)
                .padding(.bottom, 6)
            Text("Your library is empty")
                .typeScale(.titleSmall)
                .foregroundStyle(Tokens.textBase)
            Text("Import songs from Files, or copy them over from your computer with the Apple Devices app (iPhone → Files → Sonora).")
                .typeScale(.bodySmall)
                .foregroundStyle(Tokens.textSubdued)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button { router.importing = true } label: {
                Text("Import songs")
                    .typeScale(.bodyMediumBold)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 28)
                    .frame(height: 48)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 140)
    }
}
