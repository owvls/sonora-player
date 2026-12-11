import SwiftUI
import PhotosUI

// MARK: - Song options

/// The song sheet: 56pt rows, 24pt
/// outline icons in subdued grey, regular-weight titles.
struct TrackMenuSheet: View {
    let request: TrackMenuRequest
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var speedOpen = false
    @State private var sleepOpen = false
    @State private var creditsOpen = false

    private var track: Track { request.track }
    private var isCurrent: Bool { player.current == track }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Space.rowTextGap) {
                ArtworkView(track: track).frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                    Text(track.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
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
                    ShareLink(item: track.url) { rowLabel(.shareIos, "Share") }
                        .buttonStyle(MenuRowStyle())
                    row(.addToPlaylist, "Add to playlist") {
                        dismiss()
                        router.addToPlaylist = PlaylistPickRequest(trackIDs: [track.id])
                    }
                    let liked = library.isLiked(track.id)
                    row(liked ? .heartActive : .heart,
                        liked ? "Remove from Favorites" : "Add to Favorites",
                        tint: liked ? Tokens.essentialAccent : Tokens.textSubdued) {
                        library.toggleLike(track.id)
                    }
                    if let pid = request.playlistID {
                        row(.minus, "Remove from this playlist") {
                            library.remove(track.id, from: pid)
                            dismiss()
                        }
                    }
                    row(.addToQueue, "Add to Queue") {
                        player.addToQueue(track)
                        Haptics.impact(.light)
                        dismiss()
                    }
                    row(.queue, "Go to Queue") {
                        dismiss()
                        router.queueOpen = true
                    }
                    row(.speedometer, "Change song speed",
                        detail: player.rate == 1 ? nil : speedLabel(player.rate)) {
                        speedOpen = true
                    }
                    if isCurrent {
                        row(.moon, "Sleep timer", detail: sleepDetail) { sleepOpen = true }
                    }
                    row(.radio, "Go to radio") {
                        dismiss()
                        player.playRadio(track)
                    }
                    if !track.album.isEmpty {
                        row(.album, "Go to album") {
                            dismiss()
                            router.reveal(.album(track.albumKey))
                        }
                    }
                    row(.artist, "Go to artist") {
                        dismiss()
                        router.reveal(.artist(track.primaryArtist))
                    }
                    row(.songCredits, "View credits") { creditsOpen = true }
                    row(.delete, "Delete from this phone") { confirmDelete = true }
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
        .sheet(isPresented: $speedOpen) { SpeedSheet() }
        .sheet(isPresented: $sleepOpen) { SleepTimerSheet() }
        .sheet(isPresented: $creditsOpen) { CreditsSheet(track: track) }
        .confirmationDialog("Delete \u{201C}\(track.title)\u{201D} from this phone?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                Task { await library.delete(track) }
            }
        } message: {
            Text("The file is removed from Sonora's folder. This can't be undone.")
        }
    }

    private var sleepDetail: String? {
        if player.sleepAtTrackEnd { return "End of track" }
        if let end = player.sleepEnd { return "Ends " + end.formatted(date: .omitted, time: .shortened) }
        return nil
    }

    private func row(_ icon: Glyph.Icon, _ title: String, detail: String? = nil,
                     tint: Color = Tokens.textSubdued, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(icon, title, detail: detail, tint: tint) }
            .buttonStyle(MenuRowStyle())
    }

    private func rowLabel(_ icon: Glyph.Icon, _ title: String, detail: String? = nil,
                          tint: Color = Tokens.textSubdued) -> some View {
        MenuRowLabel(icon: icon, title: title, detail: detail, tint: tint)
    }
}

func speedLabel(_ r: Float) -> String { String(format: "%.1fx", r) }

/// One row of a bottom-sheet menu.
struct MenuRowLabel: View {
    let icon: Glyph.Icon
    let title: String
    var detail: String?
    var tint: Color = Tokens.textSubdued
    var titleColor: Color = Tokens.textBase

