import SwiftUI

private enum LibraryFilter: String, CaseIterable {
    case playlists = "Playlists", albums = "Albums", artists = "Artists"
}

private enum LibrarySort: String, CaseIterable {
    case recents = "Recents", added = "Recently added", alphabetical = "Alphabetical", creator = "Creator"
}

struct LibraryView: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.chromeInset) private var chromeInset

    @AppStorage("library.grid") private var grid = false
    @AppStorage("library.pinsSection") private var pinsSection = false
    @AppStorage("library.pinsLayout") private var pinsLayout = "compact"
    @State private var filter: LibraryFilter?
    @AppStorage("library.sort") private var sortRaw = LibrarySort.recents.rawValue
    @State private var sortOpen = false
    @State private var layoutOpen = false
    @State private var filterOpen = false
    @State private var genre: String?
    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .recents }
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var items: [LibraryItem] {
        var list = library.libraryItems.filter { item in
            switch (filter, item) {
            case (nil, _): return true
            case (.playlists?, .liked), (.playlists?, .playlist): return true
            case (.albums?, .album): return true
            case (.artists?, .artist): return true
            default: return false
            }
        }
        if !query.isEmpty {
            list = list.filter { library.title($0).localizedStandardContains(query) }
        }
        if let g = genre {
            list = list.filter { item in library.tracks(item).contains { $0.genre == g } }
        }
        switch sort {
        case .recents:
            list.sort { (library.lastPlayed($0) ?? library.added($0)) > (library.lastPlayed($1) ?? library.added($1)) }
        case .added:
            list.sort { library.added($0) > library.added($1) }
        case .alphabetical:
            list.sort { library.title($0).localizedCaseInsensitiveCompare(library.title($1)) == .orderedAscending }
        case .creator:
            list.sort { library.subtitle($0).localizedCaseInsensitiveCompare(library.subtitle($1)) == .orderedAscending }
        }
        // Pinned rows float to the top, or move into their own shelf.
        if pinsSection { return list.filter { !library.isPinned($0) } }
        return list.filter(library.isPinned) + list.filter { !library.isPinned($0) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                sortRow
                let pins = library.libraryItems.filter(library.isPinned)
                if pinsSection && !pins.isEmpty && query.isEmpty {
                    switch pinsLayout {
                    case "list": listBody(pins)
                    case "grid": gridBody(pins, columns: 3)
                    default: gridBody(pins, columns: 4, compact: true)
                    }
                    Rectangle().fill(Tokens.tintedBase).frame(height: 1)
                        .padding(.horizontal, Tokens.Space.gutter).padding(.vertical, 16)
                }
                if grid { gridBody(items, columns: 3) } else { listBody(items) }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, chromeInset + 24, for: .scrollContent)
        .background(Tokens.backgroundBase)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .refreshable { await library.scan() }
    }

    // MARK: Header (pinned)

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { router.profileOpen = true } label: { Avatar() }
                    .buttonStyle(PressableStyle())
                if searching {
                    TextField("", text: $query, prompt: Text("Search Library").foregroundStyle(Tokens.textSubdued))
                        .typeScale(.bodyMedium)
                        .foregroundStyle(Tokens.textBase)
                        .tint(Tokens.essentialAccent)
                        .focused($searchFocused)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(GlassCapsule(fill: Tokens.backgroundSheet))
                    Button("Cancel") {
                        query = ""
                        searching = false
                    }
                    .typeScale(.bodyMedium)
                    .foregroundStyle(Tokens.textBase)
                } else {
                    Text("Library").typeScale(.titleMedium).foregroundStyle(Tokens.textBase)
                    Spacer()
                    Button {
                        searching = true
                        searchFocused = true
                    } label: {
                        Glyph(.search, size: 22)
                            .frame(width: 40, height: 40)
                    }
                    Button {
                        withAnimation(Tokens.Motion.snap) { router.createOpen = true }
                    } label: {
                        Glyph(.plus, size: 24)
                            .frame(width: 40, height: 40)
                    }
                }
            }
            .foregroundStyle(Tokens.textBase)
            .buttonStyle(.plain)
            .padding(.horizontal, Tokens.Space.gutter)
            .frame(height: Tokens.Space.headerRow)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.chipGap) {
                    if filter != nil || genre != nil {
                        Button {
                            withAnimation(Tokens.Motion.fade) { filter = nil; genre = nil }
                        } label: {
                            Glyph(.x, size: 13)
                                .foregroundStyle(Tokens.textBase)
                                .frame(width: Tokens.Space.chipHeight, height: Tokens.Space.chipHeight)
                                .background(Circle().fill(Tokens.backgroundChipStrong))
                        }
                        .buttonStyle(PressableStyle())
                    } else {
                        Button { filterOpen = true } label: {
                            Glyph(.filter, size: 14)
                                .foregroundStyle(Tokens.textBase)
                                .frame(width: Tokens.Space.chipHeight, height: Tokens.Space.chipHeight)
                                .background(Circle().fill(Tokens.backgroundChipStrong))
                        }
                        .buttonStyle(PressableStyle())
                    }
                    if let g = genre {
                        Chip(title: g, selected: true) {
                            withAnimation(Tokens.Motion.fade) { genre = nil }
                        }
                    }
                    ForEach(LibraryFilter.allCases, id: \.self) { f in
                        if filter == nil || filter == f {
                            Chip(title: f.rawValue, selected: filter == f) {
                                withAnimation(Tokens.Motion.fade) { filter = (filter == f) ? nil : f }
                            }
                        }
                    }
                }
                .padding(.horizontal, Tokens.Space.gutter)
            }
            .padding(.bottom, 10)
        }
        .background(Tokens.backgroundBase)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.black.opacity(0.35)).frame(height: 1).blur(radius: 1)
        }
    }

    // MARK: Sort row

    private var sortRow: some View {
        HStack {
            Button { sortOpen = true } label: {
                HStack(spacing: 10) {
                    Glyph(.sort, size: 15)
                    Text(sort.rawValue).typeScale(.bodySmall)
                }
                .foregroundStyle(Tokens.textBase)
                .frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
            Button { layoutOpen = true } label: {
                Glyph(grid ? .queue : .gridView, size: 17)
                    .foregroundStyle(Tokens.textBase)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, Tokens.Space.gutter + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .sheet(isPresented: $sortOpen) {
            OptionSheet(title: "Sort by", options: LibrarySort.allCases.map(\.rawValue),
                        selected: sort.rawValue) { sortRaw = $0 }
        }
        .sheet(isPresented: $layoutOpen) {
            LibraryLayoutSheet(grid: $grid, pinsSection: $pinsSection, pinsLayout: $pinsLayout)
        }
        .sheet(isPresented: $filterOpen) {
            LibraryFilterSheet(genres: library.genres.map { ($0.name, $0.tracks.count) }) { pick in
                withAnimation(Tokens.Motion.fade) {
                    switch pick {
                    case "Playlists": filter = .playlists; genre = nil
                    case "Albums": filter = .albums; genre = nil
                    case "Artists": filter = .artists; genre = nil
                    default: genre = pick
                    }
                }
            }
        }
    }

    // MARK: Rows

    /// 64pt art, 12pt gap, 16 title / 13 grey subtitle, 80pt pitch.
    private func listBody(_ items: [LibraryItem]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                Button { router.open(item) } label: {
                    HStack(spacing: Tokens.Space.rowTextGap) {
                        CollectionArt(item: item)
                            .frame(width: Tokens.Space.libraryArt, height: Tokens.Space.libraryArt)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(library.title(item))
                                .typeScale(.bodyMedium)
                                .foregroundStyle(player.isContext(item) ? Tokens.essentialAccent : Tokens.textBase)
                            HStack(spacing: 5) {
                                if library.isPinned(item) {
                                    Glyph(.pin, size: 12)
                                        .foregroundStyle(Tokens.essentialAccent)
                                }
                                if library.kind(item) != "Artist" {
                                    Glyph(.downloaded, size: 13)
                                        .foregroundStyle(Tokens.essentialAccent)
                                }
                                Text(library.subtitle(item))
                                    .typeScale(.bodySmall)
                                    .foregroundStyle(Tokens.textSubdued)
                            }
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                        if player.isContext(item) {
                            PlayingIndicator(playing: player.isPlaying, size: 13)
                        }
                    }
                    .padding(.horizontal, Tokens.Space.gutter)
                    .frame(height: Tokens.Space.libraryRow)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .contextMenu { contextMenu(for: item) }
            }
        }
    }

    private func gridBody(_ items: [LibraryItem], columns: Int, compact: Bool = false) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 10 : 16, alignment: .top), count: columns),
                  spacing: compact ? 14 : 20) {
            ForEach(items, id: \.self) { item in
                Button { router.open(item) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        CollectionArt(item: item)
                            .aspectRatio(1, contentMode: .fit)
                        Text(library.title(item))
                            .typeScale(compact ? .bodySmall : .bodyMedium)
                            .foregroundStyle(player.isContext(item) ? Tokens.essentialAccent : Tokens.textBase)
                            .padding(.top, compact ? 0 : 4)
                        if !compact { HStack(spacing: 4) {
                            if library.isPinned(item) {
                                Glyph(.pin, size: 11).rotationEffect(.degrees(45))
                                    .foregroundStyle(Tokens.essentialAccent)
                            }
                            if library.kind(item) != "Artist" {
                                Glyph(.downloaded, size: 12)
                                    .foregroundStyle(Tokens.essentialAccent)
                            }
                            Text(library.subtitle(item)).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        } }
                    }
                    .lineLimit(1)
                }
                .buttonStyle(RowPressStyle())
                .contextMenu { contextMenu(for: item) }
            }
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func contextMenu(for item: LibraryItem) -> some View {
        let tracks = library.tracks(item)
        if let first = tracks.first {
            Button {
                player.play(first, in: tracks, context: PlaybackContext(name: library.title(item), item: item))
                library.noteRecent(item)
            } label: { Label { Text("Play") } icon: { Glyph(.play, size: 20) } }
        }
        if case .playlist(let id) = item {
            Button { library.togglePin(id) } label: {
                Label { Text(library.isPinned(item) ? "Unpin" : "Pin") } icon: { Glyph(.pin, size: 20) }
            }
            Button(role: .destructive) { library.deletePlaylist(id) } label: {
                Label { Text("Delete playlist") } icon: { Glyph(.delete, size: 20) }
            }
        }
    }
}


