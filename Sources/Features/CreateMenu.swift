import SwiftUI

/// Floating sheet over a 72% scrim, 8pt from the edges, radius 16, #1D1D1D.
/// 46pt icon discs, 16 bold titles, 13 grey subtitles.
struct CreateMenu: View {
    @EnvironmentObject private var library: MusicLibrary
    @EnvironmentObject private var router: Router

    var body: some View {
        VStack(spacing: 0) {
            row(.playlist, "Playlist", "Create a playlist with your songs") {
                router.createOpen = false
                router.newPlaylist = PlaylistPickRequest(trackIDs: [])
            }
            row(.importFiles, "Import songs", "Add audio files or folders from Files") {
                router.createOpen = false
                router.importing = true
            }
            row(.refresh, "Rescan library",
                "Pick up files copied over from your computer") {
                router.createOpen = false
                Task { await library.scan() }
            }
        }
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous)
                .fill(Tokens.backgroundSheet)
        )
    }

    private func row(_ icon: Glyph.Icon, _ title: String, _ subtitle: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Glyph(icon, size: 20)
                    .foregroundStyle(Tokens.textBase)
                    .frame(width: Tokens.Space.sheetIcon, height: Tokens.Space.sheetIcon)
                    .background(Circle().fill(Tokens.backgroundSheetIcon))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).typeScale(.bodyMediumBold).foregroundStyle(Tokens.textBase)
                    Text(subtitle).typeScale(.bodySmall).foregroundStyle(Tokens.textSubdued)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }
}