    var body: some View {
        HStack(spacing: 16) {
            Glyph(icon, size: 22)
                .foregroundStyle(tint)
                .frame(width: Tokens.Layout.Graphic.base + 4)
            Text(title).typeScale(.bodyMedium).foregroundStyle(titleColor)
            Spacer(minLength: 8)
            if let detail {
                Text(detail).typeScale(.bodySmall).foregroundStyle(Tokens.essentialAccent)
            }
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .frame(height: Tokens.Layout.Control.larger)
        .contentShape(Rectangle())
    }
}

/// Sheet rows highlight with the elevated surface's press colour.
struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Tokens.tintedBase : Color.clear)
    }
}

// MARK: - Playback speed

struct SpeedSheet: View {
    @EnvironmentObject private var player: PlayerEngine
    private let presets: [Float] = [0.5, 0.8, 1.0, 1.2, 1.5, 2.0, 3.0]

    var body: some View {
        VStack(spacing: 24) {
            Text("Playback speed").typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                .padding(.top, 28)
            Text(speedLabel(player.rate))
                .typeScale(.titleLarge)
                .monospacedDigit()
                .foregroundStyle(Tokens.textBase)
                .contentTransition(.numericText(value: Double(player.rate)))
                .animation(Tokens.Motion.productiveShortest2, value: player.rate)
            HStack(spacing: 12) {
                stepButton(.minus, -0.1)
                Slider(value: Binding(get: { Double(player.rate) },
                                      set: { player.setRate(Float($0)) }),
                       in: 0.5...3.5, step: 0.1)
                    .tint(Tokens.essentialAccent)
                stepButton(.plus, 0.1)
            }
            .padding(.horizontal, Tokens.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.chipGap) {
                    ForEach(presets, id: \.self) { r in
                        Chip(title: speedLabel(r), selected: abs(player.rate - r) < 0.01) {
                            player.setRate(r)
                            Haptics.impact(.light)
                        }
                    }
                }
                .padding(.horizontal, Tokens.Space.gutter)
            }
            Spacer()
        }
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet)
        .preferredColorScheme(.dark)
    }

    private func stepButton(_ icon: Glyph.Icon, _ delta: Float) -> some View {
        Button { player.setRate(player.rate + delta) } label: {
            Glyph(icon, size: 16)
                .foregroundStyle(Tokens.textBase)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Tokens.tintedBase))
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Sleep timer

struct SleepTimerSheet: View {
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss
    private let options: [(String, Int)] = [("5 minutes", 5), ("10 minutes", 10), ("15 minutes", 15),
                                            ("30 minutes", 30), ("45 minutes", 45), ("1 hour", 60)]

