import SwiftUI

/// The app's two faces, both the system font: a title face for headlines and
/// titles, and a UI face for body and small text.
enum AppFont {
    /// Title face at a numeric weight (400 regular, 700 bold, 800 heavy).
    static func title(_ size: CGFloat, weight: CGFloat) -> Font {
        .system(size: size, weight: fontWeight(weight))
    }

    /// UI face, regular or bold.
    static func ui(_ size: CGFloat, bold: Bool) -> Font {
        .system(size: size, weight: bold ? .bold : .regular)
    }

    static func weightValue(_ w: Font.Weight) -> CGFloat {
        switch w {
        case .black: return 900
        case .heavy: return 800
        case .bold: return 700
        case .semibold: return 600
        case .medium: return 500
        default: return 400
        }
    }

    private static func fontWeight(_ value: CGFloat) -> Font.Weight {
        switch value {
        case 900...: return .black
        case 800..<900: return .heavy
        case 700..<800: return .bold
        case 600..<700: return .semibold
        case 500..<600: return .medium
        default: return .regular
        }
    }
}

/// Type scale: a size, a default weight and a face for each text role.
enum TypeScale {
    case headlineLarge      // 48 / 800 title face
    case headlineMedium     // 40 / 700 title face
    case titleLarge         // 32 / 700 title face
    case titleMedium        // 24 / 700 title face  page titles, now-playing title, collection title
    case titleSmall         // 20 / 700 title face  section headers, artist name on cards
    case titleExtraSmall    // 18 / 700 title face
    case bodyMediumBold     // 16 / 700  card headings, browse cards, sheet rows, nav titles
    case bodyMedium         // 16 / 400  row titles, now-playing artist, search field
    case bodySmallBold      // 13 / 700  tile titles, pills, now-playing header, mini-player title
    case bodySmall          // 13 / 400  row subtitles, chips, body copy
    case marginalBold       // 11 / 700
    case marginal           // 11 / 400  tab labels, quality label, scrubber times
    case marginalSmallBold  //  9 / 700
    case marginalSmall      //  9 / 400

    var size: CGFloat {
        switch self {
        case .headlineLarge: return 48
        case .headlineMedium: return 40
        case .titleLarge: return 32
        case .titleMedium: return 24
        case .titleSmall: return 20
        case .titleExtraSmall: return 18
        case .bodyMediumBold, .bodyMedium: return 16
        case .bodySmallBold, .bodySmall: return 13
        case .marginalBold, .marginal: return 11
        case .marginalSmallBold, .marginalSmall: return 9
        }
    }

    var weight: Font.Weight {
        switch self {
        case .headlineLarge: return .heavy
        case .headlineMedium, .titleLarge, .titleMedium, .titleSmall, .titleExtraSmall,
             .bodyMediumBold, .bodySmallBold, .marginalBold, .marginalSmallBold: return .bold
        case .bodyMedium, .bodySmall, .marginal, .marginalSmall: return .regular
        }
    }

    var usesTitleFace: Bool {
        switch self {
        case .headlineLarge, .headlineMedium, .titleLarge, .titleMedium, .titleSmall, .titleExtraSmall: return true
        default: return false
        }
    }

    func font(weight override: Font.Weight? = nil) -> Font {
        let w = override ?? weight
        if usesTitleFace { return AppFont.title(size, weight: AppFont.weightValue(w)) }
        return AppFont.ui(size, bold: AppFont.weightValue(w) >= 600)
    }
}

extension View {
    func typeScale(_ scale: TypeScale, weight: Font.Weight? = nil) -> some View {
        self.font(scale.font(weight: weight))
    }
}
