import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// The app's design tokens: a dark colour theme, a layout scale for
/// compact-width devices, opacity steps and motion.
enum Tokens {

    // MARK: Dark theme -- base set
    // Background: base / highlight / press, then the elevated and tinted states.
    static let backgroundBase = Color(hex: 0x121212)
    static let backgroundHighlight = Color(hex: 0x1F1F1F)
    static let backgroundPress = Color(hex: 0x000000)
    static let elevatedBase = Color(hex: 0x1F1F1F)
    static let elevatedHighlight = Color(hex: 0x2A2A2A)
    static let elevatedPress = Color(hex: 0x191919)
    /// Tinted surfaces are translucent white, so they pick up whatever sits
    /// under them (on #121212: 10% -> #2A2A2A, 14% -> #333333).
    static let tintedBase = Color.white.opacity(0x1A / 255.0)
    static let tintedHighlight = Color.white.opacity(0x24 / 255.0)
    static let tintedPress = Color.white.opacity(0x36 / 255.0)

    static let textBase = Color.white
    static let textSubdued = Color(hex: 0xB3B3B3)
    static let textBrightAccent = Color(hex: 0xFF7A45)
    static let textNegative = Color(hex: 0xF3727F)
    static let textWarning = Color(hex: 0xFFA42B)
    static let textAnnouncement = Color(hex: 0x539DF5)

    static let essentialBase = Color.white
    static let essentialSubdued = Color(hex: 0x7C7C7C)
    static let essentialBrightAccent = Color(hex: 0xFF7A45)
    static let essentialNegative = Color(hex: 0xED2C3F)
    static let essentialAnnouncement = Color(hex: 0x1278F2)

    static let decorativeBase = Color.white
    static let decorativeSubdued = Color(hex: 0x292929)

    // MARK: Dark theme -- other sets
    /// Accent (primary buttons): base / highlight / press, text on it.
    static let accentBase = Color(hex: 0xFF7A45)
    static let accentHighlight = Color(hex: 0xFF9466)
    static let accentPress = Color(hex: 0xE5622E)
    static let accentText = Color.black
    /// invertedLight (white buttons, e.g. the big play disc).
    static let invertedBase = Color.white
    static let invertedHighlight = Color(hex: 0xF0F0F0)
    static let invertedPress = Color(hex: 0xC7C7C7)
    /// overMedia: controls sitting on artwork.
    static let overMediaBase = Color.black.opacity(0x8A / 255.0)
    static let overMediaPress = Color.black.opacity(0xAD / 255.0)

    /// Opacity steps.
    enum Opacity {
        static let x0 = 0.0, x10 = 0.1, x30 = 0.3, x50 = 0.5, x70 = 0.7, x90 = 0.9, x100 = 1.0
    }

    // MARK: Roles used by the screens
    static let backgroundTile = tintedBase                   // home shortcut tiles
    static let backgroundElevated = Color(hex: 0x282828)     // now-playing cards, sheets
    static let backgroundChip = elevatedBase
    static let backgroundChipStrong = tintedHighlight        // library filter / sort buttons
    static let backgroundSheet = elevatedBase                // create menu
    static let backgroundSheetIcon = tintedHighlight         // over elevated -> #3E3E3E
    static let backgroundPlaceholder = tintedBase
    static let scrim = Color.black.opacity(0.72)
    /// Secondary text on an art-tinted surface.
    static let textOnTint = Color.white.opacity(Opacity.x70)
    /// Accent: playing row, favourite heart, toggles, downloaded badge.
    static let essentialAccent = essentialBrightAccent
    static let avatar = Color(hex: 0x6B7FD7)

