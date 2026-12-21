import SwiftUI
import TrackerCore

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xff) / 255,
                  green: Double((v >> 8) & 0xff) / 255,
                  blue: Double(v & 0xff) / 255,
                  opacity: 1)
    }
}

struct Theme {
    static let bg = Color(hex: "#faf8f5")
    static let sidebar = Color(hex: "#f3efe9")
    static let line = Color(hex: "#ebe5dc")
    static let text = Color(hex: "#2b2a33")
    static let muted = Color(hex: "#958f86")
    static let accent = Color(hex: "#7c5cff")
    static let accentSoft = Color(hex: "#f1ecff")
    static let late = Color(hex: "#f2994a")
    static let success = Color(hex: "#2fbf71")

    static let cardRadius: CGFloat = 12
    static let rowRadius: CGFloat = 10
    static let checkboxRadius: CGFloat = 5

    /// Fixed palette offered for project colours.
    static let projectColors = ["#f2b01e", "#ef5da8", "#3b8cff", "#a06cd5", "#b8a27a", "#2fbf71"]

    static func color(for view: TimeView) -> Color {
        switch view {
        case .today: Color(hex: "#f2b01e")
        case .thisWeek: Color(hex: "#ef5da8")
        case .thisMonth: Color(hex: "#3b8cff")
        case .upcoming: Color(hex: "#a06cd5")
        case .someday: Color(hex: "#b8a27a")
        }
    }
}
