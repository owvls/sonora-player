import SwiftUI

enum AppTab: Hashable, CaseIterable {
    case home, search, library
}

struct TrackMenuRequest: Identifiable {
    let id = UUID()
    let track: Track
    var playlistID: UUID?
}

struct PlaylistPickRequest: Identifiable {
    let id = UUID()
    let trackIDs: [String]
}

/// Which tab is up, each tab's navigation stack, and every overlay.
@MainActor
final class Router: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var paths: [AppTab: [LibraryItem]] = [:]
    /// Bumped when the current tab is tapped again at its root: scroll to top.
    @Published var scrollToTop: [AppTab: Int] = [:]

    @Published var nowPlayingOpen = false
    @Published var queueOpen = false
    @Published var createOpen = false
    @Published var importing = false
    @Published var profileOpen = false

    @Published var trackMenu: TrackMenuRequest?
    @Published var addToPlaylist: PlaylistPickRequest?
    @Published var newPlaylist: PlaylistPickRequest?

    func select(_ t: AppTab) {
        createOpen = false
        if tab == t {
            if paths[t]?.isEmpty ?? true {
                scrollToTop[t, default: 0] += 1  // at root: scroll to top
            } else {
                withAnimation { paths[t] = [] }  // second tap pops to root
            }
        } else {
            tab = t
        }
    }

    func open(_ item: LibraryItem) {
        paths[tab, default: []].append(item)
    }

    /// From the player or a sheet: close the overlays, then show the page.
    func reveal(_ item: LibraryItem) {
        trackMenu = nil
        createOpen = false
        if nowPlayingOpen { closeNowPlaying() }
        open(item)
    }

    func openNowPlaying() {
        withAnimation(Tokens.Motion.open) { nowPlayingOpen = true }
    }

    func closeNowPlaying() {
        withAnimation(Tokens.Motion.close) { nowPlayingOpen = false }
    }
}
