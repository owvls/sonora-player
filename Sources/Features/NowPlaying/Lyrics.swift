import SwiftUI
import AVFoundation

// MARK: - Loading

/// Lyrics for one song: timed lines (from an .lrc file or LRC-formatted
/// tags) or plain lines (unsynced tags). Nothing is fetched online; they come
/// from the user's own files.
struct Lyrics: Equatable {
    struct Line: Equatable, Identifiable {
        let id: Int
        let time: Double?
        let text: String
    }
    var lines: [Line]
    var synced: Bool { lines.first?.time != nil }
}

/// Writing credits read from the file's tags.
struct Credits: Equatable {
    var composers: [String] = []
    var lyricists: [String] = []
    var publisher: String?
}

@MainActor
final class LyricsStore: ObservableObject {
    static let shared = LyricsStore()
    private var lyricsCache: [String: Lyrics?] = [:]
    private var creditsCache: [String: Credits] = [:]

    func lyrics(for track: Track) async -> Lyrics? {
        if let hit = lyricsCache[track.id] { return hit }
        let url = track.url
        let result = await Task.detached(priority: .userInitiated) { await Self.loadLyrics(url) }.value
        lyricsCache[track.id] = result
        return result
    }

    func credits(for track: Track) async -> Credits {
        if let hit = creditsCache[track.id] { return hit }
        let url = track.url
        let result = await Task.detached(priority: .userInitiated) { await Self.loadCredits(url) }.value
        creditsCache[track.id] = result
        return result
    }

    nonisolated static func loadLyrics(_ url: URL) async -> Lyrics? {
        // 1. A sidecar .lrc next to the song.
        let lrc = url.deletingPathExtension().appendingPathExtension("lrc")
        if let text = try? String(contentsOf: lrc, encoding: .utf8), let l = parse(text) { return l }
        // 2. Lyrics embedded in the file's tags.
        let asset = AVURLAsset(url: url)
        var found: String?
        if let l = try? await asset.load(.lyrics), !l.isEmpty { found = l }
        if found == nil, let items = try? await asset.load(.metadata) {
            for item in items {
                let id = (item.identifier?.rawValue ?? "").lowercased()
                if id.contains("uslt") || id.contains("lyr"),
                   let v = try? await item.load(.stringValue), !v.isEmpty {
                    found = v
                    break
                }
            }
        }
        return found.flatMap(parse)
    }

    /// LRC ("[mm:ss.xx] text") or plain text, one line per line.
    nonisolated static func parse(_ text: String) -> Lyrics? {
        var timed: [(Double, String)] = []
        var plain: [String] = []
        let stamp = #/\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]/#
        for raw in text.components(separatedBy: .newlines) {
            let matches = raw.matches(of: stamp)
            if matches.isEmpty {
                let t = raw.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("[") && t.hasSuffix("]") { continue }  // [ar:...] style tags
                plain.append(t)
                continue
            }
            var body = raw
            for m in matches { body = body.replacingOccurrences(of: String(m.0), with: "") }
            body = body.trimmingCharacters(in: .whitespaces)
            for m in matches {
                let mm = Double(m.1) ?? 0
                let ss = Double(m.2.replacingOccurrences(of: ":", with: ".")) ?? 0
                timed.append((mm * 60 + ss, body))
            }
        }
        if !timed.isEmpty {
            let lines = timed.sorted { $0.0 < $1.0 }.enumerated()
                .map { Lyrics.Line(id: $0.offset, time: $0.element.0, text: $0.element.1) }
            return Lyrics(lines: lines)
        }
        while plain.first?.isEmpty == true { plain.removeFirst() }
        while plain.last?.isEmpty == true { plain.removeLast() }
        guard !plain.isEmpty else { return nil }
        return Lyrics(lines: plain.enumerated().map { Lyrics.Line(id: $0.offset, time: nil, text: $0.element) })
    }

