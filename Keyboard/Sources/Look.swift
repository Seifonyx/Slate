import UIKit

/// Graphite and dark navy. In light apps the same keyboard in daylight: navy letters on white keys.
struct Palette {
    let back, key, side, down, ink, faint, accent, onAccent, pop, line, trail: UIColor
    /// What lies behind everything. Installed it is clear: iOS puts its own rounded tray there, and a square one would stick out.
    var ground: UIColor?

    static let night = Palette(back: hex(0x14171D), key: hex(0x2A303B), side: hex(0x1D222B), down: hex(0x3D4658), ink: hex(0xEEF1F6), faint: hex(0x97A1B2),
                               accent: hex(0x2F4F86), onAccent: .white, pop: hex(0x3A4458), line: hex(0x2C323D), trail: hex(0x7FA2E0).withAlphaComponent(0.75))
    static let day = Palette(back: hex(0xD5D9E1), key: .white, side: hex(0xB9C0CD), down: hex(0xA3ADBF), ink: hex(0x141D30), faint: hex(0x515C70),
                             accent: hex(0x23407A), onAccent: .white, pop: .white, line: hex(0xBEC4D0), trail: hex(0x23407A).withAlphaComponent(0.6))

    static func hex(_ v: Int) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}

func symbol(_ name: String, _ size: CGFloat, _ weight: UIImage.SymbolWeight = .regular) -> UIImage? {
    UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
}
