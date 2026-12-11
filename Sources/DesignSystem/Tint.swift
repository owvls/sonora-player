import SwiftUI
import UIKit

/// The colour a piece of cover art paints the UI.
///
/// It keeps the cover's dominant hue and
/// saturation, and throws its lightness away -- every surface is repainted at
/// a fixed lightness of its own. A bright cyan cover and a dark red one both
/// land on the same ladder:
///
///   now playing  l 0.45 at the status bar -> 0.36 -> 0.26 -> 0.20
///   mini player  l 0.25
///   collection   l 0.50 at the top -> 0.40 behind the cover -> 0.21 -> base
struct Tint: Codable, Hashable {
    var hue: Double     // 0...1
    var sat: Double     // 0...1

    static let neutral = Tint(hue: 0, sat: 0)
    static let liked = Tint(hue: 0.05, sat: 0.70)

    func uiColor(lightness l: Double, satScale: Double = 1) -> UIColor {
        let s = min(max(sat, 0), 0.82) * satScale
        let (r, g, b) = Tint.hslToRGB(h: hue, s: s, l: l)
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    func color(lightness l: Double, satScale: Double = 1) -> Color {
        Color(uiColor: uiColor(lightness: l, satScale: satScale))
    }

    // MARK: Surfaces

    var mini: Color { color(lightness: 0.25, satScale: 1.05) }
    var compactHeader: Color { color(lightness: 0.24, satScale: 0.9) }

    var nowPlayingStops: [Gradient.Stop] {
        [
            .init(color: color(lightness: 0.45), location: 0),
            .init(color: color(lightness: 0.36), location: 0.12),
            .init(color: color(lightness: 0.26, satScale: 0.92), location: 0.62),
            .init(color: color(lightness: 0.20, satScale: 0.8), location: 0.92),
            .init(color: color(lightness: 0.17, satScale: 0.6), location: 1),
        ]
    }

    var collectionStops: [Gradient.Stop] {
        [
            .init(color: color(lightness: 0.50, satScale: 0.9), location: 0),
            .init(color: color(lightness: 0.40, satScale: 0.88), location: 0.27),
            .init(color: color(lightness: 0.21, satScale: 0.7), location: 0.70),
            .init(color: Tokens.backgroundBase, location: 1),
        ]
    }

    var navBar: [Color] {
        [color(lightness: 0.33, satScale: 0.8), color(lightness: 0.12, satScale: 0.5)]
    }

    // MARK: Maths

    static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        if s <= 0 { return (l, l, l) }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        func channel(_ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6 }
            return p
        }
        return (channel(h + 1.0 / 3.0), channel(h), channel(h - 1.0 / 3.0))
    }

    static func rgbToHSL(r: Double, g: Double, b: Double) -> (h: Double, s: Double, l: Double) {
        let mx = max(r, g, b), mn = min(r, g, b)
        let l = (mx + mn) / 2
        let c = mx - mn
        if c < 0.00001 { return (0, 0, l) }
        let s = c / (1 - abs(2 * l - 1))
        var h: Double
        if mx == r { h = ((g - b) / c).truncatingRemainder(dividingBy: 6) }
        else if mx == g { h = (b - r) / c + 2 }
        else { h = (r - g) / c + 4 }
        h /= 6
        if h < 0 { h += 1 }
        return (h, s, l)
    }
}

enum TintExtractor {

    /// Dominant colour of a cover: bucket every pixel by hue, weight each by
    /// its chroma (so greys and near-black/white count for nothing), take the
    /// heaviest bucket and average it.
    static func tint(from image: UIImage) -> Tint {
        guard let cg = image.cgImage else { return .neutral }
        let n = 48
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(
                data: buf.baseAddress, width: n, height: n,
                bitsPerComponent: 8, bytesPerRow: n * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard drawn else { return .neutral }

        let bins = 24
        var weight = [Double](repeating: 0, count: bins)
        var sr = [Double](repeating: 0, count: bins)
        var sg = [Double](repeating: 0, count: bins)
        var sb = [Double](repeating: 0, count: bins)

        for i in 0..<(n * n) {
            let r = Double(px[i * 4]) / 255
            let g = Double(px[i * 4 + 1]) / 255
            let b = Double(px[i * 4 + 2]) / 255
            let hsl = Tint.rgbToHSL(r: r, g: g, b: b)
            if hsl.l < 0.12 || hsl.l > 0.9 { continue }
            let chroma = max(r, g, b) - min(r, g, b)
            if chroma < 0.02 { continue }
            let bin = min(Int(hsl.h * Double(bins)), bins - 1)
            weight[bin] += chroma
            sr[bin] += r * chroma
            sg[bin] += g * chroma
            sb[bin] += b * chroma
        }

        guard let top = weight.indices.max(by: { weight[$0] < weight[$1] }),
              weight[top] > Double(n * n) * 0.01 else { return .neutral }
        let w = weight[top]
        let hsl = Tint.rgbToHSL(r: sr[top] / w, g: sg[top] / w, b: sb[top] / w)
        return Tint(hue: hsl.h, sat: hsl.s)
    }
}