    nonisolated static func loadCredits(_ url: URL) async -> Credits {
        var c = Credits()
        let asset = AVURLAsset(url: url)
        guard let items = try? await asset.load(.metadata) else { return c }
        for item in items {
            let id = (item.identifier?.rawValue ?? "").lowercased()
            guard let v = try? await item.load(.stringValue), !v.isEmpty else { continue }
            let names = v.components(separatedBy: CharacterSet(charactersIn: "/;,&"))
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if id.contains("tcom") || id.contains("composer") || id.contains("%a9wrt") || id.contains("©wrt") {
                c.composers += names
            } else if id.contains("text") || id.contains("lyricist") || id.contains("writer") {
                c.lyricists += names
            } else if id.contains("tpub") || id.contains("publisher") || id.contains("label") || id.contains("organization") {
                c.publisher = c.publisher ?? v
            }
        }
        c.composers = Array(NSOrderedSet(array: c.composers)) as? [String] ?? c.composers
        c.lyricists = Array(NSOrderedSet(array: c.lyricists)) as? [String] ?? c.lyricists
        return c
    }
}

extension Tint {
    /// The lyrics surface: a brighter, more saturated take on the cover.
    var lyrics: Color { color(lightness: 0.46, satScale: 1.25) }
}

// MARK: - Line colours

/// Sung lines are white, the rest wait in near-black;
/// unsynced lyrics are all white.
private func lineColor(_ line: Lyrics.Line, active: Int?) -> Color {
    guard let active else { return Tokens.textBase }
    return line.id <= active ? Tokens.textBase : Color.black.opacity(0.85)
}

private func activeLine(_ lyrics: Lyrics, at t: Double) -> Int? {
    guard lyrics.synced else { return nil }
    return lyrics.lines.last { ($0.time ?? 0) <= t + 0.15 }?.id ?? -1
}

// MARK: - Card under the player

struct LyricsCard: View {
    let track: Track
    @EnvironmentObject private var player: PlayerEngine
    @State private var lyrics: Lyrics?
    @State private var full = false

