import Foundation

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var details: String = ""
    var trackIDs: [String] = []
    var created = Date()
    var pinned = false
    /// A photo the user picked for the cover (ArtworkStore id) and its tint.
    var coverID: String?
    var coverTint: Tint?
}

/// Anything the library can list or open as a page.
enum LibraryItem: Hashable, Codable {
    case liked
    case playlist(UUID)
    case album(String)      // album key (lowercased name)
    case artist(String)     // primary artist name
    case genre(String)
}

enum RecentSearch: Hashable, Codable {
    case track(String)
    case item(LibraryItem)
}

struct RecentEntry: Codable, Hashable {
    var item: LibraryItem
    var date: Date
}

struct LibraryState: Codable {
    var playlists: [Playlist] = []
    var liked: [String: Date] = [:]
    var recents: [RecentEntry] = []
    var searches: [RecentSearch] = []
}

struct AlbumInfo: Identifiable, Hashable {
    var id: String { key }
    let key: String
    let name: String
    let artist: String
    let year: Int?
    let tracks: [Track]
    let added: Date
}

struct ArtistInfo: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let tracks: [Track]
    let albumKeys: [String]
}

struct GenreInfo: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let tracks: [Track]
}

struct SearchResults {
    var artists: [ArtistInfo] = []
    var albums: [AlbumInfo] = []
    var playlists: [Playlist] = []
    var tracks: [Track] = []
    var isEmpty: Bool { artists.isEmpty && albums.isEmpty && playlists.isEmpty && tracks.isEmpty }
}
