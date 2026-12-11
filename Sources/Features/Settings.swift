import SwiftUI

// MARK: - Settings root

/// Full-page settings: circular back button,
/// centred bold title, rows of icon / title / summary / chevron.
struct SettingsView: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @AppStorage("profileName") private var name = "Me"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    NavigationLink { ProfileSettings() } label: {
                        SettingsRow(icon: .userCircle, title: "Profile", summary: "\(name) \u{2022} Name")
                    }
                    NavigationLink { PlaybackSettings() } label: {
                        SettingsRow(icon: .volume, title: "Playback", summary: "Gapless playback \u{2022} Autoplay")
                    }
                    NavigationLink { LibrarySettings() } label: {
                        SettingsRow(icon: .downloaded, title: "Your library",
                                    summary: "Import songs \u{2022} Rescan")
                    }
                    NavigationLink { AboutSettings() } label: {
                        SettingsRow(icon: .info, title: "About", summary: "Version \u{2022} Storage")
                    }
                }
                .padding(.top, 8)
            }
            .settingsChrome("Settings") { dismiss() }
        }
        .tint(Tokens.textBase)
        .preferredColorScheme(.dark)
    }
}

struct SettingsRow: View {
    let icon: Glyph.Icon
    let title: String
    let summary: String

    var body: some View {
        HStack(spacing: 16) {
            Glyph(icon, size: 24)
                .foregroundStyle(Tokens.textBase)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                Text(summary).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued).lineLimit(1)
            }
            Spacer()
            Glyph(.chevronRight, size: 16)
                .foregroundStyle(Tokens.textSubdued)
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .frame(height: 60)
        .contentShape(Rectangle())
    }
}

extension View {
    /// Back button in a dark circle, bold centred title, hairline under the bar.
    func settingsChrome(_ title: String, back: (() -> Void)? = nil) -> some View {
        modifier(SettingsChrome(title: title, back: back))
    }
}

private struct SettingsChrome: ViewModifier {
    let title: String
    var back: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .background(Tokens.backgroundBase)
            .navigationBarBackButtonHidden()
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Tokens.backgroundBase, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { (back ?? { dismiss() })() } label: {
                        Glyph(.chevronLeft, size: 18)
                            .foregroundStyle(Tokens.textBase)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Tokens.elevatedBase))
                    }
                    .buttonStyle(PressableStyle())
                }
                ToolbarItem(placement: .principal) {
                    Text(title).typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                }
            }
    }
}

// MARK: - Building blocks for setting pages

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .typeScale(.titleSmall)
                .foregroundStyle(Tokens.textBase)
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.top, 24)
                .padding(.bottom, 8)
            content
            Rectangle().fill(Tokens.tintedBase).frame(height: 1).padding(.top, 16)
        }
    }
}

struct SettingsToggle: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                Text(detail).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn).labelsHidden().tint(Tokens.essentialAccent)
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .padding(.vertical, 12)
    }
}

struct SettingsChoice: View {
    let title: String
    var detail: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                    if let detail {
                        Text(detail).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 8)
                if selected {
                    Glyph(.check, size: 20)
                        .foregroundStyle(Tokens.essentialAccent)
                }
            }
            .padding(.horizontal, Tokens.Space.gutter)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle())
    }
}

// MARK: - Playback

