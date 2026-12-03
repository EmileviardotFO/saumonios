import SwiftUI
import Charts

// Norway, Generations page: big fish by quarter, grades, smolts, growth, zones.
// Colours: slate blue for this year, greys for earlier years, hatched blue for forecasts.

enum GC {
    static let blue = Color(light: "#185FA5", dark: "#5DA0E6")
    static let light = Color(light: "#85B7EB", dark: "#3E77B5")
    static let dark = Color(light: "#0C447C", dark: "#9CC8F2")
    static let pale = Color(light: "#E6F1FB", dark: "#16314D")
    static let grey1 = Color(light: "#EDEBE4", dark: "#3A3936")
    static let grey2 = Color(light: "#D3D1C7", dark: "#5F5E5A")
    static let grey3 = Color(light: "#888780", dark: "#9A9890")
    static let coral = Color(light: "#D85A30", dark: "#F0997B")
    static let up = Color(light: "#3B6D11", dark: "#97C459")
    static let down = Color(light: "#A32D2D", dark: "#F09595")
}

func pctChange(_ a: Double?, _ b: Double?) -> Double? {
    guard let a, let b, b != 0 else { return nil }
    return (a / b - 1) * 100
}

private extension Array {
    subscript(item i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

func signed(_ v: Double) -> String { (v >= 0 ? "+" : "") + String(format: "%.0f", v) + " %" }

/// The summary at the top of the page.
struct GenInsight: View {
    let gen: GenData
    var body: some View {
        IntroCard(text: gen.insight.points.joined(separator: "\n"), title: gen.insight.title)
    }
}

/// Everything under the summary.
struct GenerationsView: View {
    let gen: GenData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let s = gen.six {
                SectionLabel("Big fish")
                GenCard { QuarterChart(block: s) }
            }
            if let f = gen.five {
                GenCard {
                    QuarterChart(block: f)
                    if !gen.reliability.isEmpty {
                        Text("Forecast errors, replayed since 2021. " + gen.reliability)
                            .font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
                    }
                }
            }
            if let g = gen.grades {
                SectionLabel("Grades")
                GenCard { GradesChart(grades: g) }
            }
            if !gen.smolt.isEmpty {
                SectionLabel("Smolts")
                GenCard { SmoltChart(rows: gen.smolt) }
            }
            SectionLabel("Growth")
            if let g = gen.growth {
                GenCard { GrowthChart(growth: g) }
            }
            if !gen.tgc.isEmpty {
                GenCard {
                    TGCChart(months: gen.tgc)
                    if !gen.zones.isEmpty {
                        Divider().padding(.vertical, 4)
                        ZoneRanking(gen: gen)
                    }
                }
            }
            if !gen.zones.isEmpty {
                GenCard { ZonesBlock(gen: gen) }
            }
            if !gen.factors.isEmpty {
                SectionLabel("What could tip the forecast")
                GenCard { FactorList(factors: gen.factors) }
            }
            SectionLabel("How reliable")
            GenCard { Reliability(gen: gen) }
        }
    }
}

struct SectionLabel: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.top, 8).padding(.horizontal, 4)
    }
}

struct GenCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.cardStroke, lineWidth: 0.5))
    }
}

struct CardTitle: View {
    let title: String
    var note: String? = nil
    var body: some View {
        (Text(title).font(.subheadline.weight(.semibold))
         + Text(note.map { "  (\($0))" } ?? "").font(.caption).foregroundColor(.secondary))
    }
}

struct VLine: Shape {
    func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
}

/// Diagonal stripes, for forecasts.
struct Hatch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = -r.height
        while x < r.width {
            p.move(to: CGPoint(x: r.minX + x, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + x + r.height, y: r.minY))
            x += 4
        }
        return p
    }
}

// MARK: - 6 kg+ and 5 kg+ by quarter

/// Shared with the Big fish page (BigFishView).
struct QuarterChart: View {
    let block: GenData.Quarters
    var actualLabel = "Register"
    private let colors = [GC.grey1, GC.grey2, GC.grey3]

