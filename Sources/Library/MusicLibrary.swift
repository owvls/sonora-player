import Foundation
import SwiftUI

@MainActor
final class MusicLibrary: ObservableObject {

    @Published private(set) var tracks: [Track] = []
    @Published private(set) var albums: [AlbumInfo] = []
    @Published private(set) var artists: [ArtistInfo] = []
    @Published private(set) var genres: [GenreInfo] = []
    @Published private(set) var state = LibraryState()
    @Published private(set) var isScanning = false

    private var byID: [String: Track] = [:]
    private var albumByKey: [String: AlbumInfo] = [:]
    private var artistByName: [String: ArtistInfo] = [:]

    nonisolated static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "alac", "caf", "m4b", "mp4", "opus",
    ]

    nonisolated static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private static var supportURL: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sonora", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var tracksURL: URL { Self.supportURL.appendingPathComponent("tracks.json") }
    private var stateURL: URL { Self.supportURL.appendingPathComponent("state.json") }

    var profileName: String { UserDefaults.standard.string(forKey: "profileName") ?? "Me" }

    init() {
        if let data = try? Data(contentsOf: stateURL),
           let s = try? JSONDecoder().decode(LibraryState.self, from: data) {
            state = s
        }
        // Show the last known library instantly; the scan reconciles it after.
        if let data = try? Data(contentsOf: tracksURL),
           let cached = try? JSONDecoder().decode([Track].self, from: data) {
            apply(cached)
        }
    }

    func track(_ id: String) -> Track? { byID[id] }
    func album(_ key: String) -> AlbumInfo? { albumByKey[key] }
    func artist(_ name: String) -> ArtistInfo? { artistByName[name] }
    func playlist(_ id: UUID) -> Playlist? { state.playlists.first { $0.id == id } }

    // MARK: Scanning

    private struct FoundFile: Sendable {
        let rel: String
        let url: URL
        let size: Int64
        let modified: Date
    }

    nonisolated private static func listAudioFiles() -> [FoundFile] {
        let fm = FileManager.default
        let root = documentsURL.resolvingSymlinksInPath()
        let rootPath = root.path
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return []
        }
        var out: [FoundFile] = []
        while let url = walker.nextObject() as? URL {
            guard audioExtensions.contains(url.pathExtension.lowercased()) else { continue }
            let v = try? url.resourceValues(forKeys: Set(keys))
            guard v?.isRegularFile == true else { continue }
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(rootPath + "/") else { continue }
            out.append(FoundFile(
                rel: String(path.dropFirst(rootPath.count + 1)),
                url: url,
                size: Int64(v?.fileSize ?? 0),
                modified: v?.contentModificationDate ?? .distantPast
            ))
        }
        return out
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        let found = await Task.detached(priority: .userInitiated) { Self.listAudioFiles() }.value

        var result: [Track] = []
        var toRead: [(FoundFile, Date)] = []
        for f in found {
            if let old = byID[f.rel], old.fileSize == f.size, old.modified == f.modified {
                result.append(old)
            } else {
                toRead.append((f, byID[f.rel]?.added ?? Date()))
            }
        }

        // Read new or changed files four at a time.
        var start = 0
        while start < toRead.count {
            let batch = Array(toRead[start..<min(start + 4, toRead.count)])
            start += 4
            let read = await withTaskGroup(of: Track.self) { group -> [Track] in
                for (f, added) in batch {
                    group.addTask {
                        await TrackReader.read(relativePath: f.rel, url: f.url, fileSize: f.size,
                                               modified: f.modified, added: added)
                    }
                }
                var out: [Track] = []
                for await t in group { out.append(t) }
                return out
            }
            result.append(contentsOf: read)
            // Show progress on big first imports instead of a long blank wait.
            if toRead.count > 8 { apply(result) }
        }

        let live = Set(result.map(\.id))
        for gone in byID.keys where !live.contains(gone) {
            ArtworkStore.shared.remove(gone)
        }

        apply(result)
        saveTracks()
    }

    private func apply(_ list: [Track]) {
        tracks = list.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        byID = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        let albumGroups = Dictionary(grouping: tracks.filter { !$0.album.isEmpty }, by: \.albumKey)
        albums = albumGroups.map { key, ts in
            let sorted = ts.sorted { ($0.trackNumber ?? 999, $0.title) < ($1.trackNumber ?? 999, $1.title) }
            let artist = Dictionary(grouping: ts, by: \.primaryArtist)
                .max { $0.value.count < $1.value.count }?.key ?? ""
            return AlbumInfo(
                key: key,
                name: ts[0].album,
                artist: artist,
                year: ts.compactMap(\.year).max(),
                tracks: sorted,
                added: ts.map(\.added).max() ?? .distantPast
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        albumByKey = Dictionary(albums.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })

        artists = Dictionary(grouping: tracks, by: \.primaryArtist)
            .map { name, ts in
                ArtistInfo(name: name, tracks: ts, albumKeys: Array(Set(ts.map(\.albumKey).filter { !$0.isEmpty })))
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        artistByName = Dictionary(artists.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

        genres = Dictionary(grouping: tracks.filter { $0.genre != nil }, by: { $0.genre ?? "" })
            .map { GenreInfo(name: $0.key, tracks: $0.value) }
            .sorted { $0.tracks.count > $1.tracks.count }
    }

    private func saveTracks() {
        if let data = try? JSONEncoder().encode(tracks) {
            try? data.write(to: tracksURL, options: .atomic)
        }
    }

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    // MARK: Import / delete

    /// Copy picked files (or whole folders) into Documents, then rescan.
    func importFiles(_ urls: [URL]) async {
        let fm = FileManager.default
        for src in urls {
            let scoped = src.startAccessingSecurityScopedResource()
            defer { if scoped { src.stopAccessingSecurityScopedResource() } }
            // Files already inside our Documents (Files app "move here") need no copy.
            if src.resolvingSymlinksInPath().path.hasPrefix(Self.documentsURL.resolvingSymlinksInPath().path) { continue }
            let dst = Self.uniqueDestination(for: src.lastPathComponent)
            try? fm.copyItem(at: src, to: dst)
        }
        await scan()
    }

    private static func uniqueDestination(for name: String) -> URL {
        let fm = FileManager.default
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var dst = documentsURL.appendingPathComponent(name)
        var n = 2
        while fm.fileExists(atPath: dst.path) {
            dst = documentsURL.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return dst
    }

    func delete(_ track: Track) async {
        try? FileManager.default.removeItem(at: track.url)
        ArtworkStore.shared.remove(track.id)
        await scan()
    }

    // MARK: Likes

    func isLiked(_ id: String) -> Bool { state.liked[id] != nil }

    func toggleLike(_ id: String) {
        if state.liked[id] != nil { state.liked[id] = nil } else { state.liked[id] = Date() }
        saveState()
    }

    var likedTracks: [Track] {
        state.liked.sorted { $0.value > $1.value }.compactMap { byID[$0.key] }
    }

    // MARK: Playlists

    @discardableResult
    func createPlaylist(named name: String, with ids: [String] = []) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Playlist(name: trimmed.isEmpty ? "My playlist #\(state.playlists.count + 1)" : trimmed, trackIDs: ids)
        state.playlists.append(p)
        noteRecent(.playlist(p.id))
        saveState()
        return p
    }

    func contains(_ id: String, in playlistID: UUID) -> Bool {
        playlist(playlistID)?.trackIDs.contains(id) ?? false
    }

    func add(_ ids: [String], to playlistID: UUID) {
        guard let i = state.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        for id in ids where !state.playlists[i].trackIDs.contains(id) {
            state.playlists[i].trackIDs.append(id)
        }
        saveState()
    }

    func remove(_ id: String, from playlistID: UUID) {
        guard let i = state.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        state.playlists[i].trackIDs.removeAll { $0 == id }
        saveState()
    }

    func update(_ playlist: Playlist) {
        guard let i = state.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        state.playlists[i] = playlist
        saveState()
    }

    func deletePlaylist(_ id: UUID) {
        state.playlists.removeAll { $0.id == id }
        state.recents.removeAll { $0.item == .playlist(id) }
        saveState()
    }

    func togglePin(_ id: UUID) {
        guard let i = state.playlists.firstIndex(where: { $0.id == id }) else { return }
        state.playlists[i].pinned.toggle()
        saveState()
    }

    // MARK: Recents

    func noteRecent(_ item: LibraryItem) {
        state.recents.removeAll { $0.item == item }
        state.recents.insert(RecentEntry(item: item, date: Date()), at: 0)
        if state.recents.count > 60 { state.recents.removeLast(state.recents.count - 60) }
        saveState()
    }

    func lastPlayed(_ item: LibraryItem) -> Date? {
        state.recents.first { $0.item == item }?.date
    }

    var recentItems: [LibraryItem] {
        state.recents.map(\.item).filter(exists)
    }

    // MARK: Search history

    func noteSearch(_ s: RecentSearch) {
        state.searches.removeAll { $0 == s }
        state.searches.insert(s, at: 0)
        if state.searches.count > 30 { state.searches.removeLast() }
        saveState()
    }

    func removeSearch(_ s: RecentSearch) {
        state.searches.removeAll { $0 == s }
        saveState()
    }

    func clearSearches() {
        state.searches.removeAll()
        saveState()
    }

    func search(_ query: String) -> SearchResults {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return SearchResults() }
        func hit(_ s: String) -> Bool { s.localizedStandardContains(q) }
        return SearchResults(
            artists: artists.filter { hit($0.name) },
            albums: albums.filter { hit($0.name) || hit($0.artist) },
            playlists: state.playlists.filter { hit($0.name) },
            tracks: tracks.filter { hit($0.title) || hit($0.artist) || hit($0.album) }
        )
    }

    // MARK: Items

    func exists(_ item: LibraryItem) -> Bool {
        switch item {
        case .liked: return true
        case .playlist(let id): return playlist(id) != nil
        case .album(let key): return albumByKey[key] != nil
        case .artist(let name): return artistByName[name] != nil
        case .genre(let g): return genres.contains { $0.name == g }
        }
    }

    func title(_ item: LibraryItem) -> String {
        switch item {
        case .liked: return "Favorites"
        case .playlist(let id): return playlist(id)?.name ?? "Playlist"
        case .album(let key): return albumByKey[key]?.name ?? "Album"
        case .artist(let name): return name
        case .genre(let g): return g
        }
    }

    func subtitle(_ item: LibraryItem) -> String {
        switch item {
        case .liked:
            return "Playlist • \(state.liked.count) songs"
        case .playlist:
            return "Playlist • \(profileName)"
        case .album(let key):
            return "Album • \(albumByKey[key]?.artist ?? "")"
        case .artist:
            return "Artist"
        case .genre(let g):
            return "Genre • \(genres.first { $0.name == g }?.tracks.count ?? 0) songs"
        }
    }

    func kind(_ item: LibraryItem) -> String {
        switch item {
        case .liked, .playlist: return "Playlist"
        case .album: return "Album"
        case .artist: return "Artist"
        case .genre: return "Genre"
        }
    }

    /// Similar songs for a radio station, best matches first: same artist,
    /// then same genre, then same album era, then anything, each group
    /// shuffled so two stations from the same song differ.
    func radio(for seed: Track, limit: Int = 50) -> [Track] {
        var picked: [Track] = []
        var seen: Set<String> = [seed.id]
        func take(_ list: [Track]) {
            for t in list.shuffled() where !seen.contains(t.id) && picked.count < limit {
                seen.insert(t.id); picked.append(t)
            }
        }
        take(tracks.filter { $0.primaryArtist == seed.primaryArtist })
        if let g = seed.genre { take(tracks.filter { $0.genre == g }) }
        if let y = seed.year { take(tracks.filter { $0.year.map { abs($0 - y) <= 3 } ?? false }) }
        take(tracks)
        // Interleave so one artist doesn't hog the start.
        var byArtist: [String: [Track]] = [:]
        var order: [String] = []
        for t in picked {
            if byArtist[t.primaryArtist] == nil { order.append(t.primaryArtist) }
            byArtist[t.primaryArtist, default: []].append(t)
        }
        var out: [Track] = []
        while out.count < picked.count {
            for a in order {
                if var l = byArtist[a], !l.isEmpty { out.append(l.removeFirst()); byArtist[a] = l }
            }
        }
        return out
    }

    func tracks(_ item: LibraryItem) -> [Track] {
        switch item {
        case .liked: return likedTracks
        case .playlist(let id): return playlist(id)?.trackIDs.compactMap { byID[$0] } ?? []
        case .album(let key): return albumByKey[key]?.tracks ?? []
        case .artist(let name):
            return (artistByName[name]?.tracks ?? []).sorted { ($0.year ?? 0, $0.album, $0.trackNumber ?? 0) > ($1.year ?? 0, $1.album, $1.trackNumber ?? 0) }
        case .genre(let g): return genres.first { $0.name == g }?.tracks ?? []
        }
    }

    /// Up to four tracks from different albums, for the 2x2 mosaic a playlist
    /// gets when it has no cover of its own.
    func coverTracks(_ item: LibraryItem) -> [Track] {
        var seen = Set<String>()
        var out: [Track] = []
        for t in tracks(item) where t.hasArtwork {
            let key = t.album.isEmpty ? t.id : t.albumKey
            if seen.insert(key).inserted { out.append(t) }
            if out.count == 4 { break }
        }
        return out
    }

    func tint(_ item: LibraryItem) -> Tint {
        if case .liked = item { return .liked }
        if case .playlist(let id) = item, let t = playlist(id)?.coverTint { return t }
        // Most saturated cover wins, which is how a mosaic of mostly-muted
        // covers still lands on its one strong colour.
        return coverTracks(item).map(\.tint).max { $0.sat < $1.sat } ?? .neutral
    }

    func isPinned(_ item: LibraryItem) -> Bool {
        switch item {
        case .liked: return true
        case .playlist(let id): return playlist(id)?.pinned ?? false
        default: return false
        }
    }

    /// Everything the Library tab lists.
    var libraryItems: [LibraryItem] {
        [.liked]
            + state.playlists.map { LibraryItem.playlist($0.id) }
            + albums.map { LibraryItem.album($0.key) }
            + artists.map { LibraryItem.artist($0.name) }
    }

    func added(_ item: LibraryItem) -> Date {
        switch item {
        case .liked: return .distantFuture
        case .playlist(let id): return playlist(id)?.created ?? .distantPast
        case .album(let key): return albumByKey[key]?.added ?? .distantPast
        case .artist(let name): return artistByName[name]?.tracks.map(\.added).max() ?? .distantPast
        case .genre: return .distantPast
        }
    }
}