// MARK: - Library sheets

/// "Sort by" bottom sheet: small grey heading, options, the chosen one accent
/// with a check (or a direction arrow), Cancel at the bottom.
struct OptionSheet: View {
    let title: String
    let options: [String]
    let selected: String
    var trailingIcon: String = "checkmark"
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).typeScale(.bodySmallBold).foregroundStyle(Tokens.textSubdued)
                .padding(.horizontal, 24).padding(.top, 32).padding(.bottom, 12)
            ForEach(options, id: \.self) { o in
                Button {
                    pick(o)
                    dismiss()
                } label: {
                    HStack {
                        Text(o).typeScale(.bodyMedium)
                            .foregroundStyle(o == selected ? Tokens.essentialAccent : Tokens.textBase)
                        Spacer()
                        if o == selected {
                            Image(systemName: trailingIcon)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Tokens.essentialAccent)
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(height: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MenuRowStyle())
            }
            Spacer(minLength: 16)
            Button { dismiss() } label: {
                Text("Cancel").typeScale(.bodyMediumBold).foregroundStyle(Tokens.textSubdued)
                    .frame(maxWidth: .infinity).frame(height: 48)
            }
            .buttonStyle(PressableStyle())
            .padding(.bottom, 16)
        }
        .presentationDetents([.height(CGFloat(options.count) * 48 + 190)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet + 16)
        .preferredColorScheme(.dark)
    }
}

