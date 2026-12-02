import SwiftUI
import UIKit

extension Color {
    /// Colour that changes between light and dark mode.
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .dark ? dark : light)
        })
    }

    init(hex: String) { self.init(uiColor: UIColor(hex: hex)) }

    // The green of the website, brighter in dark mode so it stays readable.
    static let deep = Color(light: "#0d5a44", dark: "#3ccf8e")
    static let lastYear = Color(light: "#c9d6cd", dark: "#3b5247")
    static let alt = Color(light: "#e8a13a", dark: "#f0b458")
    static let up = Color(light: "#1c8a63", dark: "#4fd39b")
    static let down = Color(light: "#b4471f", dark: "#ff9a72")

    // Warm, green-tinted surfaces instead of pure black / grey.
    static let appBackground = Color(light: "#f1f5f0", dark: "#07110d")
    static let card = Color(light: "#ffffff", dark: "#12201a")
    static let cardStroke = Color(light: "#e2eae4", dark: "#1d3128")
    static let heroTop = Color(light: "#1f9a6d", dark: "#1b8560")
    static let heroBottom = Color(light: "#0a4a37", dark: "#093526")
    static let salmon = Color(light: "#e8623a", dark: "#ff8a65")

    /// Series colours of the JSON, adapted to dark mode where needed.
    static func series(_ hex: String) -> Color {
        switch hex.lowercased() {
        case "#0d5a44": return .deep
        case "#c9d6cd": return .lastYear
        case "#e8a13a": return .alt
        default: return Color(hex: hex)
        }
    }
}

extension UIColor {
    nonisolated convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 3 {
            let r = (v >> 8) & 0xF, g = (v >> 4) & 0xF, b = v & 0xF
            self.init(red: CGFloat(r * 17) / 255, green: CGFloat(g * 17) / 255, blue: CGFloat(b * 17) / 255, alpha: 1)
        } else {
            self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                      blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
    }
}

enum Fmt {
    /// 2872.5 -> "2 873", 164.125 -> "164", 74.9 -> "74.9"
    static func number(_ v: Double, decimals: Int? = nil) -> String {
        let d = decimals ?? (abs(v) >= 100 ? 0 : 1)
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_GB")
        f.groupingSeparator = "\u{202F}"
        f.minimumFractionDigits = d
        f.maximumFractionDigits = d
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    /// -11.08 -> "−11.1 %"
    static func change(_ v: Double) -> String {
        let s = number(abs(v), decimals: 1)
        return (v > 0.05 ? "+" : v < -0.05 ? "−" : "") + s + "\u{202F}%"
    }

    /// Unit read from the label of a figure, so a number is never shown without it.
    static func unit(in label: String) -> String {
        let l = label.lowercased()
        if l.contains("thousand tonnes") || l.contains(" kt") { return "kt" }
        if l.contains("million") { return "M" }
        if l.contains("$/kg") { return "$/kg" }
        if l.contains("nok/kg") { return "NOK/kg" }
        if l.contains("°c") { return "°C" }
        if l.contains("% of") || l.hasSuffix(" %") || l.contains(", %") { return "%" }
        if l.contains("tonnes") { return "t" }
        return ""
    }

    static func value(_ v: Double, unit: String, decimals: Int? = nil) -> String {
        unit.isEmpty ? number(v, decimals: decimals) : number(v, decimals: decimals) + "\u{202F}" + unit
    }

    /// "-5.8 %" -> "−5.8 %" (true minus sign, same width as plus).
    static func minus(_ s: String) -> String {
        s.hasPrefix("-") ? "−" + s.dropFirst() : s
    }

    static func changeColor(_ v: Double) -> Color { v > 0.05 ? .up : v < -0.05 ? .down : .secondary }

    private static let isoDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func day(_ iso: String?) -> Date? { iso.flatMap { isoDay.date(from: String($0.prefix(10))) } }

    /// Bold for every figure with a unit ("164.1 kt", "-11 %", "6.2 kg"), so the eye finds them in long text.
    static func emphasised(_ raw: String) -> AttributedString {
        // Non-breaking space between a figure and its unit, so "−5.8 %" never splits across two lines.
        let text = raw.replacingOccurrences(of: #"(\d) (?=(kt|%|kg|tonnes|t\b|M\b))"#, with: "$1\u{00A0}",
                                            options: .regularExpression)
        var out = AttributedString(text)
        guard let regex = try? Regex(#"[−+\-]?\d[\d.,\u{202F}]*\s?(?:kt|%|kg|tonnes|t\b|M\b)"#) else { return out }
        for match in text.matches(of: regex) {
            if let range = Range(match.range, in: out) {
                out[range].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return out
    }
}