struct PlaybackSettings: View {
    @EnvironmentObject private var player: PlayerEngine
    @AppStorage("settings.gapless") private var gapless = true
    @AppStorage("settings.crossfade") private var crossfade = 0.0
    @AppStorage("settings.autoplay") private var autoplay = true
    @AppStorage("settings.mono") private var mono = false
    @AppStorage("settings.smartShuffle") private var smartShuffle = true
    @AppStorage("settings.shuffleStyle") private var shuffleStyle = "fewer"
    @AppStorage("settings.normalize") private var normalize = true
    @AppStorage("settings.volumeLevel") private var volumeLevel = "normal"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsSection(title: "Track transitions") {
                    SettingsToggle(title: "Gapless playback",
                                   detail: "Removes any gaps or pauses that may occur in between tracks.",
                                   isOn: $gapless)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Crossfade").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                        Text("Adjust the length of fading and overlap in between tracks.")
                            .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        HStack(spacing: 12) {
                            Text(crossfade < 0.5 ? "0 sec" : "\(Int(crossfade.rounded())) sec")
                                .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                                .monospacedDigit()
                                .frame(width: 44, alignment: .leading)
                            Slider(value: $crossfade, in: 0...12, step: 1)
                                .tint(Tokens.essentialAccent)
                            Text("12 sec").typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                        }
                        .padding(.top, 10)
                    }
                    .padding(.horizontal, Tokens.Space.gutter)
                    .padding(.vertical, 12)
                }

                SettingsSection(title: "Listening controls") {
                    SettingsToggle(title: "Autoplay",
                                   detail: "Similar songs will play when what you\u{2019}re listening to ends.",
                                   isOn: $autoplay)
                    SettingsToggle(title: "Mono audio",
                                   detail: "Left and right speakers play the same audio.",
                                   isOn: $mono)
                    SettingsToggle(title: "Include Smart Shuffle in play modes",
                                   detail: "Turning this off removes the Smart Shuffle option. You can still play in order or shuffle.",
                                   isOn: $smartShuffle)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Shuffle").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                        Text("Pick your preferred shuffle style.")
                            .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                    }
                    .padding(.horizontal, Tokens.Space.gutter)
                    .padding(.top, 12)
                    SettingsChoice(title: "Fewer repeats",
                                   detail: "Randomizes while remembering recent plays, so songs you just heard are less likely to come back soon.",
                                   selected: shuffleStyle == "fewer") { shuffleStyle = "fewer" }
                    SettingsChoice(title: "Standard",
                                   detail: "Every song has an equal shot, even if that means you hear some more often than others.",
                                   selected: shuffleStyle == "standard") { shuffleStyle = "standard" }
                }

                SettingsSection(title: "Volume controls") {
                    SettingsToggle(title: "Volume normalization",
                                   detail: "Sets the same loudness level for all tracks.",
                                   isOn: $normalize)
                    if normalize {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Volume level").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                            Text("Adjust the volume for your environment.")
                                .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                            Label { Text("A loud volume level may reduce audio quality.") } icon: { Glyph(.info, size: 14) }
                                .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                                .padding(.top, 6)
                        }
                        .padding(.horizontal, Tokens.Space.gutter)
                        .padding(.top, 12)
                        ForEach([("quiet", "Quiet"), ("normal", "Normal"), ("loud", "Loud")], id: \.0) { key, title in
                            SettingsChoice(title: title, selected: volumeLevel == key) { volumeLevel = key }
                        }
                    }
                    NavigationLink { EqualizerView() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Equalizer").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                                Text("Adjust different frequencies to enhance your audio experience.")
                                    .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            Glyph(.chevronRight, size: 20).foregroundStyle(Tokens.textSubdued)
                        }
                        .padding(.horizontal, Tokens.Space.gutter)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MenuRowStyle())
                }
            }
            .padding(.bottom, 40)
        }
        .settingsChrome("Playback")
        .onChange(of: gapless) { _, _ in player.reloadSettings() }
        .onChange(of: crossfade) { _, _ in player.reloadSettings() }
        .onChange(of: mono) { _, _ in player.reloadSettings() }
        .onChange(of: normalize) { _, _ in player.reloadSettings() }
        .onChange(of: volumeLevel) { _, _ in player.reloadSettings() }
        .animation(Tokens.Motion.productiveShort2, value: normalize)
    }
}

// MARK: - Equalizer

struct EqPreset: Identifiable {
    let name: String
    let gains: [Float]
    var id: String { name }

