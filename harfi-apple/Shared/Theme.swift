import UIKit

struct Theme {
    let id, name: String
    let bg, key, special, text, sub, pressed: UIColor
    let dark: Bool

    private static func c(_ h: UInt32) -> UIColor {
        UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
    }
    static let white = Theme(id: "white", name: "أبيض", bg: c(0xE6E8EC), key: c(0xFFFFFF), special: c(0xD5D8DF), text: c(0x0B0B0C), sub: c(0x63666F), pressed: c(0xC4C8D1), dark: false)
    static let black = Theme(id: "black", name: "أسود", bg: c(0x000000), key: c(0x202126), special: c(0x121316), text: c(0xFFFFFF), sub: c(0xA0A0A8), pressed: c(0x3A3A40), dark: true)
    static let gray = Theme(id: "gray", name: "رمادي", bg: c(0x1B1C1F), key: c(0x35373D), special: c(0x26282C), text: c(0xFFFFFF), sub: c(0xBFC1C8), pressed: c(0x555860), dark: true)
    static let all = [white, black, gray]

    static func of(_ cfg: Config, systemDark: Bool) -> Theme {
        if cfg.followSystem { return systemDark ? (cfg.theme == "gray" ? gray : black) : white }
        return all.first { $0.id == cfg.theme } ?? gray
    }

    static let accents: [(id: String, name: String, color: UIColor?)] = [
        ("mint", "نعناعي", c(0x4FC39A)), ("mono", "محايد", nil), ("green", "أخضر", c(0x2FA66A)), ("blue", "أزرق", c(0x2F7DE1)),
        ("orange", "برتقالي", c(0xE07A2B)), ("red", "أحمر", c(0xD8434E)),
    ]
    func accent(_ cfg: Config) -> UIColor { Theme.accents.first { $0.id == cfg.accent }?.color ?? text }
    func onAccent(_ cfg: Config) -> UIColor { cfg.accent == "mono" ? bg : cfg.accent == "mint" ? Theme.c(0x06281C) : .white }
}