    var body: some View {
        let mx = max(1, block.groups.flatMap { $0.vals.compactMap { $0 } }.max() ?? 1)
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: block.title, note: block.note)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(block.groups.enumerated()), id: \.offset) { i, g in
                    group(g, mx: mx)
                        .overlay(alignment: .leading) {
                            if i > 0 {
                                VLine().stroke(Color.gray.opacity(0.45), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))
                                    .frame(width: 1)
                            }
                        }
                }
            }
            HStack(spacing: 12) {
                legend(GC.grey1, "3 years earlier"); legend(GC.grey2, "2 years"); legend(GC.grey3, "1 year")
            }
            HStack(spacing: 12) {
                legend(GC.blue, actualLabel)
                HStack(spacing: 4) {
                    ZStack { RoundedRectangle(cornerRadius: 2).fill(GC.pale); Hatch().stroke(GC.light, lineWidth: 1.2).clipShape(RoundedRectangle(cornerRadius: 2)) }
                        .frame(width: 9, height: 9)
                    Text("Forecast").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 9, height: 9); Text(t).font(.caption2).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func group(_ g: GenData.QuarterGroup, mx: Double) -> some View {
        let cur = g.vals.last ?? nil
        let ly = g.vals.count > 2 ? g.vals[2] : nil
        let ly2 = g.vals.count > 1 ? g.vals[1] : nil
        VStack(spacing: 3) {
            Text(cur.map { String(format: "%.0f kt", $0) } ?? "–")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(g.forecast ? GC.blue : .primary)
            change(pctChange(cur, ly), "n-1")
            change(pctChange(cur, ly2), "n-2")
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<4, id: \.self) { j in
                    let v = j < g.vals.count ? (g.vals[j] ?? 0) : 0
                    let h = CGFloat(v / mx) * 110
                    if j == 3 && g.forecast {
                        ZStack {
                            RoundedRectangle(cornerRadius: 1.5).fill(GC.pale)
                            Hatch().stroke(GC.light, lineWidth: 1.2).clipShape(RoundedRectangle(cornerRadius: 1.5))
                            RoundedRectangle(cornerRadius: 1.5).stroke(GC.light, lineWidth: 1)
                        }
                        .frame(width: 7, height: max(h, 1))
                    } else {
                        RoundedRectangle(cornerRadius: 1.5).fill(j == 3 ? GC.blue : colors[j]).frame(width: 7, height: max(h, 1))
                    }
                }
            }
            .frame(height: 112, alignment: .bottom)
            Text(g.label).font(.caption2.weight(g.forecast ? .semibold : .regular))
                .foregroundStyle(g.forecast ? GC.blue : .secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func change(_ v: Double?, _ tag: String) -> some View {
        if let v {
            Text("\(signed(v)) \(tag)").font(.system(size: 9, weight: .semibold).monospacedDigit())
                .foregroundStyle(v >= 0 ? GC.up : GC.down).lineLimit(1).minimumScaleFactor(0.7)
        } else {
            Text(" ").font(.system(size: 9))
        }
    }
}

// MARK: - Grades

private struct GradesChart: View {
    let grades: GenData.Grades
    var body: some View {
        let mx = grades.rows.map(\.vol).max() ?? 1
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(title: "Downgraded to production grade", note: "\(grades.span) each year")
            ForEach(grades.rows, id: \.year) { r in
                let last = r.year == grades.rows.last?.year
                HStack(spacing: 8) {
                    Text(String(r.year)).font(.caption.weight(last ? .semibold : .regular)).foregroundStyle(last ? .primary : .secondary)
                        .frame(width: 34, alignment: .leading)
                    GeometryReader { geo in
                        let w = geo.size.width * CGFloat(r.vol / mx)
                        HStack(spacing: 0) {
                            Rectangle().fill(last ? GC.light : GC.pale).frame(width: w * CGFloat(1 - r.prodKt / r.vol))
                            Rectangle().fill(GC.coral).frame(width: w * CGFloat(r.prodKt / r.vol))
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .frame(height: 11)
                    HStack(spacing: 4) {
                        Text(String(format: "%.0f kt", r.prodKt)).font(.caption.weight(.semibold).monospacedDigit())
                        Text(String(format: "%.1f %%", r.prodPct)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .frame(width: 86, alignment: .trailing)
                }
            }
            HStack(spacing: 12) {
                HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(GC.light).frame(width: 9, height: 9); Text("Superior and ordinary").font(.caption2).foregroundStyle(.secondary) }
                HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(GC.coral).frame(width: 9, height: 9); Text("Production grade").font(.caption2).foregroundStyle(.secondary) }
            }
            Text("Bar length: the whole slaughter. " + grades.note + " " + grades.source + ".")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Smolts

private struct SmoltChart: View {
    let rows: [GenData.Smolt]
    var body: some View {
        let mx = rows.map { $0.fullYear ?? $0.toMonth }.max() ?? 1
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(title: "Fewer smolts, heavier smolts", note: "put to sea, million")
            HStack {
                Text("").frame(width: 34)
                Text("To date · whole year").font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                Text("Weight after 1–3 months").font(.caption2).foregroundStyle(.secondary).frame(width: 128, alignment: .leading)
            }
            ForEach(rows, id: \.year) { r in
                let last = r.year == rows.last?.year
                HStack(spacing: 8) {
                    Text(String(r.year)).font(.caption.weight(last ? .semibold : .regular)).foregroundStyle(last ? .primary : .secondary)
                        .frame(width: 34, alignment: .leading)
                    GeometryReader { geo in
                        let full = r.fullYear ?? r.toMonth
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(GC.grey1).frame(width: geo.size.width * CGFloat(full / mx))
                            RoundedRectangle(cornerRadius: 3).fill(last ? GC.grey3 : GC.grey2).frame(width: geo.size.width * CGFloat(r.toMonth / mx))
                            Text(String(format: "%.0f", r.toMonth) + (r.fullYear.map { String(format: " · %.0f", $0) } ?? ""))
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.primary).padding(.leading, 5)
                        }
                    }
                    .frame(height: 15)
                    GeometryReader { geo in
                        let w = r.w ?? 0
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(last ? GC.blue : GC.light)
                                .frame(width: geo.size.width * CGFloat(max(0, min(1, (w - 0.6) / 0.6))))
                        }
                    }
                    .frame(width: 44, height: 9)
                    Text((r.w.map { String(format: "%.2f kg", $0) } ?? "–") + (r.share1kg.map { String(format: " · %.0f %%", $0) } ?? ""))
                        .font(.caption2.monospacedDigit()).frame(width: 78, alignment: .leading)
                }
            }
            Text("Dark: put to sea from January to the latest register month. Light: the whole year. % = share of smolts above 1 kg.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Growth

private struct GrowthChart: View {
    let growth: GenData.Growth
    @State private var harvest = true

    struct P: Identifiable { let id = UUID(); let x: Int; let label: String; let s: String; let v: Double }

    var body: some View {
        let set = harvest ? growth.harvest : growth.growing
        let pts = set.series.flatMap { s in s.vals.enumerated().compactMap { i, v in v.map { P(x: i, label: growth.labels[item: i] ?? "", s: s.name, v: $0) } } }
        let names = set.series.map(\.name)
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Weight by month", note: "kg round weight, same calendar months")
            Picker("", selection: $harvest) {
                Text("\(growth.harvest.title) · in harvest").tag(true)
                Text("\(growth.growing.title) · growing").tag(false)
            }
            .pickerStyle(.segmented)
            Chart(pts) { p in
                LineMark(x: .value("Month", p.x), y: .value("kg", p.v), series: .value("Generation", p.s))
                    .foregroundStyle(by: .value("Generation", p.s))
                    .lineStyle(StrokeStyle(lineWidth: p.s == names.last ? 2 : 1.2))
                    .interpolationMethod(.monotone)
                if p.s == names.last {
                    PointMark(x: .value("Month", p.x), y: .value("kg", p.v))
                        .foregroundStyle(GC.blue).symbolSize(14)
                        .annotation(position: .top, spacing: 3) {
                            Text(String(format: "%.2f", p.v)).font(.system(size: 9, weight: .medium).monospacedDigit()).foregroundStyle(GC.blue)
                        }
                }
            }
            .chartForegroundStyleScale(domain: names, range: [GC.grey2, GC.grey3, GC.blue])
            .chartXAxis {
                AxisMarks(values: Array(0..<growth.labels.count)) { v in
                    AxisValueLabel { Text(growth.labels[item: v.as(Int.self) ?? 0] ?? "").font(.caption2) }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(stroke: StrokeStyle(lineWidth: 0.4)); AxisValueLabel().font(.caption2) } }
            .chartLegend(position: .bottom, spacing: 6)
            .frame(height: 190)
            if let a = set.series.last?.vals.last ?? nil, set.series.count > 1, let b = set.series[set.series.count - 2].vals.last ?? nil {
                Text("\(set.series.last!.name): \(String(format: "%.2f", a)) kg in the latest month, \(signed((a / b - 1) * 100)) against \(set.series[set.series.count - 2].name) at the same age.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct TGCChart: View {
    let months: [GenData.MonthPair]
    struct P: Identifiable { let id = UUID(); let x: Int; let s: String; let v: Double }
    var body: some View {
        let pts = months.enumerated().flatMap { i, m in
            [m.ly.map { P(x: i, s: "A year earlier", v: $0) }, m.cur.map { P(x: i, s: "Last 12 months", v: $0) }].compactMap { $0 }
        }
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "TGC by month", note: "growth per degree-day, all generations")
            Chart(pts) { p in
                LineMark(x: .value("Month", p.x), y: .value("TGC", p.v), series: .value("", p.s))
                    .foregroundStyle(by: .value("", p.s))
                    .lineStyle(StrokeStyle(lineWidth: p.s == "Last 12 months" ? 1.8 : 1.1, dash: p.s == "Last 12 months" ? [] : [3, 3]))
            }
            .chartForegroundStyleScale(domain: ["A year earlier", "Last 12 months"], range: [GC.grey3, GC.blue])
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: Array(0..<months.count)) { v in
                    AxisValueLabel { Text(months[item: v.as(Int.self) ?? 0]?.label ?? "").font(.caption2) }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(stroke: StrokeStyle(lineWidth: 0.4)); AxisValueLabel().font(.caption2) } }
            .chartLegend(position: .bottom, spacing: 6)
            .frame(height: 160)
            if let a = months.last?.cur, let b = months.last?.ly {
                Text("Latest month: \(String(format: "%.2f", a)), \(signed((a / b - 1) * 100)) on a year.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Zones

private struct ZonesBlock: View {
    let gen: GenData
    @State private var sel = 0
    @State private var ytd = false
    @State private var allFarmers = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CardTitle(title: "Zones", note: "G\(gen.old) · tap a zone")
                Spacer()
                Button { withAnimation(.snappy) { sel = 0 } } label: {
                    Text("All Norway").font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(sel == 0 ? GC.dark : Color.clear, in: Capsule())
                        .foregroundStyle(sel == 0 ? Color.white : Color.primary)
                        .overlay(Capsule().stroke(GC.grey2, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
            Picker("", selection: $ytd) {
                Text(gen.spanRecent).tag(false)
                Text("So far this year").tag(true)
            }
            .pickerStyle(.segmented)
            if let z = zone {
                Text(z.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                HStack(alignment: .top, spacing: 10) {
                    if let m = gen.map {
                        ZoneMapView(map: m, sel: $sel).frame(width: 150)
                    }
                    ZoneFigures(zone: z, ytd: ytd, span: ytd ? "since Jan" : gen.spanRecent)
                }
            }
            if let f = gen.farmers, let rows = f.byZone[String(sel)], !rows.isEmpty {
                Divider().padding(.vertical, 2)
                FarmerList(rows: rows, span: f.span, note: f.note, all: $allFarmers)
            }
        }
    }

    private var zone: GenData.Zone? { gen.zones.first { $0.po == sel } ?? gen.zones.first }
}

/// Every figure of a zone, in a compact list beside the map.
private struct ZoneFigures: View {
    let zone: GenData.Zone
    let ytd: Bool
    let span: String

    var body: some View {
        let p = ytd ? zone.ytd : zone.recent
        VStack(alignment: .leading, spacing: 6) {
            head("Fish")
            row("Fish left", zone.fish, "M", 1, good: 1)
            row("Avg weight", zone.w, "kg", 2, good: 1)
            head("Big fish")
            row("Above 5 kg", zone.s5, "%", 0, good: 1, points: true)
            row("Stock 6 kg+", zone.s6kt, "kt", 1, good: 1)
            head("Growth, \(span)")
            row("TGC", p.tgc, "", 2, good: 1)
            row("Sea temp.", p.temp, "°C", 1, good: 0, points: true)
            head("Losses and time, \(span)")
            row("Mortality", p.mort, "%", 1, good: -1, points: true)
            row("Age at harvest", p.hage, "mo", 1, good: 0, points: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func head(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(GC.blue).padding(.top, 3)
    }

    /// good: 1 = higher is better, -1 = lower is better, 0 = neutral
    private func row(_ label: String, _ v: [Double?], _ u: String, _ d: Int, good: Int, points: Bool = false) -> some View {
        let a = v.first ?? nil, b = v.count > 1 ? v[1] : nil
        var chg = "", col: Color = .secondary
        if let a, let b {
            let diff = a - b
            if points { chg = (diff >= 0 ? "+" : "") + String(format: "%.\(max(d, 1))f", diff) + (u == "%" ? " pt" : u.isEmpty ? "" : " \(u)") }
            else if b != 0 { chg = signed((a / b - 1) * 100) }
            col = good == 0 ? .secondary : ((diff >= 0) == (good > 0) ? GC.up : GC.down)
        }
        return VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(a.map { String(format: "%.\(d)f", $0) + (u.isEmpty ? "" : " \(u)") } ?? "–")
                    .font(.system(size: 15, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                if !chg.isEmpty {
                    Text(chg).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(col).lineLimit(1)
                }
            }
        }
    }
}

/// Farmers of the zone: expected harvest of the next two months, and how much of it is big fish.
private struct FarmerList: View {
    let rows: [GenData.Farmer]
    let span: String
    let note: String
    @Binding var all: Bool

    var body: some View {
        let shown = all ? rows : Array(rows.prefix(6))
        let mx = rows.compactMap(\.harvestT).max() ?? 1
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Farmers, expected harvest", note: "\(span), tonnes, sorted by 5 kg+")
            ForEach(shown, id: \.co) { f in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(f.co).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if (f.pd ?? 0) + (f.ila ?? 0) > 0 {
                            Text(((f.pd ?? 0) > 0 ? "PD " : "") + ((f.ila ?? 0) > 0 ? "ILA" : ""))
                                .font(.system(size: 9, weight: .bold)).foregroundStyle(GC.down)
                                .padding(.horizontal, 5).padding(.vertical, 1).background(GC.down.opacity(0.12), in: Capsule())
                        }
                        Spacer()
                        Text(f.s5.map { String(format: "%.0f %% 5 kg+", $0) } ?? "").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(GC.blue)
                    }
                    GeometryReader { geo in
                        let w = geo.size.width * CGFloat((f.harvestT ?? 0) / mx)
                        let h = max(f.harvestT ?? 1, 1)
                        HStack(spacing: 0) {
                            Rectangle().fill(GC.grey1).frame(width: w * CGFloat(max(0, h - (f.t5 ?? 0)) / h))
                            Rectangle().fill(GC.light).frame(width: w * CGFloat(max(0, (f.t5 ?? 0) - (f.t6 ?? 0)) / h))
                            Rectangle().fill(GC.dark).frame(width: w * CGFloat((f.t6 ?? 0) / h))
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .frame(height: 8)
                    HStack(spacing: 10) {
                        stat("Harvest", f.harvestT.map { String(format: "%.0f t", $0) })
                        stat("5 kg+", f.t5.map { String(format: "%.0f t", $0) })
                        stat("6 kg+", f.t6.map { String(format: "%.0f t", $0) })
                        stat("Sites", f.sites.map(String.init))
                        stat("Age", f.age.map { String(format: "%.1f mo", $0) })
                        stat("Cycle", f.cycle.map { String(format: "%.1f mo", $0) })
                    }
                }
                .padding(.vertical, 2)
            }
            if rows.count > 6 {
                Button(all ? "Show fewer" : "Show all \(rows.count) farmers") { withAnimation(.snappy) { all.toggle() } }
                    .font(.caption.weight(.semibold))
            }
            HStack(spacing: 12) {
                legend(GC.grey1, "Under 5 kg"); legend(GC.light, "5–6 kg"); legend(GC.dark, "6 kg+")
            }
            Text(note).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func stat(_ l: String, _ v: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(l).font(.system(size: 9)).foregroundStyle(.secondary)
            Text(v ?? "–").font(.system(size: 11, weight: .semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 9, height: 9); Text(t).font(.caption2).foregroundStyle(.secondary) }
    }
}

private struct ZoneRanking: View {
    let gen: GenData
    @State private var ytd = false
    var body: some View {
        let rows = gen.zones.filter { $0.po > 0 }.compactMap { z -> (GenData.Zone, Double, Double?)? in
            let p = ytd ? z.ytd : z.recent
            guard let a = p.tgc.first ?? nil else { return nil }
            return (z, a, p.tgc.count > 1 ? p.tgc[1] : nil)
        }.sorted { $0.1 > $1.1 }
        let mx = max(3.4, rows.map(\.1).max() ?? 3.4)
        VStack(alignment: .leading, spacing: 7) {
            CardTitle(title: "Zones ranked by TGC", note: "G\(gen.old), bar: this year · tick: a year earlier")
            Picker("", selection: $ytd) {
                Text(gen.spanRecent).tag(false)
                Text("So far this year").tag(true)
            }
            .pickerStyle(.segmented)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("\(i + 1)").font(.caption2).foregroundStyle(.secondary).frame(width: 16, alignment: .leading)
                        Text(r.0.name).font(.caption).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.2f", r.1)).font(.caption.weight(.semibold).monospacedDigit())
                        if let c = pctChange(r.1, r.2) {
                            Text(signed(c)).font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(c >= 0 ? GC.up : GC.down)
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(GC.grey1)
                            Capsule().fill((pctChange(r.1, r.2) ?? 0) >= 0 ? GC.blue : GC.coral).frame(width: geo.size.width * CGFloat(r.1 / mx))
                            if let b = r.2 {
                                Rectangle().fill(Color.primary.opacity(0.75)).frame(width: 2, height: 10).offset(x: geo.size.width * CGFloat(b / mx) - 1)
                            }
                        }
                    }
                    .frame(height: 5)
                    .padding(.leading, 20)
                }
            }
        }
    }
}

private struct ZoneMapView: View {
    let map: GenData.ZoneMap
    @Binding var sel: Int

    var body: some View {
        let bw = map.box.first ?? 420, bh = map.box.count > 1 ? map.box[1] : 477
        GeometryReader { geo in
            let k = geo.size.width / bw
            ZStack(alignment: .topLeading) {
                ForEach(map.zones.keys.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }, id: \.self) { key in
                    let pts = (map.zones[key] ?? []).map { CGPoint(x: $0[0] * k, y: $0[1] * k) }
                    let on = sel == 0 || String(sel) == key
                    let shape = Path { p in p.addLines(pts); p.closeSubpath() }
                    shape.fill(on ? GC.blue : GC.pale)
                        .overlay(shape.stroke(Color.card, lineWidth: 0.8))
                        .contentShape(shape)
                        .onTapGesture { withAnimation(.snappy) { sel = (String(sel) == key) ? 0 : (Int(key) ?? 0) } }
                    if (Int(key) ?? 0) >= 6 || String(sel) == key {
                        Text(key).font(.system(size: 9, weight: .bold))
                            .foregroundStyle(on ? .white : GC.dark)
                            .position(centroid(pts)).allowsHitTesting(false)
                    }
                }
            }
        }
        .aspectRatio(bw / bh, contentMode: .fit)
    }

    private func centroid(_ p: [CGPoint]) -> CGPoint {
        guard p.count > 2 else { return p.first ?? .zero }
        var a = 0.0, cx = 0.0, cy = 0.0
        for i in 0..<p.count {
            let p0 = p[i], p1 = p[(i + 1) % p.count]
            let f = Double(p0.x * p1.y - p1.x * p0.y)
            a += f; cx += Double(p0.x + p1.x) * f; cy += Double(p0.y + p1.y) * f
        }
        a /= 2
        return a == 0 ? p[0] : CGPoint(x: cx / (6 * a), y: cy / (6 * a))
    }
}

// MARK: - Factors and reliability

private struct FactorList: View {
    let factors: [GenData.Factor]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(factors.enumerated()), id: \.offset) { i, f in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: f.dir == "up" ? "arrow.up.right" : f.dir == "down" ? "arrow.down.right" : "arrow.left.arrow.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(f.dir == "up" ? GC.up : f.dir == "down" ? GC.down : .secondary)
                        .frame(width: 16).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.label).font(.subheadline.weight(.semibold))
                        Text(f.value).font(.caption.monospacedDigit())
                        Text(f.why).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
                if i < factors.count - 1 { Divider() }
            }
        }
    }
}

private struct Reliability: View {
    let gen: GenData
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Size forecasts, replayed since 2021")
            if !gen.reliability.isEmpty { Text(gen.reliability).font(.caption) }
            ForEach(gen.misses, id: \.self) { m in
                Divider()
                Text(m.title).font(.caption.weight(.semibold))
                if !m.text.isEmpty { Text(m.text).font(.caption).foregroundStyle(.secondary) }
            }
            if !gen.whatIs6kg.isEmpty {
                Divider()
                Text("What 6 kg+ means here").font(.caption.weight(.semibold))
                Text(gen.whatIs6kg).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