    static let all: [EqPreset] = [
        .init(name: "Acoustic", gains: [4.5, 3.5, 1, 2, 3, 2.5]),
        .init(name: "Bass Booster", gains: [5.5, 4, 1.5, 0, 0, 0]),
        .init(name: "Bass Reducer", gains: [-5.5, -4, -1.5, 0, 0, 0]),
        .init(name: "Classical", gains: [4.5, 3.5, -1.5, -1.5, 2, 4]),
        .init(name: "Dance", gains: [3.5, 6, 2.5, 0, 4, 2]),
        .init(name: "Deep", gains: [4.5, 3, 1.5, 0.5, -2.5, -4.5]),
        .init(name: "Electronic", gains: [4, 3.5, -1, 1.5, 0.5, 4.5]),
        .init(name: "Flat", gains: [0, 0, 0, 0, 0, 0]),
        .init(name: "Hip-Hop", gains: [5, 4, 1, -1, 1, 3]),
        .init(name: "Jazz", gains: [4, 3, -1.5, -1.5, 1.5, 3.5]),
        .init(name: "Latin", gains: [4.5, 3, 0, -1.5, -1.5, 4.5]),
        .init(name: "Loudness", gains: [6, 4, 0, -1, -2, 1.5]),
        .init(name: "Lounge", gains: [-3, -1.5, 3.5, 1.5, -1.5, 2]),
        .init(name: "Piano", gains: [3, 2, 0, 2.5, 3.5, 3.5]),
        .init(name: "Pop", gains: [-1.5, -1, 2, 4, 1.5, -1.5]),
        .init(name: "R&B", gains: [2.5, 7, 2, -2, 2.5, 3]),
        .init(name: "Rock", gains: [5, 4, -0.5, -0.5, 2.5, 4]),
        .init(name: "Small Speakers", gains: [5.5, 4, 2.5, 1.5, 0, -4]),
        .init(name: "Spoken Word", gains: [-3.5, -0.5, 2, 3.5, 3.5, 0]),
        .init(name: "Treble Booster", gains: [0, 0, 0, 1, 3, 5.5]),
        .init(name: "Treble Reducer", gains: [0, 0, 0, -1, -3, -5.5]),
        .init(name: "Vocal Booster", gains: [-1.5, -3, 2, 3.5, 3, -1.5]),
    ]
}

struct EqualizerView: View {
    @EnvironmentObject private var player: PlayerEngine
    @AppStorage("settings.eq.on") private var on = false
    @AppStorage("settings.eq.preset") private var preset = "Flat"
    @State private var gains: [Double] = (UserDefaults.standard.array(forKey: "settings.eq.gains") as? [Double]) ?? Array(repeating: 0, count: 6)

