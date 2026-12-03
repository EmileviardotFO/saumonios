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
        guard let regex = try? Regex(#"[−+\-]?\d[\d.,\u{202F}]*\s?(?:kt|%|€/kg|\$/kg|NOK/kg|kg|°C|tonnes|t\b|M\b)"#) else { return out }
        for match in text.matches(of: regex) {
            if let range = Range(match.range, in: out) {
                out[range].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return out
    }
}


// MARK: - Country marks (sober codes instead of emoji flags)

extension Fmt {
    /// "🇳🇴" -> "NO", Scottish flag -> "SCO", "🇪🇺" -> "EU"; plain codes are kept; anything else -> nil.
    nonisolated static func code(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        if s.unicodeScalars.contains(where: { $0.value == 0xE0067 }) { return "SCO" }
        let regional = s.unicodeScalars.filter { (0x1F1E6...0x1F1FF).contains($0.value) }
        if regional.count == 2 {
            return String(regional.map { Character(UnicodeScalar($0.value - 0x1F1E6 + 65)!) })
        }
        let letters = s.trimmingCharacters(in: .whitespaces)
        if (2...3).contains(letters.count), letters.allSatisfy({ $0.isASCII && $0.isLetter }) { return letters.uppercased() }
        return nil
    }

    /// Removes emoji flags (and the space after them) from a label.
    nonisolated static func noFlags(_ s: String) -> String {
        var out = ""
        var skipSpace = false
        for ch in s {
            let isFlag = ch.unicodeScalars.contains { (0x1F1E6...0x1F1FF).contains($0.value) || $0.value == 0x1F3F4 }
            if isFlag { skipSpace = true; continue }
            if skipSpace && ch == " " { skipSpace = false; continue }
            skipSpace = false
            out.append(ch)
        }
        return out
    }
}

/// Country mark: a flat, drawn flag (no emoji) when we have it, otherwise the code in a small box.
struct CountryMark: View {
    let code: String
    var size: CGFloat = 30
    var body: some View {
        if FlatFlag.has(code) {
            FlatFlag(code: code)
                .frame(width: size * 1.2, height: size * 0.8)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .stroke(Color.primary.opacity(0.15), lineWidth: 0.75))
                .accessibilityLabel(code)
        } else {
            Text(code)
                .font(.system(size: size * (code.count > 2 ? 0.32 : 0.38), weight: .heavy, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(Color.deep)
                .frame(width: size * 1.2, height: size * 0.8)
                .background(Color.deep.opacity(0.10), in: RoundedRectangle(cornerRadius: size * 0.14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous).stroke(Color.deep.opacity(0.18), lineWidth: 0.75))
                .accessibilityLabel(code)
        }
    }
}

/// Flags drawn flat in vector, simplified: same weight and style as the rest of the app.
struct FlatFlag: View {
    let code: String

    static let known: Set<String> = ["NO", "FO", "IS", "DK", "SE", "FI", "SCO", "GB", "CL", "CA", "US", "JP", "CN", "EU",
                                      "BR", "FR", "IT", "DE", "PL", "NL", "ES", "BE", "LT", "IE", "RU", "UA", "AT", "CH",
                                      "KR", "IL", "TH", "MX", "AU", "NZ", "LV", "EE", "HK", "TW", "SG", "AE", "VN"]
    static func has(_ c: String) -> Bool { known.contains(c.uppercased()) }

    static func c(_ hex: String) -> Color { Color(hex: hex) }

    var body: some View {
        Canvas { ctx, sz in
            let W = sz.width, H = sz.height
            let all = CGRect(x: 0, y: 0, width: W, height: H)
            let black = FlatFlag.c("#1a1a1a")
            func fill(_ r: CGRect, _ col: Color) { ctx.fill(Path(r), with: .color(col)) }
            func hbands(_ cols: [Color], _ weights: [CGFloat]? = nil) {
                let w = weights ?? Array(repeating: 1, count: cols.count)
                let tot = w.reduce(0, +); var y: CGFloat = 0
                for (i, col) in cols.enumerated() { let h = H * w[i] / tot; fill(CGRect(x: 0, y: y, width: W, height: h + 0.5), col); y += h }
            }
            func vbands(_ cols: [Color]) {
                let w = W / CGFloat(cols.count)
                for (i, col) in cols.enumerated() { fill(CGRect(x: CGFloat(i) * w, y: 0, width: w + 0.5, height: H), col) }
            }
            func nordic(_ field: Color, _ cross: Color, _ border: Color? = nil) {
                fill(all, field)
                let cx = H * 0.5
                if let border {
                    let b = H * 0.26
                    fill(CGRect(x: cx - b / 2, y: 0, width: b, height: H), border)
                    fill(CGRect(x: 0, y: H / 2 - b / 2, width: W, height: b), border)
                }
                let t = H * (border == nil ? 0.2 : 0.13)
                fill(CGRect(x: cx - t / 2, y: 0, width: t, height: H), cross)
                fill(CGRect(x: 0, y: H / 2 - t / 2, width: W, height: t), cross)
            }
            func centredCross(_ field: Color, _ cross: Color, _ t: CGFloat) {
                fill(all, field)
                fill(CGRect(x: W / 2 - t / 2, y: 0, width: t, height: H), cross)
                fill(CGRect(x: 0, y: H / 2 - t / 2, width: W, height: t), cross)
            }
            func diagonals(_ col: Color, _ width: CGFloat) {
                var p = Path(); p.move(to: .zero); p.addLine(to: CGPoint(x: W, y: H))
                p.move(to: CGPoint(x: W, y: 0)); p.addLine(to: CGPoint(x: 0, y: H))
                ctx.stroke(p, with: .color(col), lineWidth: width)
            }
            func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ col: Color) {
                var p = Path()
                for i in 0..<10 {
                    let a = Double(i) * .pi / 5 - .pi / 2
                    let rr = i % 2 == 0 ? r : r * 0.42
                    let pt = CGPoint(x: cx + rr * CGFloat(cos(a)), y: cy + rr * CGFloat(sin(a)))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath(); ctx.fill(p, with: .color(col))
            }
            func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ col: Color) {
                ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)), with: .color(col))
            }
            func unionJack(in r: CGRect) {
                var g = ctx; g.clip(to: Path(r))
                g.fill(Path(r), with: .color(FlatFlag.c("#012169")))
                var d = Path(); d.move(to: r.origin); d.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                d.move(to: CGPoint(x: r.maxX, y: r.minY)); d.addLine(to: CGPoint(x: r.minX, y: r.maxY))
                g.stroke(d, with: .color(.white), lineWidth: r.height * 0.3)
                g.stroke(d, with: .color(FlatFlag.c("#c8102e")), lineWidth: r.height * 0.1)
                let wt = r.height * 0.33, rt = r.height * 0.2
                g.fill(Path(CGRect(x: r.midX - wt / 2, y: r.minY, width: wt, height: r.height)), with: .color(.white))
                g.fill(Path(CGRect(x: r.minX, y: r.midY - wt / 2, width: r.width, height: wt)), with: .color(.white))
                g.fill(Path(CGRect(x: r.midX - rt / 2, y: r.minY, width: rt, height: r.height)), with: .color(FlatFlag.c("#c8102e")))
                g.fill(Path(CGRect(x: r.minX, y: r.midY - rt / 2, width: r.width, height: rt)), with: .color(FlatFlag.c("#c8102e")))
            }

            switch code.uppercased() {
            case "NO": nordic(FlatFlag.c("#ba0c2f"), FlatFlag.c("#00205b"), .white)
            case "FO": nordic(.white, FlatFlag.c("#ef303e"), FlatFlag.c("#005eb8"))
            case "IS": nordic(FlatFlag.c("#02529c"), FlatFlag.c("#dc1e35"), .white)
            case "DK": nordic(FlatFlag.c("#c8102e"), .white)
            case "SE": nordic(FlatFlag.c("#006aa7"), FlatFlag.c("#fecc00"))
            case "FI": nordic(.white, FlatFlag.c("#002f6c"))
            case "SCO": fill(all, FlatFlag.c("#005eb8")); diagonals(.white, H * 0.2)
            case "GB": unionJack(in: all)
            case "CL":
                hbands([.white, FlatFlag.c("#d52b1e")])
                fill(CGRect(x: 0, y: 0, width: H * 0.5, height: H * 0.5), FlatFlag.c("#0039a6"))
                star(H * 0.25, H * 0.25, H * 0.13, .white)
            case "CA":
                fill(all, .white)
                fill(CGRect(x: 0, y: 0, width: W * 0.25, height: H), FlatFlag.c("#d80621"))
                fill(CGRect(x: W * 0.75, y: 0, width: W * 0.25, height: H), FlatFlag.c("#d80621"))
                var leaf = ctx.resolve(Image(systemName: "leaf.fill"))
                leaf.shading = .color(FlatFlag.c("#d80621"))
                ctx.draw(leaf, in: CGRect(x: W / 2 - H * 0.3, y: H * 0.2, width: H * 0.6, height: H * 0.6))
            case "US":
                hbands((0..<7).map { $0 % 2 == 0 ? FlatFlag.c("#b22234") : .white })
                fill(CGRect(x: 0, y: 0, width: W * 0.42, height: H * 4 / 7), FlatFlag.c("#3c3b6e"))
                for i in 0..<3 { for j in 0..<2 {
                    disc(W * 0.07 + CGFloat(i) * W * 0.14, H * 0.14 + CGFloat(j) * H * 0.29, H * 0.035, .white)
                } }
            case "JP": fill(all, .white); disc(W / 2, H / 2, H * 0.3, FlatFlag.c("#bc002d"))
            case "CN", "HK":
                fill(all, FlatFlag.c("#de2910")); star(W * 0.18, H * 0.3, H * 0.17, FlatFlag.c("#ffde00"))
            case "TW":
                fill(all, FlatFlag.c("#fe0000"))
                fill(CGRect(x: 0, y: 0, width: W * 0.5, height: H * 0.5), FlatFlag.c("#000095"))
                disc(W * 0.25, H * 0.25, H * 0.1, .white)
            case "EU":
                fill(all, FlatFlag.c("#003399"))
                for k in 0..<12 {
                    let a = Double(k) * .pi / 6
                    star(W / 2 + H * 0.3 * CGFloat(cos(a)), H / 2 + H * 0.3 * CGFloat(sin(a)), H * 0.06, FlatFlag.c("#ffcc00"))
                }
            case "BR":
                fill(all, FlatFlag.c("#009c3b"))
                var d = Path()
                d.move(to: CGPoint(x: W / 2, y: H * 0.1)); d.addLine(to: CGPoint(x: W * 0.92, y: H / 2))
                d.addLine(to: CGPoint(x: W / 2, y: H * 0.9)); d.addLine(to: CGPoint(x: W * 0.08, y: H / 2)); d.closeSubpath()
                ctx.fill(d, with: .color(FlatFlag.c("#ffdf00")))
                disc(W / 2, H / 2, H * 0.22, FlatFlag.c("#002776"))
            case "FR": vbands([FlatFlag.c("#0055a4"), .white, FlatFlag.c("#ef4135")])
            case "IT": vbands([FlatFlag.c("#009246"), .white, FlatFlag.c("#ce2b37")])
            case "IE": vbands([FlatFlag.c("#169b62"), .white, FlatFlag.c("#ff883e")])
            case "BE": vbands([black, FlatFlag.c("#fdda24"), FlatFlag.c("#ef3340")])
            case "MX": vbands([FlatFlag.c("#006847"), .white, FlatFlag.c("#ce1126")])
            case "DE": hbands([black, FlatFlag.c("#dd0000"), FlatFlag.c("#ffce00")])
            case "PL": hbands([.white, FlatFlag.c("#dc143c")])
            case "NL": hbands([FlatFlag.c("#ae1c28"), .white, FlatFlag.c("#21468b")])
            case "ES": hbands([FlatFlag.c("#aa151b"), FlatFlag.c("#f1bf00"), FlatFlag.c("#aa151b")], [1, 2, 1])
            case "LT": hbands([FlatFlag.c("#fdb913"), FlatFlag.c("#006a44"), FlatFlag.c("#c1272d")])
            case "LV": hbands([FlatFlag.c("#9e3039"), .white, FlatFlag.c("#9e3039")], [2, 1, 2])
            case "EE": hbands([FlatFlag.c("#0072ce"), black, .white])
            case "RU": hbands([.white, FlatFlag.c("#0039a6"), FlatFlag.c("#d52b1e")])
            case "UA": hbands([FlatFlag.c("#0057b7"), FlatFlag.c("#ffd700")])
            case "AT": hbands([FlatFlag.c("#ed2939"), .white, FlatFlag.c("#ed2939")])
            case "TH": hbands([FlatFlag.c("#a51931"), .white, FlatFlag.c("#2d2a4a"), .white, FlatFlag.c("#a51931")], [1, 1, 2, 1, 1])
            case "AE":
                hbands([FlatFlag.c("#00732f"), .white, black])
                fill(CGRect(x: 0, y: 0, width: W * 0.25, height: H), FlatFlag.c("#ff0000"))
            case "CH": fill(all, FlatFlag.c("#da291c"))
                fill(CGRect(x: W / 2 - H * 0.09, y: H * 0.2, width: H * 0.18, height: H * 0.6), .white)
                fill(CGRect(x: W / 2 - H * 0.3, y: H / 2 - H * 0.09, width: H * 0.6, height: H * 0.18), .white)
            case "KR":
                fill(all, .white)
                disc(W / 2, H / 2, H * 0.25, FlatFlag.c("#003478"))
                var top = Path(); top.addArc(center: CGPoint(x: W / 2, y: H / 2), radius: H * 0.25,
                                             startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                top.closeSubpath(); ctx.fill(top, with: .color(FlatFlag.c("#cd2e3a")))
            case "IL":
                fill(all, .white)
                fill(CGRect(x: 0, y: H * 0.1, width: W, height: H * 0.14), FlatFlag.c("#0038b8"))
                fill(CGRect(x: 0, y: H * 0.76, width: W, height: H * 0.14), FlatFlag.c("#0038b8"))
                star(W / 2, H / 2, H * 0.18, FlatFlag.c("#0038b8"))
            case "SG":
                hbands([FlatFlag.c("#ef3340"), .white])
                disc(W * 0.2, H * 0.25, H * 0.15, .white)
            case "VN": fill(all, FlatFlag.c("#da251d")); star(W / 2, H / 2, H * 0.3, FlatFlag.c("#ffff00"))
            case "AU", "NZ":
                fill(all, FlatFlag.c("#012169"))
                unionJack(in: CGRect(x: 0, y: 0, width: W / 2, height: H / 2))
                let sc = code.uppercased() == "NZ" ? FlatFlag.c("#c8102e") : Color.white
                star(W * 0.25, H * 0.75, H * 0.12, .white)
                star(W * 0.75, H * 0.3, H * 0.08, sc); star(W * 0.75, H * 0.8, H * 0.08, sc)
                star(W * 0.65, H * 0.52, H * 0.08, sc); star(W * 0.86, H * 0.47, H * 0.07, sc)
            default: fill(all, Color.deep.opacity(0.2))
            }
        }
    }
}

