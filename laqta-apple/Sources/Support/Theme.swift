import SwiftUI

enum Theme {
    static let bg = Color(red: 0.06, green: 0.06, blue: 0.07)
    static let panel = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let panel2 = Color(red: 0.17, green: 0.17, blue: 0.20)
    static let accent = Color(red: 0.13, green: 0.84, blue: 0.80)
    static let text2 = Color.white.opacity(0.6)
}

func formatTime(_ t: Double, fraction: Bool = false) -> String {
    let t = t.isFinite ? max(0, t) : 0
    let m = Int(t) / 60, s = Int(t) % 60
    if fraction {
        let f = min(9, Int((t - floor(t)) * 10))
        return String(format: "%02d:%02d.%d", m, s, f)
    }
    return String(format: "%02d:%02d", m, s)
}

func formatSeconds(_ t: Double) -> String {
    t < 10 ? String(format: "%.1fث", t) : String(format: "%.0fث", t)
}

extension Color {
    static func rgb(_ hex: String) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return (CGFloat((v >> 16) & 0xFF) / 255, CGFloat((v >> 8) & 0xFF) / 255, CGFloat(v & 0xFF) / 255)
    }
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension View {
    func rtl() -> some View { environment(\.layoutDirection, .rightToLeft) }
    func ltr() -> some View { environment(\.layoutDirection, .leftToRight) }
}

/// زر أداة في شريط الأدوات السفلي
struct ToolButton: View {
    let icon: String
    let title: String
    var tint: Color = .white
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19))
                Text(title).font(.system(size: 11)).lineLimit(1)
            }
            .foregroundStyle(enabled ? tint : Color.white.opacity(0.3))
            .frame(width: 62, height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