struct LibraryLayoutSheet: View {
    @Binding var grid: Bool
    @Binding var pinsSection: Bool
    @Binding var pinsLayout: String

    var body: some View {
        VStack(spacing: 0) {
            Text("Library layout").typeScale(.titleSmall).foregroundStyle(Tokens.textBase)
                .padding(.top, 32).padding(.bottom, 24)
            HStack {
                option("List", icon: "list.bullet.rectangle.portrait", on: !grid) { grid = false }
                option("Grid", icon: "square.grid.3x3.square", on: grid) { grid = true }
            }
            .padding(.vertical, 20)
            .background(RoundedRectangle(cornerRadius: Tokens.Layout.Corner.larger2).fill(Tokens.tintedBase))
            .padding(.horizontal, Tokens.Space.gutter)

            Rectangle().fill(Tokens.tintedBase).frame(height: 1).padding(.top, 20)

            SettingsToggle(title: "Pins section", detail: "Show your pinned items in a separate shelf.",
                           isOn: $pinsSection)
                .padding(.top, 8)
            HStack {
                option("List", icon: "list.bullet.rectangle.portrait", on: pinsLayout == "list") { pinsLayout = "list" }
                option("Grid", icon: "square.grid.2x2", on: pinsLayout == "grid") { pinsLayout = "grid" }
                option("Compact", icon: "square.grid.3x3", on: pinsLayout == "compact") { pinsLayout = "compact" }
            }
            .padding(.vertical, 20)
            .background(RoundedRectangle(cornerRadius: Tokens.Layout.Corner.larger2).fill(Tokens.tintedBase))
            .padding(.horizontal, Tokens.Space.gutter)
            .opacity(pinsSection ? 1 : 0.4)
            .disabled(!pinsSection)
            Spacer()
        }
        .presentationDetents([.height(560)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet + 16)
        .preferredColorScheme(.dark)
        .animation(Tokens.Motion.productiveShort2, value: pinsSection)
    }

    private func option(_ title: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Tokens.Motion.fade) { action() }
            Haptics.impact(.light)
        } label: {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 40, weight: .light))
                Text(title).typeScale(.bodySmall)
                ZStack {
                    if on {
                        Circle().fill(Tokens.essentialAccent)
                        Glyph(.check, size: 12).foregroundStyle(.black)
                    } else {
                        Circle().strokeBorder(Tokens.textSubdued, lineWidth: 1.5)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .foregroundStyle(on ? Tokens.essentialAccent : Tokens.textBase)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct LibraryFilterSheet: View {
    let genres: [(String, Int)]
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text("Filter by").typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                .padding(.top, 28).padding(.bottom, 16)
            Rectangle().fill(Tokens.tintedBase).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FlowLayout(spacing: 10) {
                        ForEach(["Playlists", "Albums", "Artists"], id: \.self) { chip($0, $0) }
                    }
                    if !genres.isEmpty {
                        Text("Genres").typeScale(.titleSmall).foregroundStyle(Tokens.textBase).padding(.top, 12)
                        FlowLayout(spacing: 10) {
                            ForEach(genres.sorted { $0.1 > $1.1 }, id: \.0) { g in
                                chip(g.0, "\(g.0) (\(g.1))")
                            }
                        }
                    }
                }
                .padding(Tokens.Space.gutter)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundBase)
        .presentationCornerRadius(Tokens.Radius.sheet + 16)
        .preferredColorScheme(.dark)
    }

    private func chip(_ key: String, _ label: String) -> some View {
        Button {
            pick(key)
            dismiss()
        } label: {
            Text(label)
                .typeScale(.bodyMedium)
                .foregroundStyle(Tokens.textBase)
                .padding(.horizontal, 14)
                .frame(height: 36)
        }
        .buttonStyle(ChipPressStyle(selected: false))
    }
}

/// Wraps chips onto as many lines as they need.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += row + spacing; row = 0 }
            x += s.width + spacing
            row = max(row, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: min(maxX, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            row = max(row, s.height)
        }
    }
}