// MARK: - Product icons (drawn, flat): whole fish, fillet with its fat lines, frozen = same with a snowflake

struct ProductIcon: View {
    let kind: String          // fresh_whole, frozen_whole, fresh_fillet, frozen_fillet, smoked, prepared, coho, coho_frozen
    var size: CGFloat = 30

    private var frozen: Bool { kind.hasPrefix("frozen") || kind == "coho_frozen" }
    private var base: String {
        switch kind {
        case "frozen_whole": return "fresh_whole"
        case "frozen_fillet": return "fresh_fillet"
        case "coho_frozen": return "coho"
        default: return kind
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, sz in draw(&ctx, sz) }
                .frame(width: size * 1.25, height: size * 0.85)
            if frozen {
                Image(systemName: "snowflake")
                    .font(.system(size: size * 0.32, weight: .bold))
                    .foregroundStyle(Color(red: 0.18, green: 0.47, blue: 0.82))
                    .padding(2)
                    .background(Circle().fill(Color.card))
                    .overlay(Circle().stroke(Color(red: 0.18, green: 0.47, blue: 0.82).opacity(0.35), lineWidth: 0.75))
                    .offset(x: -size * 0.12, y: -size * 0.14)
            }
        }
        .accessibilityLabel(kind.replacingOccurrences(of: "_", with: " "))
    }

    private func draw(_ ctx: inout GraphicsContext, _ sz: CGSize) {
        let W = sz.width, H = sz.height
        let salmon = Color(red: 0.95, green: 0.55, blue: 0.40)
        let smoked = Color(red: 0.84, green: 0.38, blue: 0.24)
        switch base {
        case "fresh_fillet", "smoked", "prepared":
            // A fillet: thick rounded end on the left, tapering to the tail on the right
            var f = Path()
            f.move(to: CGPoint(x: W * 0.06, y: H * 0.42))
            f.addCurve(to: CGPoint(x: W * 0.96, y: H * 0.40), control1: CGPoint(x: W * 0.20, y: H * 0.02), control2: CGPoint(x: W * 0.70, y: H * 0.12))
            f.addCurve(to: CGPoint(x: W * 0.10, y: H * 0.80), control1: CGPoint(x: W * 0.72, y: H * 0.86), control2: CGPoint(x: W * 0.30, y: H * 1.02))
            f.addCurve(to: CGPoint(x: W * 0.06, y: H * 0.42), control1: CGPoint(x: W * 0.00, y: H * 0.70), control2: CGPoint(x: W * 0.00, y: H * 0.52))
            f.closeSubpath()
            ctx.fill(f, with: .color(base == "smoked" ? smoked : salmon))
            // the white fat lines, slanted like on a real fillet
            var g = ctx
            g.clip(to: f)
            for i in 0..<5 {
                let x0 = W * (0.20 + CGFloat(i) * 0.15)
                var l = Path()
                l.move(to: CGPoint(x: x0, y: H * 0.05))
                l.addQuadCurve(to: CGPoint(x: x0 - W * 0.08, y: H * 0.98), control: CGPoint(x: x0 + W * 0.06, y: H * 0.5))
                g.stroke(l, with: .color(.white.opacity(base == "smoked" ? 0.55 : 0.8)), lineWidth: max(1, H * 0.06))
            }
            if base == "prepared" {
                // cut into portions
                for x in [0.38, 0.66] {
                    var c = Path(); c.move(to: CGPoint(x: W * x, y: 0)); c.addLine(to: CGPoint(x: W * x, y: H))
                    g.stroke(c, with: .color(Color.card), lineWidth: max(1.5, W * 0.05))
                }
            }
        default:
            // A whole salmon: body, tail, eye; coho in its silver-pink
            let body = base == "coho" ? Color(red: 0.70, green: 0.50, blue: 0.56) : Color(red: 0.45, green: 0.55, blue: 0.62)
            var b = Path()
            b.move(to: CGPoint(x: W * 0.04, y: H * 0.52))
            b.addCurve(to: CGPoint(x: W * 0.74, y: H * 0.50), control1: CGPoint(x: W * 0.22, y: H * 0.08), control2: CGPoint(x: W * 0.56, y: H * 0.14))
            b.addCurve(to: CGPoint(x: W * 0.04, y: H * 0.52), control1: CGPoint(x: W * 0.56, y: H * 0.92), control2: CGPoint(x: W * 0.22, y: H * 0.92))
            b.closeSubpath()
            ctx.fill(b, with: .color(body))
            var t = Path()
            t.move(to: CGPoint(x: W * 0.70, y: H * 0.50))
            t.addLine(to: CGPoint(x: W * 0.97, y: H * 0.22))
            t.addQuadCurve(to: CGPoint(x: W * 0.97, y: H * 0.80), control: CGPoint(x: W * 0.88, y: H * 0.51))
            t.closeSubpath()
            ctx.fill(t, with: .color(body))
            // salmon-coloured belly line
            var s = ctx
            s.clip(to: b)
            s.fill(Path(CGRect(x: 0, y: H * 0.56, width: W, height: H * 0.10)), with: .color(salmon.opacity(0.9)))
            ctx.fill(Path(ellipseIn: CGRect(x: W * 0.15, y: H * 0.36, width: H * 0.11, height: H * 0.11)), with: .color(.white))
        }
    }
}