    var body: some View {
        VStack(spacing: 0) {
            Text("Sleep timer").typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                .padding(.top, 28).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(options, id: \.1) { title, minutes in
                        Button {
                            player.setSleepTimer(minutes: minutes)
                            dismiss()
                        } label: { label(title) }
                        .buttonStyle(MenuRowStyle())
                    }
                    Button {
                        player.setSleepAtTrackEnd()
                        dismiss()
                    } label: { label("End of track", on: player.sleepAtTrackEnd) }
                    .buttonStyle(MenuRowStyle())
                    if player.sleepEnd != nil || player.sleepAtTrackEnd {
                        Button {
                            player.cancelSleepTimer()
                            dismiss()
                        } label: { label("Turn off timer", color: Tokens.essentialAccent) }
                        .buttonStyle(MenuRowStyle())
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.backgroundElevated)
        .presentationCornerRadius(Tokens.Radius.sheet)
        .preferredColorScheme(.dark)
    }

    private func label(_ title: String, on: Bool = false, color: Color = Tokens.textBase) -> some View {
        HStack {
            Text(title).typeScale(.bodyMedium).foregroundStyle(on ? Tokens.essentialAccent : color)
            Spacer()
            if on { Glyph(.check, size: 20).foregroundStyle(Tokens.essentialAccent) }
        }
        .padding(.horizontal, Tokens.Space.gutter)
        .frame(height: Tokens.Layout.Control.larger)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - Add to playlist

struct AddToPlaylistSheet: View {
    let request: PlaylistPickRequest
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var playlists: [Playlist] {
        let all = library.state.playlists.sorted {
            (library.lastPlayed(.playlist($0.id)) ?? $0.created) > (library.lastPlayed(.playlist($1.id)) ?? $1.created)
        }
        return query.isEmpty ? all : all.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    Button {
                        dismiss()
                        router.newPlaylist = PlaylistPickRequest(trackIDs: request.trackIDs)
                    } label: {
                        Text("New playlist")
                            .typeScale(.bodyMediumBold)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 28)
                            .frame(height: 48)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.vertical, 20)

                    ForEach(playlists) { p in
                        let inIt = request.trackIDs.allSatisfy { library.contains($0, in: p.id) }
                        Button {
                            if inIt {
                                request.trackIDs.forEach { library.remove($0, from: p.id) }
                            } else {
                                library.add(request.trackIDs, to: p.id)
                            }
                        } label: {
                            HStack(spacing: Tokens.Space.rowTextGap) {
                                CollectionArt(item: .playlist(p.id))
                                    .frame(width: Tokens.Space.libraryArt, height: Tokens.Space.libraryArt)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(p.name).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                                    Text("\(p.trackIDs.count) songs").typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                                }
                                .lineLimit(1)
                                Spacer()
                                Group {
                                    if inIt {
                                        Glyph(.check, size: 24).foregroundStyle(Tokens.essentialAccent)
                                    } else {
                                        Glyph(.plus, size: 24).foregroundStyle(Tokens.textSubdued)
                                    }
                                }
                            }
                            .padding(.horizontal, Tokens.Space.gutter)
                            .frame(height: Tokens.Space.libraryRow)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle(scale: 0.99))
                    }
                }
            }
            .background(Tokens.backgroundBase)
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find playlist")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundStyle(Tokens.textBase)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { dismiss() } label: {
                    Text("Done")
                        .typeScale(.bodyMediumBold)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 36)
                        .frame(height: 48)
                        .background(Capsule().fill(Tokens.essentialAccent))
                }
                .buttonStyle(PressableStyle())
                .padding(.vertical, 12)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - New playlist

struct CreatePlaylistView: View {
    let request: PlaylistPickRequest
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3A3A3A), Tokens.backgroundBase],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                Text("Give your playlist a name")
                    .typeScale(.titleMedium)
                    .foregroundStyle(Tokens.textBase)

                VStack(spacing: 6) {
                    TextField("", text: $name, prompt: Text("My playlist #\(library.state.playlists.count + 1)")
                        .foregroundStyle(Color.white.opacity(0.45)))
                        .font(AppFont.title(34, weight: 700))
                        .foregroundStyle(Tokens.textBase)
                        .multilineTextAlignment(.center)
                        .tint(Tokens.essentialAccent)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(create)
                    Rectangle().fill(Tokens.textSubdued).frame(height: 1)
                }
                .padding(.horizontal, 32)

                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Text("Cancel")
                            .typeScale(.bodyMediumBold)
                            .foregroundStyle(Tokens.textBase)
                            .padding(.horizontal, 28)
                            .frame(height: 48)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
                    }
                    Button(action: create) {
                        Text("Create")
                            .typeScale(.bodyMediumBold)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 32)
                            .frame(height: 48)
                            .background(Capsule().fill(Tokens.essentialAccent))
                    }
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.bottom, 80)
        }
        .onAppear { focused = true }
        .preferredColorScheme(.dark)
    }

    private func create() {
        let p = library.createPlaylist(named: name, with: request.trackIDs)
        dismiss()
        router.reveal(.playlist(p.id))
    }
}

// MARK: - Edit playlist