    var body: some View {
        Group {
            if let lyrics {
                let active = activeLine(lyrics, at: player.progress)
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Lyrics").typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                        Spacer()
                        ShareLink(item: lyricsText(lyrics)) { circle(.shareIos) }
                        Button { full = true } label: { circle(.fullscreen) }
                            .buttonStyle(PressableStyle())
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(window(lyrics, active: active)) { line in
                            Text(line.text.isEmpty ? "\u{266A}" : line.text)
                                .typeScale(.titleSmall)
                                .foregroundStyle(lineColor(line, active: active))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .animation(Tokens.Motion.productiveShort2, value: active)
                    .clipped()
                    Button { full = true } label: {
                        Text("Show lyrics")
                            .typeScale(.bodySmallBold)
                            .foregroundStyle(Tokens.textBase)
                            .padding(.horizontal, 16)
                            .frame(height: 32)
                            .background(Capsule().fill(Color.black.opacity(0.2)))
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(Tokens.Space.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(track.tint.lyrics))
                .contentShape(Rectangle())
                .onTapGesture { full = true }
                .fullScreenCover(isPresented: $full) { LyricsView(track: track, lyrics: lyrics) }
            }
        }
        .task(id: track.id) { lyrics = await LyricsStore.shared.lyrics(for: track) }
    }

    /// Eight lines around the current one.
    private func window(_ l: Lyrics, active: Int?) -> [Lyrics.Line] {
        let start = max(0, min((active ?? 0) - 1, l.lines.count - 8))
        return Array(l.lines[start..<min(l.lines.count, start + 8)])
    }

    private func circle(_ icon: Glyph.Icon) -> some View {
        Glyph(icon, size: 15)
            .foregroundStyle(Tokens.textBase)
            .frame(width: 36, height: 36)
            .background(Circle().fill(Color.black.opacity(0.2)))
    }
}

func lyricsText(_ l: Lyrics) -> String { l.lines.map(\.text).joined(separator: "\n") }

// MARK: - Full screen

struct LyricsView: View {
    let track: Track
    let lyrics: Lyrics
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var credits = Credits()
    @State private var userScrolling = false

    var body: some View {
        let active = activeLine(lyrics, at: player.progress)
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(lyrics.lines) { line in
                            Text(line.text.isEmpty ? "\u{266A}" : line.text)
                                .font(AppFont.title(28, weight: 700))
                                .foregroundStyle(lineColor(line, active: active))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                                .onTapGesture {
                                    if let t = line.time { player.seek(to: t) }
                                }
                        }
                        creditsBlock
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 40)
                    .animation(Tokens.Motion.productiveShort2, value: active)
                }
                .scrollIndicators(.hidden)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                             .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .onScrollPhaseChange { _, phase in userScrolling = phase == .interacting }
                .onChange(of: active) { _, a in
                    guard let a, a >= 0, !userScrolling else { return }
                    withAnimation(Tokens.Motion.generic(0.6)) { proxy.scrollTo(a, anchor: UnitPoint(x: 0, y: 0.3)) }
                }
            }
            controls
        }
        .background(track.tint.lyrics.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { credits = await LyricsStore.shared.credits(for: track) }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Glyph(.chevronDown, size: 20)
                    .frame(width: 44, height: 44, alignment: .leading)
            }
            Spacer()
            VStack(spacing: 2) {
                Text(track.title).typeScale(.bodySmallBold)
                Text(track.artist).typeScale(.bodySmall)
            }
            .lineLimit(1)
            Spacer()
            ShareLink(item: lyricsText(lyrics)) {
                Glyph(.more, size: 18)
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
        }
        .foregroundStyle(Tokens.textBase)
        .buttonStyle(.plain)
        .padding(.horizontal, Tokens.Space.gutter)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var creditsBlock: some View {
        let people = credits.composers.map { ($0, "Composer") } + credits.lyricists.map { ($0, "Lyricist") }
        if !people.isEmpty {
            Rectangle().fill(Color.black.opacity(0.15)).frame(height: 1).padding(.top, 24)
            Text("Written by").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase).padding(.top, 16)
            ForEach(Array(people.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.0).typeScale(.bodyMediumBold).foregroundStyle(Color.black.opacity(0.85))
                    Text(p.1).typeScale(.bodyMedium).foregroundStyle(Color.black.opacity(0.85))
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Scrubber(progress: player.progress, duration: player.duration) { player.seek(to: $0) }
            HStack {
                Spacer().frame(width: 44)
                Spacer()
                Button { player.togglePlayPause() } label: {
                    Glyph(player.isPlaying ? .pause : .play, size: 26)
                        .foregroundStyle(.black)
                        .offset(x: player.isPlaying ? 0 : 2)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(PlayerPressStyle())
                Spacer()
                ShareLink(item: track.url) {
                    Glyph(.shareIos, size: 20)
                        .foregroundStyle(Tokens.textBase)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }
}

// MARK: - Credits sheet

struct CreditsSheet: View {
    let track: Track
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var credits = Credits()

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text(track.title).typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                Text(track.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
            }
            .lineLimit(1)
            .padding(.top, 28)
            .padding(.bottom, 16)
            Rectangle().fill(Tokens.tintedBase).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Artist")
                    HStack {
                        person(track.primaryArtist, "Main Artist")
                        Spacer()
                        OutlinePill(title: "View") {
                            dismiss()
                            router.reveal(.artist(track.primaryArtist))
                        }
                    }
                    if !credits.composers.isEmpty || !credits.lyricists.isEmpty {
                        heading("Composition & Lyrics")
                        ForEach(credits.lyricists, id: \.self) { person($0, "Lyricist") }
                        ForEach(credits.composers, id: \.self) { person($0, "Composer") }
                    }
                    if let pub = credits.publisher {
                        heading("Sources")
                        Text(pub).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase).padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.bottom, 32)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet + 16)
        .preferredColorScheme(.dark)
        .task { credits = await LyricsStore.shared.credits(for: track) }
    }

    private func heading(_ t: String) -> some View {
        Text(t).typeScale(.titleSmall).foregroundStyle(Tokens.textBase).padding(.top, 20).padding(.bottom, 8)
    }

    private func person(_ name: String, _ role: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
            Text(role).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
        }
        .padding(.vertical, 8)
    }
}
