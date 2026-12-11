import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router

    /// Mini player (56) sits directly on the tab bar (57).
    private var chromeHeight: CGFloat {
        Tokens.Space.tabBarHeight + (player.current == nil ? 0 : Tokens.Space.miniHeight)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Tokens.backgroundBase.ignoresSafeArea()

            tabRoot(.home) { HomeView() }
            tabRoot(.search) { SearchView() }
            tabRoot(.library) { LibraryView() }

            if router.createOpen {
                Tokens.scrim
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(Tokens.Motion.fade) { router.createOpen = false } }
                    .transition(.opacity)
                CreateMenu()
                    .padding(.horizontal, Tokens.Space.miniInset)
                    .padding(.bottom, Tokens.Space.tabBarHeight + 5)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            bottomChrome
        }
        .environment(\.chromeInset, chromeHeight)
        .overlay { NowPlayingSheet() }
        .sheet(item: $router.trackMenu) { TrackMenuSheet(request: $0) }
        .sheet(item: $router.addToPlaylist) { AddToPlaylistSheet(request: $0) }
        .sheet(isPresented: $router.queueOpen) { QueueView() }
        .fullScreenCover(isPresented: $router.profileOpen) { SettingsView() }
        .fullScreenCover(item: $router.newPlaylist) { CreatePlaylistView(request: $0) }
        .fileImporter(
            isPresented: $router.importing,
            allowedContentTypes: [.audio, .folder] + [UTType(filenameExtension: "flac")].compactMap { $0 },
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            Task { await library.importFiles(urls) }
        }
    }

    private func tabRoot<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: Binding(
            get: { router.paths[tab] ?? [] },
            set: { router.paths[tab] = $0 }
        )) {
            content()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: LibraryItem.self) { item in
                    CollectionView(item: item)
                }
        }
        .opacity(router.tab == tab ? 1 : 0)
        .allowsHitTesting(router.tab == tab)
    }

    private var bottomChrome: some View {
        VStack(spacing: 0) {
            if player.current != nil && !router.createOpen {
                MiniPlayerView()
                    .padding(.horizontal, Tokens.Space.miniInset)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            TabBar()
        }
        .background(alignment: .bottom) {
            // Tab bar backdrop: #121212 over 16 eased alpha stops.
            LinearGradient(stops: Tokens.tabBarGradient, startPoint: .top, endPoint: .bottom)
            .padding(.top, -36)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
        .animation(Tokens.Motion.snap, value: player.current == nil)
    }
}

struct TabBar: View {
    @EnvironmentObject private var router: Router

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home", .home, .homeActive)
            item(.search, "Search", .search, .searchActive)
            item(.library, "Library", .collection, .collectionActive)
            create
        }
        .frame(height: Tokens.Space.tabBarHeight, alignment: .top)
    }

    private func item(_ tab: AppTab, _ title: String, _ icon: Glyph.Icon, _ iconSelected: Glyph.Icon) -> some View {
        let selected = router.tab == tab
        return Button {
            router.select(tab)
        } label: {
            VStack(spacing: 5) {
                Glyph(selected ? iconSelected : icon, size: 21)
                    .frame(height: 26)
                Text(title).typeScale(.marginal)
            }
            .foregroundStyle(selected ? Tokens.textBase : Tokens.textSubdued)
            .frame(maxWidth: .infinity)
            .padding(.top, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var create: some View {
        Button {
            withAnimation(Tokens.Motion.snap) { router.createOpen.toggle() }
        } label: {
            ZStack {
                if router.createOpen {
                    // A 40pt white disc with a black cross replaces the tab.
                    Glyph(.x, size: 18)
                        .foregroundStyle(.black)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white))
                        .transition(.scale.combined(with: .opacity))
                } else {
                    VStack(spacing: 5) {
                        Glyph(.plus, size: 21)
                            .frame(height: 26)
                        Text("Create").typeScale(.marginal)
                    }
                    .foregroundStyle(Tokens.textSubdued)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