struct EditPlaylistSheet: View {
    @State var playlist: Playlist
    @EnvironmentObject private var library: MusicLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var photo: PhotosPickerItem?
    @State private var photoMenu = false
    @State private var pickerOpen = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Group {
                            if let cid = playlist.coverID {
                                CoverImage(id: cid)
                            } else {
                                CollectionArt(item: .playlist(playlist.id))
                            }
                        }
                        .frame(width: 160, height: 160)
                        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                        Text("Change image")
                            .typeScale(.bodySmallBold)
                            .foregroundStyle(Tokens.textBase)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { photoMenu = true }
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField("Name", text: $playlist.name)
                        .typeScale(.titleSmall)
                    TextField("Add an optional description", text: $playlist.details, axis: .vertical)
                        .typeScale(.bodySmall)
                        .foregroundStyle(Tokens.textSubdued)
                }
                .listRowBackground(Tokens.backgroundElevated)

                Section {
                    ForEach(playlist.trackIDs, id: \.self) { id in
                        if let t = library.track(id) {
                            HStack(spacing: Tokens.Space.rowTextGap) {
                                ArtworkView(track: t).frame(width: 40, height: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).typeScale(.bodyMedium)
                                    Text(t.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                                }
                                .lineLimit(1)
                            }
                        }
                    }
                    .onMove { playlist.trackIDs.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { playlist.trackIDs.remove(atOffsets: $0) }
                }
                .listRowBackground(Tokens.backgroundBase)

                Section {
                    Button(playlist.pinned ? "Unpin playlist" : "Pin playlist") { playlist.pinned.toggle() }
                    Button("Delete playlist", role: .destructive) { confirmDelete = true }
                }
                .listRowBackground(Tokens.backgroundElevated)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Tokens.backgroundBase)
            .navigationTitle("Edit playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        library.update(playlist)
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(Tokens.essentialAccent)
                }
            }
            .confirmationDialog("Change image", isPresented: $photoMenu) {
                Button("Choose from library") { pickerOpen = true }
                if playlist.coverID != nil {
                    Button("Remove current image", role: .destructive) {
                        playlist.coverID = nil
                        playlist.coverTint = nil
                    }
                }
            }
            .photosPicker(isPresented: $pickerOpen, selection: $photo, matching: .images)
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                    let id = "cover-\(playlist.id.uuidString)-\(Int(Date().timeIntervalSince1970))"
                    let stored = await Task.detached { ArtworkStore.shared.store(data, for: id) }.value
                    guard let stored else { return }
                    playlist.coverID = id
                    playlist.coverTint = TintExtractor.tint(from: stored)
                    photo = nil
                }
            }
            .confirmationDialog("Delete \u{201C}\(playlist.name)\u{201D}?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    library.deletePlaylist(playlist.id)
                    dismiss()
                }
            } message: {
                Text("Your songs stay on the phone; only the playlist goes.")
            }
        }
        .tint(Tokens.textBase)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Add songs to a playlist

struct AddSongsSheet: View {
    let playlistID: UUID
    @EnvironmentObject private var library: MusicLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            let list = query.isEmpty ? library.tracks : library.search(query).tracks
            List(list) { t in
                let added = library.contains(t.id, in: playlistID)
                HStack(spacing: Tokens.Space.rowTextGap) {
                    ArtworkView(track: t).frame(width: Tokens.Space.listArt, height: Tokens.Space.listArt)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).typeScale(.bodyMedium).foregroundStyle(Tokens.textBase)
                        Text(t.artist).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                    }
                    .lineLimit(1)
                    Spacer()
                    Button {
                        if added { library.remove(t.id, from: playlistID) } else { library.add([t.id], to: playlistID) }
                    } label: {
                        Group {
                            if added {
                                Glyph(.check, size: 24)
                                    .foregroundStyle(Tokens.essentialAccent)
                            } else {
                                Glyph(.plus, size: 24).foregroundStyle(Tokens.textBase)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Tokens.backgroundBase)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your songs")
            .navigationTitle("Add to this playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.bold().foregroundStyle(Tokens.essentialAccent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

