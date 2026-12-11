import SwiftUI

private enum ResultFilter: String, CaseIterable {
    case top = "Top", songs = "Songs", artists = "Artists", albums = "Albums", playlists = "Playlists"
}

struct SearchView: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.chromeInset) private var chromeInset

    @State private var active = false
    @State private var query = ""
    @State private var resultFilter: ResultFilter = .top
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if active { activeView } else { browseView }
        }
        .background(Tokens.backgroundBase)
        .animation(Tokens.Motion.fade, value: active)
    }

    // MARK: Browse (idle)

    private var browseView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                HStack(spacing: 12) {
                    Button { router.profileOpen = true } label: { Avatar() }
                        .buttonStyle(PressableStyle())
                    Text("Search").typeScale(.titleMedium).foregroundStyle(Tokens.textBase)
                    Spacer()
                }
                .padding(.horizontal, Tokens.Space.gutter)
                .frame(height: Tokens.Space.headerRow)

                Section {
                    browseGrid.padding(.top, 8)
                } header: {
                    // White field, 48pt, radius 6; pins once the title scrolls off.
                    Button {
                        active = true
                        focused = true
                    } label: {
                        HStack(spacing: 10) {
                            Glyph(.search, size: 22)
                            Text("What do you want to listen to?")
                                .typeScale(.bodyMedium, weight: .medium)
                            Spacer()
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: Tokens.Space.searchFieldHeight)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.searchField, style: .continuous).fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Tokens.Space.gutter)
                    .padding(.vertical, 12)
                    .background(Tokens.backgroundBase)
                }
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
    }

    private var browseCards: [(String, LibraryItem)] {
        var out: [(String, LibraryItem)] = []
        if !library.state.liked.isEmpty { out.append(("Favorites", .liked)) }
        out += library.genres.map { ($0.name, LibraryItem.genre($0.name)) }
        if out.count < 8 {
            out += library.artists.sorted { $0.tracks.count > $1.tracks.count }
                .prefix(12 - out.count).map { ($0.name, LibraryItem.artist($0.name)) }
        }
        return out
    }

    /// Two columns, 64pt tall, 16pt gaps, radius 6, bold 16 title top-left and
    /// a cover tilted 25° hanging off the bottom-right corner.
    private var browseGrid: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)],
                      spacing: 16) {
                ForEach(Array(browseCards.enumerated()), id: \.offset) { i, card in
                    Button { router.open(card.1) } label: {
                        ZStack(alignment: .topLeading) {
                            Tokens.browse[i % Tokens.browse.count]
                            CollectionArt(item: card.1)
                                .frame(width: 58, height: 58)
                                .rotationEffect(.degrees(25))
                                .shadow(color: .black.opacity(0.35), radius: 4, x: -2, y: 2)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                .offset(x: 14, y: 10)
                            Text(card.0)
                                .typeScale(.bodyMediumBold)
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .padding(.leading, 10)
                                .padding(.trailing, 52)
                                .padding(.top, 10)
                        }
                        .frame(height: Tokens.Space.browseCardHeight)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.browseCard, style: .continuous))
                    }
                    .buttonStyle(RowPressStyle())
                }
            }
            .padding(.horizontal, Tokens.Space.gutter)
        }
    }

    // MARK: Active (typing)

    private var activeView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Glyph(.search, size: 17)
                        .foregroundStyle(Tokens.textSubdued)
                    TextField("", text: $query, prompt: Text("What do you want to listen to?").foregroundStyle(Tokens.textSubdued))
                        .typeScale(.bodyMedium)
                        .foregroundStyle(Tokens.textBase)
                        .tint(Tokens.essentialAccent)
                        .focused($focused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Glyph(.x, size: 15)
                                .foregroundStyle(Tokens.textBase)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(GlassCapsule(fill: Tokens.backgroundSheet))

                Button {
                    query = ""
                    focused = false
                    active = false
                } label: {
                    Text("Cancel")
                        .typeScale(.bodyMedium)
                        .foregroundStyle(Tokens.textBase)
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(GlassCapsule(fill: Tokens.backgroundSheet))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.horizontal, Tokens.Space.gutter)
            .padding(.vertical, 8)

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                recentSearches
            } else {
                results
            }
        }
    }

    private var recentSearches: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if library.state.searches.isEmpty {
                    VStack(spacing: 8) {
                        Text("Play what you love").typeScale(.titleSmall).foregroundStyle(Tokens.textBase)
                        Text("Search your songs, artists, albums and playlists.")
                            .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
                } else {
                    Text("Recent searches")
                        .typeScale(.titleSmall)
                        .foregroundStyle(Tokens.textBase)
                        .padding(.horizontal, Tokens.Space.gutter)
                        .padding(.vertical, 12)
                    ForEach(library.state.searches, id: \.self) { s in
                        recentRow(s)
                    }
                    Button { library.clearSearches() } label: {
                        Text("Clear recent searches")
                            .typeScale(.bodySmallBold)
                            .foregroundStyle(Tokens.textBase)
                            .padding(.horizontal, 16)
                            .frame(height: 32)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(PressableStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
    }

    @ViewBuilder
    private func recentRow(_ s: RecentSearch) -> some View {
        switch s {
        case .track(let id):
            if let t = library.track(id) {
                resultRow(art: AnyView(ArtworkView(track: t)), title: t.title,
                          subtitle: "Song • \(t.artist)", highlighted: player.current == t, track: t,
                          remove: { library.removeSearch(s) }) {
                    play(t, in: [t])
                }
            }
        case .item(let item):
            if library.exists(item) {
                resultRow(art: AnyView(CollectionArt(item: item)), title: library.title(item),
                          subtitle: library.kind(item), highlighted: player.isContext(item), track: nil,
                          remove: { library.removeSearch(s) }) {
                    open(item)
                }
            }
        }
    }

    private var results: some View {
        let r = library.search(query)
        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.chipGap) {
                    ForEach(ResultFilter.allCases, id: \.self) { f in
                        Chip(title: f.rawValue, selected: resultFilter == f) { resultFilter = f }
                    }
                }
                .padding(.horizontal, Tokens.Space.gutter)
            }
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    if r.isEmpty {
                        VStack(spacing: 8) {
                            Text("Couldn't find \u{201C}\(query)\u{201D}").typeScale(.titleSmall).foregroundStyle(Tokens.textBase)
                            Text("Try searching again using a different spelling or keyword.")
                                .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        }
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                        .padding(.top, 100)
                    }
                    if resultFilter == .top || resultFilter == .artists {
                        ForEach(r.artists.prefix(resultFilter == .top ? 3 : 50)) { a in
                            resultRow(art: AnyView(CollectionArt(item: .artist(a.name))), title: a.name,
                                      subtitle: "Artist", highlighted: false, track: nil, remove: nil) {
                                open(.artist(a.name))
                            }
                        }
                    }
                    if resultFilter == .top || resultFilter == .songs {
                        ForEach(r.tracks.prefix(resultFilter == .top ? 8 : 200)) { t in
                            resultRow(art: AnyView(ArtworkView(track: t)), title: t.title,
                                      subtitle: "Song • \(t.artist)", highlighted: player.current == t, track: t,
                                      remove: nil) {
                                library.noteSearch(.track(t.id))
                                play(t, in: r.tracks)
                            }
                        }
                    }
                    if resultFilter == .top || resultFilter == .albums {
                        ForEach(r.albums.prefix(resultFilter == .top ? 4 : 100)) { a in
                            resultRow(art: AnyView(CollectionArt(item: .album(a.key))), title: a.name,
                                      subtitle: "Album • \(a.artist)", highlighted: false, track: nil, remove: nil) {
                                open(.album(a.key))
                            }
                        }
                    }
                    if resultFilter == .top || resultFilter == .playlists {
                        ForEach(r.playlists) { p in
                            resultRow(art: AnyView(CollectionArt(item: .playlist(p.id))), title: p.name,
                                      subtitle: "Playlist", highlighted: false, track: nil, remove: nil) {
                                open(.playlist(p.id))
                            }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
        }
    }

    /// 48pt art, 16 title, 13 grey "Kind • Artist", trailing like / remove.
    private func resultRow(art: AnyView, title: String, subtitle: String, highlighted: Bool,
                           track: Track?, remove: (() -> Void)?, action: @escaping () -> Void) -> some View {
        HStack(spacing: Tokens.Space.rowTextGap) {
            art.frame(width: Tokens.Space.listArt, height: Tokens.Space.listArt)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .typeScale(.bodyMedium)
                    .foregroundStyle(highlighted ? Tokens.essentialAccent : Tokens.textBase)
                Text(subtitle).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let track { LikeButton(track: track, size: 22) }
            if let remove {
                Button(action: remove) {
                    Glyph(.x, size: 17)
                        .foregroundStyle(Tokens.textSubdued)
                        .frame(width: 40, height: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, Tokens.Space.gutter)
        .padding(.trailing, 8)
        .frame(height: Tokens.Space.listRow)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }

    private func open(_ item: LibraryItem) {
        library.noteSearch(.item(item))
        focused = false
        router.open(item)
    }

    private func play(_ t: Track, in list: [Track]) {
        focused = false
        player.play(t, in: list, context: PlaybackContext(name: "Search", item: nil))
    }
}
