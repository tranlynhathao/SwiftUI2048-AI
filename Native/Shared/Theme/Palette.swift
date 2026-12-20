//
//  Palette.swift
//  SwiftUI2048_AI
//
//  The backgammon-table palette shared by the macOS and iOS apps: a walnut
//  case, bottle-green felt, ivory pieces, brass fittings and oxblood for the
//  engine's choice. The values match DESIGN.md and web/src/styles.css.
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Color {
    /// An sRGB colour from a 0xRRGGBB literal.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: opacity)
    }

    /// A colour that follows the system light/dark appearance.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        func components(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
            (CGFloat((hex >> 16) & 0xff) / 255, CGFloat((hex >> 8) & 0xff) / 255, CGFloat(hex & 0xff) / 255)
        }
#if os(macOS)
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let (r, g, b) = components(isDark ? dark : light)
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        })
#else
        return Color(UIColor { traits in
            let (r, g, b) = components(traits.userInterfaceStyle == .dark ? dark : light)
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
#endif
    }
}

enum Palette {
    // Walnut: the case and the bar.
    static let walnut900 = Color(hex: 0x1f150f)
    static let walnut800 = Color(hex: 0x2b1d14)
    static let walnut700 = Color(hex: 0x3a281b)

    // Felt: the two tables, the recessed board and its wells.
    static let felt = Color.adaptive(light: 0x2e5445, dark: 0x29493c)
    static let feltDeep = Color.adaptive(light: 0x254537, dark: 0x213d31)
    static let feltWell = Color.adaptive(light: 0x22402f, dark: 0x1d382b)
    static let feltLine = Color(hex: 0xefe7d6, opacity: 0.14)

    // Ivory: text on felt, light tiles and the inked controls.
    static let ivory = Color.adaptive(light: 0xf3ecdd, dark: 0xece4d3)
    static let ivory2 = Color(hex: 0xe9dfc9)
    /// Secondary text on felt: at least 5.5:1 on either felt.
    static let ivoryInk = Color(hex: 0xd8d0bd)
    static let ink = Color(hex: 0x2b1d14)

    // Oxblood: only the engine's choice and the 2048 and 4096 tiles.
    static let oxblood = Color(hex: 0x8e3a2f)
    static let oxbloodDeep = Color(hex: 0x6b241d)

    // Brass: hinges, the pressed primary button, hints and focus.
    static let brass = Color(hex: 0xc9a24a)
    static let brassHi = Color(hex: 0xe6c878)

    // The room the case rests on.
    static let room = Color.adaptive(light: 0xe7dfcd, dark: 0x120d0a)
    static let ebony = Color(hex: 0x1e1916)

    /// Face, numeral colour and brass ring of a tile, ageing from ivory
    /// through honey and walnut to oxblood, then ebony from 8192 up.
    struct TileStyle {
        let face: Color
        let numeral: Color
        let ring: Bool
    }

    static func tile(_ value: Int) -> TileStyle {
        switch value {
        case ...2: return TileStyle(face: ivory, numeral: ink, ring: false)
        case 4: return TileStyle(face: Color(hex: 0xece1c8), numeral: ink, ring: false)
        case 8: return TileStyle(face: Color(hex: 0xe3cfa3), numeral: ink, ring: false)
        case 16: return TileStyle(face: Color(hex: 0xd8b97a), numeral: ink, ring: false)
        case 32: return TileStyle(face: Color(hex: 0xcb9f58), numeral: ink, ring: false)
        case 64: return TileStyle(face: Color(hex: 0xb98240), numeral: ink, ring: false)
        case 128: return TileStyle(face: Color(hex: 0x8c5d36), numeral: ivory, ring: false)
        case 256: return TileStyle(face: Color(hex: 0x74482b), numeral: ivory, ring: false)
        case 512: return TileStyle(face: Color(hex: 0x5c3822), numeral: ivory, ring: false)
        case 1024: return TileStyle(face: Color(hex: 0x43281a), numeral: brassHi, ring: false)
        case 2048: return TileStyle(face: oxblood, numeral: ivory, ring: false)
        case 4096: return TileStyle(face: oxbloodDeep, numeral: ivory, ring: false)
        default: return TileStyle(face: ebony, numeral: brassHi, ring: true)
        }
    }
}

/// The type roles of DESIGN.md. The apps use the system serif (New York) where
/// the web page uses Fraunces, and the system sans where it uses Archivo.
enum Typeface {
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
