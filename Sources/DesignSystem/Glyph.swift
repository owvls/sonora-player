import SwiftUI

/// App icons, drawn with SF Symbols.
///
/// Each case names what the icon means, not which symbol draws it, so a screen
/// never has to know symbol names. The icon sits in a `size` x `size` box and
/// inherits the surrounding `foregroundStyle`, like `Image(systemName:)`.
///
/// Usage:
///     Glyph(.play, size: 24)
///     Glyph(.heartActive, size: 22).foregroundStyle(Tokens.essentialAccent)
struct Glyph: View {
    let icon: Icon
    let size: CGFloat

    init(_ icon: Icon, size: CGFloat) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image(systemName: icon.symbol)
            .font(.system(size: size * 0.82, weight: size > 20 ? .regular : .medium))
            .frame(width: size, height: size)
    }

    enum Icon {
        // tab bar
        case home, homeActive
        case search, searchActive
        case collection, collectionActive

        // transport
        case play, pause
        case playAlt, pauseAlt          // filled-circle variants used in mini-controls
        case skipForward, skipBack
        case shuffle
        case repeatIcon     // `repeat` is a Swift keyword
        case repeatOnce

        // now playing
        case devicesAlt, deviceSpeaker
        case shareIos
        case queue
        case more

        // chevrons / close / plus
        case chevronDown, chevronLeft
        case x
        case plus

        // library / collection
        case heart, heartActive
        case downloaded
        case check
        case chartBar
        case locked
        case sort, filter
        case pin
        case menu
        case gridView, listView

        // sheets / context menus
        case addToQueue, addToPlaylist
        case edit, delete
        case minus
        case album, artist, playlist
        case ban

        // file operations
        case importFiles    // "Import songs from Files"
        case refresh        // "Rescan library"

        // playback / queue / lyrics screens
        case smartShuffle, radio, songCredits, speedometer, checklist, fullscreen
        case stopwatch, moon, gears, info, volume, chevronRight, userCircle

        var symbol: String {
            switch self {
            case .home:             return "house"
            case .homeActive:       return "house.fill"
            case .search:           return "magnifyingglass"
            case .searchActive:     return "magnifyingglass"
            case .collection:       return "books.vertical"
            case .collectionActive: return "books.vertical.fill"
            case .play:             return "play.fill"
            case .pause:            return "pause.fill"
            case .playAlt:          return "play.circle.fill"
            case .pauseAlt:         return "pause.circle.fill"
            case .skipForward:      return "forward.end.fill"
            case .skipBack:         return "backward.end.fill"
            case .shuffle:          return "shuffle"
            case .repeatIcon:       return "repeat"
            case .repeatOnce:       return "repeat.1"
            case .devicesAlt:       return "airplayaudio"
            case .deviceSpeaker:    return "hifispeaker"
            case .shareIos:         return "square.and.arrow.up"
            case .queue:            return "list.bullet"
            case .more:             return "ellipsis"
            case .chevronDown:      return "chevron.down"
            case .chevronLeft:      return "chevron.left"
            case .chevronRight:     return "chevron.right"
            case .x:                return "xmark"
            case .plus:             return "plus"
            case .minus:            return "minus"
            case .heart:            return "heart"
            case .heartActive:      return "heart.fill"
            case .downloaded:       return "arrow.down.circle.fill"
            case .check:            return "checkmark"
            case .chartBar:         return "chart.bar.fill"
            case .locked:           return "lock.fill"
            case .sort:             return "arrow.up.arrow.down"
            case .filter:           return "line.3.horizontal.decrease"
            case .pin:              return "pin.fill"
            case .menu:             return "line.3.horizontal"
            case .gridView:         return "square.grid.2x2"
            case .listView:         return "list.bullet"
            case .addToQueue:       return "text.badge.plus"
            case .addToPlaylist:    return "plus.circle"
            case .edit:             return "pencil"
            case .delete:           return "trash"
            case .album:            return "square.stack"
            case .artist:           return "person"
            case .playlist:         return "music.note.list"
            case .ban:              return "nosign"
            case .importFiles:      return "folder.badge.plus"
            case .refresh:          return "arrow.clockwise"
            case .smartShuffle:     return "sparkles"
            case .radio:            return "dot.radiowaves.left.and.right"
            case .songCredits:      return "person.2"
            case .speedometer:      return "speedometer"
            case .checklist:        return "checklist"
            case .fullscreen:       return "arrow.up.left.and.arrow.down.right"
            case .stopwatch:        return "stopwatch"
            case .moon:             return "moon"
            case .gears:            return "gearshape"
            case .info:             return "info.circle"
            case .volume:           return "speaker.wave.2.fill"
            case .userCircle:       return "person.crop.circle"
            }
        }
    }
}
