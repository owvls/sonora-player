import SwiftUI

/// One page for every collection: playlist, Favorites, album, artist, genre.
///
/// Layout: a tint gradient from the status bar
/// down to base by ~480pt, 44pt back disc, 238pt cover (61% of width) 14pt
/// under the safe area, 24 bold title, owner + length lines, action row with a
/// 48pt accent play, 32pt pills, then 64pt rows. Scrolled, a tinted bar takes
/// over with the title centred, a 44pt play pinned right and the pills stuck
/// beneath it.
struct CollectionView: View {
    let item: LibraryItem

    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.chromeInset) private var chromeInset

    @State private var scrollY: CGFloat = 0
    @State private var playButtonY: CGFloat = .infinity
    @State private var pillsY: CGFloat = .infinity
    @State private var editing = false
    @State private var addingSongs = false
    @State private var menuOpen = false
    @State private var sortOpen = false
    @State private var findText = ""
    @State private var sort: TrackSort = .custom
    @State private var selecting = false
    @State private var picked: Set<String> = []

    /// Playlists, Favorites and genre pages get find + sort.
    private var sortable: Bool { !isArtist && !isAlbum }
    private var sortKey: String { "sort." + String(describing: item) }

    private func arrange(_ list: [Track]) -> [Track] {
        guard sortable else { return list }
        var out = list
        switch sort {
        case .custom: break
        case .title: out.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .artist: out.sort { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }
        case .album: out.sort { $0.album.localizedStandardCompare($1.album) == .orderedAscending }
        case .added: out.sort { $0.added > $1.added }
        case .duration: out.sort { $0.duration < $1.duration }
        }
        let q = findText.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            out = out.filter { $0.title.localizedStandardContains(q) || $0.artist.localizedStandardContains(q) || $0.album.localizedStandardContains(q) }
        }
        return out
    }

    private var playlistID: UUID? {
        if case .playlist(let id) = item { return id }
        return nil
    }

    private var isAlbum: Bool {
        if case .album = item { return true }
        return false
    }

    private var isArtist: Bool {
        if case .artist = item { return true }
        return false
    }

    private var isPlayingHere: Bool { player.isContext(item) && player.isPlaying }

    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let width = geo.size.width
            let tracks = arrange(library.tracks(item))
            let tint = library.tint(item)
            let barBottom = top + 56

            ZStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if isArtist {
                            artistHeader(top: top, width: width, tracks: tracks)
                        } else {
                            header(top: top, width: width, tracks: tracks)
                        }
                        actionRow(tracks)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { playButtonY = $0 }
                        if let pid = playlistID {
                            pills(pid)
                                .padding(.top, 16)
                                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { pillsY = $0 }
                        }
                        if sortable {
                            findBar
                                .padding(.horizontal, Tokens.Space.gutter)
                                .padding(.top, 20)
                        }
                        trackList(tracks)
                            .padding(.top, playlistID == nil ? 12 : 20)
                        footer(tracks)
                    }
                    .background(alignment: .top) {
                        LinearGradient(stops: tint.collectionStops, startPoint: .top, endPoint: .bottom)
                            .frame(height: top + (isArtist ? width * 0.9 + 160 : 480))
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
                .onScrollGeometryChange(for: CGFloat.self) { g in
                    g.contentOffset.y + g.contentInsets.top
                } action: { _, y in
                    scrollY = y
                }

                navBar(top: top, tint: tint, tracks: tracks,
                       collapse: collapseFraction(top: top, width: width),
                       showPlay: playButtonY < barBottom - 10)

                if let pid = playlistID, pillsY < barBottom {
                    pills(pid)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Tokens.backgroundBase)
                        .padding(.top, barBottom)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Tokens.backgroundBase)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: library.exists(item)) { _, exists in
            if !exists { dismiss() }
        }
        .sheet(isPresented: $editing) {
            if let pid = playlistID, let p = library.playlist(pid) {
                EditPlaylistSheet(playlist: p)
            }
        }
        .sheet(isPresented: $addingSongs) {
            if let pid = playlistID { AddSongsSheet(playlistID: pid) }
        }
        .overlay(alignment: .bottom) {
            if selecting { selectBar.transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(Tokens.Motion.productiveShort2, value: selecting)
        .animation(Tokens.Motion.productiveShortest2, value: picked)
        .sheet(isPresented: $menuOpen) {
            CollectionMenuSheet(item: item, tracks: library.tracks(item),
                                onEdit: { later { editing = true } },
                                onAddSongs: { later { addingSongs = true } })
        }
        .sheet(isPresented: $sortOpen) {
            SortSheet(sort: $sort)
        }
        .onAppear {
            if let raw = UserDefaults.standard.string(forKey: sortKey), let v = TrackSort(rawValue: raw) { sort = v }
        }
        .onChange(of: sort) { _, v in UserDefaults.standard.set(v.rawValue, forKey: sortKey) }
    }

    /// Select mode's bar: count, then what you can do with the picked songs.
    private var selectBar: some View {
        let ids = library.tracks(item).map(\.id).filter(picked.contains)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(picked.isEmpty ? "Select songs" : "\(picked.count) selected")
                    .typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                Spacer()
                Button("Select all") {
                    picked = Set(library.tracks(item).map(\.id))
                }
                .typeScale(.bodySmallBold).foregroundStyle(Tokens.textSubdued)
            }
            HStack(spacing: 10) {
                Button { endSelect() } label: {
                    Glyph(.x, size: 16)
                        .foregroundStyle(Tokens.textBase)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Tokens.tintedHighlight))
                }
                .buttonStyle(PressableStyle())
                selectPill("Add to playlist") {
                    router.addToPlaylist = PlaylistPickRequest(trackIDs: ids)
                    endSelect()
                }
                selectPill("Add to queue") {
                    ids.compactMap(library.track).forEach(player.addToQueue)
                    Haptics.impact(.light)
                    endSelect()
                }
                if let pid = playlistID {
                    selectPill("Remove") {
                        ids.forEach { library.remove($0, from: pid) }
                        endSelect()
                    }
                }
            }
        }
        .padding(Tokens.Space.gutter)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(Tokens.backgroundElevated)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 6)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, chromeInset + 8)
    }

    private func selectPill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .typeScale(.bodySmallBold)
                .foregroundStyle(picked.isEmpty ? Tokens.textSubdued.opacity(0.6) : Tokens.textBase)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(Tokens.tintedHighlight))
        }
        .buttonStyle(PressableStyle())
        .disabled(picked.isEmpty)
    }

    private func endSelect() {
        selecting = false
        picked = []
    }

    /// Present a second sheet once the first has finished going away.
    private func later(_ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: f)
    }

    private var findBar: some View {
        HStack(spacing: Tokens.Space.chipGap) {
            HStack(spacing: 8) {
                Glyph(.search, size: 15)
                TextField("", text: $findText,
                          prompt: Text(playlistID != nil || item == .liked ? "Find in playlist" : "Find songs")
                            .foregroundStyle(Tokens.textBase))
                    .typeScale(.bodySmallBold)
                    .submitLabel(.search)
                if !findText.isEmpty {
                    Button { findText = "" } label: { Glyph(.x, size: 13) }
                        .buttonStyle(.plain)
                }
            }
            .foregroundStyle(Tokens.textBase)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: Tokens.Layout.Corner.base).fill(Tokens.tintedBase))

            Button { sortOpen = true } label: {
                Text("Sort")
                    .typeScale(.bodySmallBold)
                    .foregroundStyle(Tokens.textBase)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Layout.Corner.base).fill(Tokens.tintedBase))
            }
            .buttonStyle(PressableStyle())
        }
    }

    /// 0 while the cover is on screen, 1 once it has scrolled under the bar.
    private func collapseFraction(top: CGFloat, width: CGFloat) -> CGFloat {
        let coverBottom = isArtist ? width * 0.9 : 14 + width * 0.61
        return min(max((scrollY - (coverBottom - 90)) / 70, 0), 1)
    }

    // MARK: Header

    private func header(top: CGFloat, width: CGFloat, tracks: [Track]) -> some View {
        let cover = min(width * 0.61, 280)
        return VStack(alignment: .leading, spacing: 0) {
            CollectionArt(item: item)
                .frame(width: cover, height: cover)
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                .frame(maxWidth: .infinity)
                .padding(.top, top + 14)
                .opacity(1 - Double(min(max(scrollY / (cover + 20), 0), 1)) * 0.9)
                .scaleEffect(1 - min(max(scrollY, 0) / (cover * 6), 0.12), anchor: .bottom)

            Text(library.title(item))
                .typeScale(.titleMedium)
                .foregroundStyle(Tokens.textBase)
                .lineLimit(2)
                .padding(.top, 16)

            if let pid = playlistID, let details = library.playlist(pid)?.details, !details.isEmpty {
                Text(details)
                    .typeScale(.bodySmall)
                    .foregroundStyle(Tokens.textSubdued)
                    .lineLimit(2)
                    .padding(.top, 6)
            }

            ownerRow.padding(.top, 10)

            HStack(spacing: 6) {
                if playlistID != nil {
                    Glyph(.locked, size: 12)
                }
                Text(metaLine(tracks))
            }
            .typeScale(.bodySmall)
            .foregroundStyle(Tokens.textSubdued)
            .padding(.top, 8)
        }
        .padding(.horizontal, Tokens.Space.gutter)
    }

    @ViewBuilder
    private var ownerRow: some View {
        switch item {
        case .liked, .playlist:
            HStack(spacing: 8) {
                Avatar(size: 24)
                Text(library.profileName).typeScale(.bodySmallBold).foregroundStyle(Tokens.textBase)
            }
        case .album(let key):
            if let album = library.album(key) {
                Button { router.open(.artist(album.artist)) } label: {
                    HStack(spacing: 8) {
                        CollectionArt(item: .artist(album.artist)).frame(width: 24, height: 24)
                        Text(album.artist).typeScale(.bodySmallBold).foregroundStyle(Tokens.textBase)
                    }
                }
                .buttonStyle(.plain)
            }
        default:
            EmptyView()
        }
    }

    private func metaLine(_ tracks: [Track]) -> String {
        switch item {
        case .liked:
            return "\(tracks.count) songs"
        case .album(let key):
            let year = library.album(key)?.year.map { " • \($0)" } ?? ""
            return "Album\(year) • \(tracks.count) songs"
        default:
            return tracks.isEmpty ? "No songs yet" : "\(tracks.count) songs • \(totalLength(tracks))"
        }
    }

    /// Full-width photo with the name set big over its lower edge.
    private func artistHeader(top: CGFloat, width: CGFloat, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkView(track: library.coverTracks(item).first, cornerRadius: 0)
                .frame(width: width, height: width * 0.9)
                .overlay {
                    LinearGradient(colors: [.clear, .clear, Tokens.backgroundBase.opacity(0.85)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(library.title(item))
                        .font(AppFont.title(44, weight: 800))
                        .foregroundStyle(Tokens.textBase)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, Tokens.Space.gutter)
                        .padding(.bottom, 12)
                }
                .offset(y: min(scrollY, 0) / 2)
            Text("\(tracks.count) songs on this phone")
                .typeScale(.bodySmall)
                .foregroundStyle(Tokens.textSubdued)
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.top, 10)
        }
    }

    // MARK: Actions

    private func actionRow(_ tracks: [Track]) -> some View {
        HStack(spacing: 22) {
            if !isArtist {
                Glyph(.downloaded, size: 28)
                    .foregroundStyle(Tokens.essentialAccent)
                ShareLink(item: tracks.map { "\($0.title) — \($0.artist)" }.joined(separator: "\n"),
                          subject: Text(library.title(item))) {
                    Glyph(.shareIos, size: 22)
                }
            }
            Button { menuOpen = true } label: {
                Glyph(.more, size: 20)
                    .frame(width: 32, height: 44)
            }
            Spacer()
            Button { player.toggleShuffle() } label: {
                Glyph(.shuffle, size: 24)
                    .foregroundStyle(player.isShuffled ? Tokens.essentialAccent : Tokens.textSubdued)
            }
            AccentPlayButton(playing: isPlayingHere) { playAll(tracks) }
        }
        .foregroundStyle(Tokens.textSubdued)
        .buttonStyle(.plain)
        .padding(.horizontal, Tokens.Space.gutter)
        .padding(.top, 12)
    }

    private func pills(_ pid: UUID) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Space.chipGap) {
                Pill(title: "Add", icon: .plus) { addingSongs = true }
                Pill(title: "Edit", icon: .menu) { editing = true }
                Pill(title: "Name & details", icon: .edit) { editing = true }
                Pill(title: "Sort", icon: .sort) { sortOpen = true }
                Pill(title: "Select", icon: .checklist) {
                    Haptics.impact(.light)
                    withAnimation(Tokens.Motion.productiveShort2) { selecting = true }
                }
            }
            .padding(.horizontal, Tokens.Space.gutter)
        }
    }

    // MARK: Tracks

    @ViewBuilder
    private func trackList(_ tracks: [Track]) -> some View {
        if tracks.isEmpty, let pid = playlistID {
            VStack(spacing: 16) {
                Text("Let's start building your playlist")
                    .typeScale(.titleSmall)
                    .foregroundStyle(Tokens.textBase)
                Button { addingSongs = true } label: {
                    Text("Add to this playlist")
                        .typeScale(.bodyMediumBold)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 24)
                        .frame(height: 48)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(PressableStyle())
                .id(pid)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else {
            if isArtist {
                SectionHeader(title: "Popular").padding(.bottom, 8)
            }
            LazyVStack(spacing: 0) {
                let shown = isArtist ? Array(tracks.prefix(10)) : tracks
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, t in
                    TrackRow(track: t,
                             showArt: !isAlbum,
                             number: isAlbum ? (t.trackNumber ?? i + 1) : (isArtist ? i + 1 : nil),
                             playlistID: playlistID,
                             selection: selecting ? picked.contains(t.id) : nil) {
                        if selecting {
                            if picked.contains(t.id) { picked.remove(t.id) } else { picked.insert(t.id) }
                        } else {
                            play(t, in: tracks)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func footer(_ tracks: [Track]) -> some View {
        if isAlbum, !tracks.isEmpty {
            Text("\(tracks.count) songs • \(totalLength(tracks))")
                .typeScale(.bodySmall)
                .foregroundStyle(Tokens.textSubdued)
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.top, 16)
        }
        if case .artist(let name) = item, let artist = library.artist(name), !artist.albumKeys.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(title: "Albums")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: Tokens.Space.shelfGap) {
                        ForEach(artist.albumKeys.sorted(), id: \.self) { key in
                            Button { router.open(.album(key)) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    CollectionArt(item: .album(key))
                                        .frame(width: Tokens.Space.shelfItem, height: Tokens.Space.shelfItem)
                                    Text(library.title(.album(key)))
                                        .typeScale(.bodySmallBold)
                                        .foregroundStyle(Tokens.textBase)
                                    Text(library.album(key)?.year.map { "\($0)" } ?? "Album")
                                        .typeScale(.bodySmall)
                                        .foregroundStyle(Tokens.textSubdued)
                                }
                                .lineLimit(1)
                                .frame(width: Tokens.Space.shelfItem, alignment: .leading)
                            }
                            .buttonStyle(RowPressStyle())
                        }
                    }
                    .padding(.horizontal, Tokens.Space.gutter)
                }
            }
            .padding(.top, 32)
        }
    }

    // MARK: Collapsing bar

    private func navBar(top: CGFloat, tint: Tint, tracks: [Track], collapse: CGFloat, showPlay: Bool) -> some View {
        ZStack {
            LinearGradient(colors: tint.navBar, startPoint: .top, endPoint: .bottom)
                .opacity(collapse)

            HStack {
                Button { dismiss() } label: {
                    Glyph(.chevronLeft, size: 20)
                        .foregroundStyle(Tokens.textBase)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(PressableStyle())
                Spacer()
                if showPlay {
                    AccentPlayButton(size: 44, playing: isPlayingHere) { playAll(tracks) }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .padding(.horizontal, Tokens.Space.gutter)
            .padding(.top, top)

            Text(library.title(item))
                .typeScale(.bodyMediumBold)
                .foregroundStyle(Tokens.textBase)
                .lineLimit(1)
                .padding(.horizontal, 76)
                .padding(.top, top)
                .opacity(collapse)
        }
        .frame(height: top + 56)
        .animation(Tokens.Motion.fade, value: showPlay)
    }

    // MARK: Playback

    private var context: PlaybackContext {
        PlaybackContext(name: library.title(item), item: item)
    }

    private func playAll(_ tracks: [Track]) {
        if player.isContext(item) {
            player.togglePlayPause()
            return
        }
        guard let first = tracks.first else { return }
        library.noteRecent(item)
        if player.isShuffled {
            player.shufflePlay(tracks, context: context)
        } else {
            player.play(first, in: tracks, context: context)
        }
    }

    private func play(_ track: Track, in tracks: [Track]) {
        library.noteRecent(item)
        player.play(track, in: tracks, context: context)
    }
}


enum TrackSort: String, CaseIterable {
    case custom = "Custom order", title = "Title", artist = "Artist", album = "Album",
         added = "Recently added", duration = "Duration"
}

struct SortSheet: View {
    @Binding var sort: TrackSort
    var body: some View {
        OptionSheet(title: "Sort by", options: TrackSort.allCases.map(\.rawValue), selected: sort.rawValue,
                    trailingIcon: sort == .added ? "arrow.down" : "arrow.up") { raw in
            if let v = TrackSort(rawValue: raw) { sort = v }
        }
    }
}

/// The collection "..." sheet: everything you can do with a playlist,
/// album, artist or Favorites.
struct CollectionMenuSheet: View {
    let item: LibraryItem
    let tracks: [Track]
    var onEdit: () -> Void
    var onAddSongs: () -> Void
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    private var playlistID: UUID? {
        if case .playlist(let id) = item { return id }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Space.rowTextGap) {
                CollectionArt(item: item).frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(library.title(item)).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                    Text(library.subtitle(item)).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                }
                .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, Tokens.Space.gutter)
            .padding(.top, 24)
            .padding(.bottom, 16)

            Rectangle().fill(Tokens.tintedBase).frame(height: 1)

            ScrollView {
                VStack(spacing: 0) {
                    if playlistID != nil {
                        row(.addToPlaylist, "Add to this playlist") { dismiss(); onAddSongs() }
                        row(.edit, "Edit playlist") { dismiss(); onEdit() }
                    }
                    row(.addToQueue, "Add to Queue") {
                        tracks.forEach(player.addToQueue)
                        Haptics.impact(.light)
                        dismiss()
                    }
                    row(.addToPlaylist, playlistID != nil ? "Add to other playlist" : "Add to playlist") {
                        dismiss()
                        router.addToPlaylist = PlaylistPickRequest(trackIDs: tracks.map(\.id))
                    }
                    if let seed = tracks.randomElement() {
                        row(.radio, "Go to radio") {
                            dismiss()
                            player.playRadio(seed)
                        }
                    }
                    if case .album(let key) = item, let a = library.album(key) {
                        row(.artist, "Go to artist") {
                            dismiss()
                            router.reveal(.artist(a.artist))
                        }
                    }
                    if let pid = playlistID {
                        let pinned = library.playlist(pid)?.pinned ?? false
                        row(.pin, pinned ? "Unpin playlist" : "Pin playlist") {
                            library.togglePin(pid)
                            dismiss()
                        }
                    }
                    ShareLink(item: tracks.map { "\($0.title) \u{2014} \($0.artist)" }.joined(separator: "\n"),
                              subject: Text(library.title(item))) {
                        MenuRowLabel(icon: .shareIos, title: "Share")
                    }
                    .buttonStyle(MenuRowStyle())
                    if playlistID != nil {
                        row(.delete, "Delete playlist") { confirmDelete = true }
                    }
                }
                .padding(.vertical, 8)
                .padding(.bottom, 16)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet)
        .preferredColorScheme(.dark)
        .confirmationDialog("Delete \u{201C}\(library.title(item))\u{201D}?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let pid = playlistID { library.deletePlaylist(pid) }
                dismiss()
            }
        } message: {
            Text("Your songs stay on the phone; only the playlist goes.")
        }
    }

    private func row(_ icon: Glyph.Icon, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { MenuRowLabel(icon: icon, title: title) }
            .buttonStyle(MenuRowStyle())
    }
}
