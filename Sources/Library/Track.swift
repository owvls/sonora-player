import Foundation
import AVFoundation
import UIKit

struct Track: Identifiable, Hashable, Codable {
    /// Path relative to Documents. Stable as long as the file isn't moved.
    let id: String
    var title: String
    var artist: String
    var album: String
    var genre: String?
    var year: Int?
    var trackNumber: Int?
    var duration: Double
    var hasArtwork: Bool
    var tint: Tint
    var fileSize: Int64
    var modified: Date
    var added: Date

    var url: URL { MusicLibrary.documentsURL.appendingPathComponent(id) }
    var format: String { (id as NSString).pathExtension.uppercased() }
    var isLossless: Bool { ["FLAC", "WAV", "AIF", "AIFF", "CAF"].contains(format) }
    var albumKey: String { album.lowercased() }

    /// "A, B & C feat. D" -> "A", so a song with guests still files under its artist.
    var primaryArtist: String {
        var name = artist
        for sep in [" feat. ", " feat ", " ft. ", " featuring ", ", ", " & ", " x ", " / ", "; "] {
            if let r = name.range(of: sep, options: .caseInsensitive) {
                name = String(name[..<r.lowerBound])
            }
        }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? artist : trimmed
    }

    var qualityLabel: String {
        if isLossless { return "Lossless" }
        guard duration > 0, fileSize > 0 else { return format }
        let kbps = Int((Double(fileSize) * 8 / duration / 1000).rounded())
        let nominal = [96, 128, 160, 192, 256, 320].min { abs($0 - kbps) < abs($1 - kbps) } ?? kbps
        return "\(format) · \(abs(nominal - kbps) < 24 ? nominal : kbps) kbps"
    }

    static func == (a: Track, b: Track) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum TrackReader {

    /// Everything the UI shows comes out of the file itself, so songs dropped in
    /// through Files or the Apple Devices app on a PC show up properly with no
    /// tagging step. Runs off the main thread.
    static func read(relativePath: String, url: URL, fileSize: Int64, modified: Date, added: Date) async -> Track {
        let asset = AVURLAsset(url: url)
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        var title = fallbackTitle
        var artist = "Unknown Artist"
        var album = ""
        var genre: String?
        var year: Int?
        var trackNumber: Int?
        var duration: Double = 0
        var artData: Data?

        if let d = try? await asset.load(.duration), d.seconds.isFinite {
            duration = d.seconds
        }

        var items: [AVMetadataItem] = (try? await asset.load(.commonMetadata)) ?? []
        if let all = try? await asset.load(.metadata) { items += all }

        for item in items {
            if let key = item.commonKey {
                switch key {
                case .commonKeyTitle:
                    if title == fallbackTitle, let v = try? await item.load(.stringValue), !v.isEmpty { title = v }
                case .commonKeyArtist, .commonKeyAuthor:
                    if artist == "Unknown Artist", let v = try? await item.load(.stringValue), !v.isEmpty { artist = v }
                case .commonKeyAlbumName:
                    if album.isEmpty, let v = try? await item.load(.stringValue), !v.isEmpty { album = v }
                case .commonKeyArtwork:
                    if artData == nil, let d = try? await item.load(.dataValue) { artData = d }
                case .commonKeyCreationDate:
                    if year == nil, let v = try? await item.load(.stringValue) { year = parseYear(v) }
                default:
                    break
                }
            }

            // Format-specific tags (ID3, iTunes atoms, Vorbis comments) have no
            // common key, so match on the identifier text instead.
            let ident = (item.identifier?.rawValue ?? "").lowercased()
            if genre == nil, ident.contains("genre") || ident.hasSuffix("/tcon") || ident.contains("%a9gen") || ident.hasSuffix("/gnre") {
                if let v = try? await item.load(.stringValue) { genre = cleanGenre(v) }
            }
            if year == nil, ident.contains("year") || ident.contains("date") || ident.hasSuffix("/tyer") || ident.hasSuffix("/tdrc") || ident.contains("%a9day") {
                if let v = try? await item.load(.stringValue) { year = parseYear(v) }
            }
            if trackNumber == nil, ident.contains("tracknumber") || ident.hasSuffix("/trck") || ident.hasSuffix("/trkn") {
                if let n = try? await item.load(.numberValue) {
                    trackNumber = n.intValue
                } else if let s = try? await item.load(.stringValue) {
                    trackNumber = Int(s.split(separator: "/").first ?? "")
                } else if let d = try? await item.load(.dataValue), d.count >= 4 {
                    trackNumber = Int(d[d.startIndex + 3])
                }
                if trackNumber == 0 { trackNumber = nil }
            }
        }

        // No embedded art: fall back to a cover image sitting next to the file.
        if artData == nil {
            let dir = url.deletingLastPathComponent()
            for name in ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "front.jpg", "Cover.jpg", "Folder.jpg"] {
                if let d = try? Data(contentsOf: dir.appendingPathComponent(name)) { artData = d; break }
            }
        }

        var hasArtwork = false
        var tint = Tint.neutral
        if let artData, let thumb = ArtworkStore.shared.store(artData, for: relativePath) {
            hasArtwork = true
            tint = TintExtractor.tint(from: thumb)
        }

        return Track(
            id: relativePath,
            title: title,
            artist: artist,
            album: album,
            genre: genre,
            year: year,
            trackNumber: trackNumber,
            duration: duration,
            hasArtwork: hasArtwork,
            tint: tint,
            fileSize: fileSize,
            modified: modified,
            added: added
        )
    }

    private static func parseYear(_ s: String) -> Int? {
        guard let r = s.range(of: #"(19|20)\d{2}"#, options: .regularExpression) else { return nil }
        return Int(s[r])
    }

    /// ID3v1 numeric genres come through as "(17)"; drop those rather than guess.
    private static func cleanGenre(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s.hasPrefix("(") || Int(s) != nil { return nil }
        return s.split(separator: ";").first.map { String($0).trimmingCharacters(in: .whitespaces) }
    }
}