    static let liked = LinearGradient(
        colors: [Color(hex: 0xFF7A45), Color(hex: 0xC026D3)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// Browse-card fills.
    static let browse: [Color] = ([
        0xDC2626, 0xEA580C, 0xD97706, 0x65A30D, 0x16A34A, 0x059669,
        0x0D9488, 0x0891B2, 0x0284C7, 0x2563EB, 0x4F46E5, 0x7C3AED,
        0x9333EA, 0xC026D3, 0xDB2777, 0xE11D48,
    ] as [UInt32]).map { Color(hex: $0) }

    /// Tab bar backdrop: base colour at these alpha stops, eased so the
    /// edge never shows.
    static let tabBarGradient: [Gradient.Stop] = zip(
        [0, 0.15, 0.28, 0.40, 0.51, 0.60, 0.68, 0.76, 0.82, 0.87, 0.91, 0.94, 0.97, 0.99, 1, 1],
        [0, 0.10, 0.18, 0.24, 0.28, 0.32, 0.35, 0.38, 0.41, 0.45, 0.49, 0.55, 0.63, 0.73, 0.85, 1]
    ).map { Gradient.Stop(color: Color(hex: 0x121212).opacity($0), location: CGFloat($1)) }

    /// Layout scale (compact-width devices).
    enum Layout {
        enum Spacer {
            static let tighter5: CGFloat = 2, tighter4: CGFloat = 4, tighter3: CGFloat = 6
            static let tighter2: CGFloat = 8, tighter: CGFloat = 12, base: CGFloat = 16
            static let looser: CGFloat = 20, looser2: CGFloat = 24, looser3: CGFloat = 32
            static let looser4: CGFloat = 40, looser5: CGFloat = 48, looser6: CGFloat = 64
        }
        enum Margin { static let tighter: CGFloat = 16, base: CGFloat = 16, looser: CGFloat = 24 }
        enum Corner {
            static let smaller: CGFloat = 2, base: CGFloat = 4, larger: CGFloat = 6
            static let larger2: CGFloat = 8, larger3: CGFloat = 16
        }
        enum Control { static let smaller: CGFloat = 32, base: CGFloat = 48, larger: CGFloat = 56 }
        enum Graphic {
            static let smaller2: CGFloat = 12, smaller: CGFloat = 16, base: CGFloat = 24
            static let larger: CGFloat = 32, larger2: CGFloat = 40, larger3: CGFloat = 48
            static let larger4: CGFloat = 64, larger5: CGFloat = 88
        }
        enum Border { static let hairline: CGFloat = 1, thin: CGFloat = 2, thick: CGFloat = 4 }
    }

    // MARK: Geometry
    enum Radius {
        static let art = Layout.Corner.base
        static let tile = Layout.Corner.base
        static let mini = Layout.Corner.larger2
        static let browseCard = Layout.Corner.larger
        static let searchField = Layout.Corner.larger
        static let exploreTile = Layout.Corner.larger2
        static let card = Layout.Corner.larger3
        static let sheet = Layout.Corner.larger3
    }

    enum Space {
        static let gutter = Layout.Margin.base
        static let headerRow: CGFloat = 48          // avatar + title row under the status bar
        static let avatar = Layout.Graphic.larger
        static let chipHeight = Layout.Control.smaller
        static let chipGap = Layout.Spacer.tighter2
        static let tileHeight = Layout.Graphic.larger3
        static let tileGap = Layout.Spacer.tighter2
        static let libraryArt = Layout.Graphic.larger4
        static let libraryRow: CGFloat = 80
        static let listArt = Layout.Graphic.larger3
        static let listRow: CGFloat = 64
        static let rowTextGap = Layout.Spacer.tighter
        static let sectionGap = Layout.Spacer.looser3
        static let shelfItem: CGFloat = 144
        static let shelfGap = Layout.Spacer.base
        static let miniHeight = Layout.Control.larger
        static let miniInset = Layout.Spacer.tighter2
        static let miniArt = Layout.Graphic.larger2
        static let tabBarHeight: CGFloat = 57
        static let cardGap = Layout.Spacer.looser2
        static let cardPadding = Layout.Spacer.base
        static let nowPlayingInset = Layout.Margin.looser
        static let browseCardHeight: CGFloat = 64
        static let searchFieldHeight = Layout.Control.base
        static let playButton = Layout.Control.base
        static let sheetIcon: CGFloat = 46
    }

    /// Motion: timing curves and springs. Springs are physical parameters,
    /// set as mass / stiffness / damping on SwiftUI's interpolatingSpring.
    enum Motion {
        /// Generic curve: control points (0.3, 0) (0.7, 1).
        static func generic(_ duration: Double) -> Animation {
            .timingCurve(0.3, 0, 0.7, 1, duration: duration)
        }
        /// Curve.advance / recede (default flavour): things arriving / leaving.
        static func advance(_ duration: Double) -> Animation { .timingCurve(0.3, 0, 0, 1, duration: duration) }
        static func recede(_ duration: Double) -> Animation { .timingCurve(1, 0, 0.7, 1, duration: duration) }

        static func spring(_ stiffness: Double, _ damping: Double, mass: Double) -> Animation {
            .interpolatingSpring(mass: mass, stiffness: stiffness, damping: damping, initialVelocity: 0)
        }

        // Spring presets used by the screens.
        static let productiveShortest2 = spring(1600, 240, mass: 2)   // Box / row press
        static let productiveShort2 = spring(900, 80, mass: 2)        // section headings
        static let productiveDefault = spring(900, 80, mass: 2)       // tab items
        static let productiveEnter = spring(950, 96, mass: 2)
        static let productiveExit = spring(1200, 160, mass: 2)
        static let productiveLong1 = spring(240, 40, mass: 2)         // queue

        /// Default duration (0 under Reduce Motion).
        static let durationDefault = 0.1

        /// Mini player -> now playing, on the generic curve.
        static let open = generic(0.28)
        static let close = generic(0.3)
        static let snap = productiveDefault
        static let press = productiveShortest2
        /// Mini-player show/hide and resize use plain 0.2 / 0.3 s UIKit
        /// animations (default ease-in-out).
        static let fade = Animation.easeInOut(duration: 0.2)
    }
}
