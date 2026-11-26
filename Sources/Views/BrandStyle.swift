import SwiftUI

enum BrandStyle {
    static let background = Color(hex: "#0A0A0C")
    static let elevated = Color(hex: "#111114")
    static let card = Color(hex: "#16161A")
    static let cardHover = Color(hex: "#1C1C22")
    static let surface = Color(hex: "#1E1E24")
    static let border = Color.white.opacity(0.075)
    static let text = Color(hex: "#F0ECE4")
    static let secondary = Color(hex: "#9A9A9E")
    static let muted = Color(hex: "#5C5C62")
    static let accent = Color(hex: "#D4C5A0")
    static let accentHover = Color(hex: "#E2D5B4")
    static let danger = Color(hex: "#FF777A")

    static func display(_ size: CGFloat) -> Font {
        .custom("Outfit", size: size, relativeTo: .headline)
    }

    static func body(_ size: CGFloat) -> Font {
        .custom("Inter", size: size, relativeTo: .body)
    }
}

extension Color {
    init(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var integer: UInt64 = 0
        Scanner(string: value).scanHexInt64(&integer)
        let red = Double((integer >> 16) & 0xFF) / 255
        let green = Double((integer >> 8) & 0xFF) / 255
        let blue = Double(integer & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}