    private let labels = ["60 Hz", "150 Hz", "400 Hz", "1 kHz", "2.4 kHz", "15 kHz"]
    private let range = 12.0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                graph
                    .frame(height: 260)
                    .padding(.top, 24)
                    .padding(.horizontal, Tokens.Space.gutter)
                    .opacity(on ? 1 : 0.6)
                HStack {
                    Text("Equalizer").typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                    Spacer()
                    Toggle("", isOn: $on).labelsHidden().tint(Tokens.essentialAccent)
                }
                .padding(.horizontal, Tokens.Space.gutter)
                .padding(.vertical, 16)
                ForEach(EqPreset.all) { p in
                    Button {
                        preset = p.name
                        gains = p.gains.map(Double.init)
                        on = true
                        save()
                    } label: {
                        HStack {
                            Text(p.name).typeScale(.bodyMedium)
                                .foregroundStyle(preset == p.name ? Tokens.essentialAccent : Tokens.textBase)
                            Spacer()
                        }
                        .padding(.horizontal, Tokens.Space.gutter)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MenuRowStyle())
                }
            }
            .padding(.bottom, 40)
        }
        .settingsChrome("Equalizer")
        .onChange(of: on) { _, _ in save() }
    }

    private func save() {
        UserDefaults.standard.set(gains, forKey: "settings.eq.gains")
        player.reloadSettings()
    }

    /// Six draggable points on an accent line with a fading fill beneath.
    private var graph: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 36
            let xs = (0..<6).map { CGFloat($0) / 5 * (w - 24) + 12 }
            let y: (Double) -> CGFloat = { CGFloat((range - $0) / (2 * range)) * h }
            ZStack(alignment: .topLeading) {
                // grid
                ForEach(0..<6, id: \.self) { i in
                    Rectangle().fill(Color.white.opacity(0.05)).frame(width: 1, height: h).offset(x: xs[i])
                }
                Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1).offset(y: h / 2)
                // fill + line
                Path { p in
                    p.move(to: CGPoint(x: xs[0], y: h))
                    for i in 0..<6 { p.addLine(to: CGPoint(x: xs[i], y: y(gains[i]))) }
                    p.addLine(to: CGPoint(x: xs[5], y: h))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Tokens.essentialAccent.opacity(0.35), Tokens.essentialAccent.opacity(0.05)],
                                     startPoint: .top, endPoint: .bottom))
                Path { p in
                    p.move(to: CGPoint(x: xs[0], y: y(gains[0])))
                    for i in 1..<6 { p.addLine(to: CGPoint(x: xs[i], y: y(gains[i]))) }
                }
                .stroke(Tokens.essentialAccent, lineWidth: 4)
                ForEach(0..<6, id: \.self) { i in
                    Circle().fill(Color.white)
                        .frame(width: 22, height: 22)
                        .position(x: xs[i], y: y(gains[i]))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { v in
                                    let gain = range - Double(v.location.y / h) * 2 * range
                                    gains[i] = (min(max(gain, -range), range) * 2).rounded() / 2
                                    preset = "Custom"
                                    on = true
                                }
                                .onEnded { _ in save() }
                        )
                    Text(labels[i])
                        .typeScale(.marginal)
                        .foregroundStyle(Tokens.textBase)
                        .fixedSize()
                        .position(x: xs[i], y: h + 22)
                }
            }
        }
    }
}

// MARK: - Profile / library / about

struct ProfileSettings: View {
    @AppStorage("profileName") private var name = "Me"
    var body: some View {
        VStack(spacing: 24) {
            Avatar(size: 96).padding(.top, 32)
            TextField("Your name", text: $name)
                .typeScale(.titleSmall)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .settingsChrome("Profile")
    }
}

struct LibrarySettings: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsChoice(title: "Import songs", detail: "Pick audio files or folders from Files.", selected: false) {
                    router.profileOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { router.importing = true }
                }
                SettingsChoice(title: library.isScanning ? "Scanning\u{2026}" : "Rescan library",
                               detail: "Pick up songs copied in from a computer.", selected: false) {
                    Task { await library.scan() }
                }
                Text("You can also copy files in from a computer: Apple Devices (Windows) or Finder (Mac) \u{2192} your iPhone \u{2192} Files \u{2192} Sonora.")
                    .typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                    .padding(Tokens.Space.gutter)
            }
        }
        .settingsChrome("Your library")
    }
}

struct AboutSettings: View {
    @EnvironmentObject private var library: MusicLibrary
    var body: some View {
        let bytes = library.tracks.reduce(Int64(0)) { $0 + $1.fileSize }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                info("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                info("Songs", "\(library.tracks.count)")
                info("Albums", "\(library.albums.count)")
                info("Artists", "\(library.artists.count)")
                info("Playlists", "\(library.state.playlists.count)")
                info("Music on this phone", ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
            }
        }
        .settingsChrome("About")
    }

    private func info(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
            Spacer()
            Text(v).typeScale(.bodyMedium).foregroundStyle(Tokens.textSubdued)
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .frame(height: 52)
    }
}
