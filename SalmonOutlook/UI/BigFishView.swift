import SwiftUI

// World, Big fish page: 5 kg+ and 6 kg+ by country and by quarter, with a reasoned note for each country.
// Same look as the Norway Generations page: blue for this year, greys for earlier years, hatching for forecasts.

struct BigFishView: View {
    let big: BigData
    @State private var six = true
    @State private var country = "ALL"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $six) {
                Text("6 kg+").tag(true)
                Text("5 kg+").tag(false)
            }
            .pickerStyle(.segmented)

            SectionLabel("By country and year")
            GenCard { YearStack(big: big, six: six) }

            SectionLabel("By quarter")
            GenCard {
                chips
                if let q = quarters {
                    QuarterChart(block: q, actualLabel: "Actual")
                }
                Text(big.note).font(.caption2).foregroundStyle(.secondary)
            }

            SectionLabel("Country by country")
            ForEach(big.countries) { c in
                GenCard { CountryNote(c: c, big: big, six: six) }
            }
        }
    }

    private var quarters: GenData.Quarters? {
        let size = six ? "6 kg+" : "5 kg+"
        if country == "ALL" {
            guard let t = big.total else { return nil }
            return GenData.Quarters(title: "\(size) harvested, \(big.countries.count) countries", note: "kt gutted, measured and estimated", groups: six ? t.six : t.five)
        }
        guard let c = big.countries.first(where: { $0.id == country }) else { return nil }
        return GenData.Quarters(title: "\(size) harvested, \(c.name)", note: "kt gutted, \(c.quality)", groups: six ? c.groups6 : c.groups5)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("ALL", "All")
                ForEach(big.countries) { c in chip(c.id, c.name) }
            }
        }
    }

    private func chip(_ id: String, _ label: String) -> some View {
        Button { withAnimation(.snappy) { country = id } } label: {
            Text(label).font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(country == id ? GC.dark : Color.clear, in: Capsule())
                .foregroundStyle(country == id ? Color.white : Color.primary)
                .overlay(Capsule().stroke(GC.grey2, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }
}

/// One stacked bar per year, one colour per country; estimate and forecast years are marked.
private struct YearStack: View {
    let big: BigData
    let six: Bool

    /// Names the countries whose figures are weak, from the data: no country is written in the code.
    private var caveat: String {
        let rough = big.countries.filter { $0.quality == "rough" }.map(\.name)
        let theory = big.countries.filter { $0.quality == "theoretical" }.map(\.name)
        var s = "Hatched: forecast."
        if !rough.isEmpty { s += " \(rough.joined(separator: ", ")): rough figure (no size statistics by month)." }
        if !theory.isEmpty { s += " \(theory.joined(separator: ", ")): theoretical (no size statistics at all)." }
        return s
    }

    var body: some View {
        let totals = big.years.map { y in big.countries.compactMap { $0.year(y, six: six) }.reduce(0, +) }
        let mx = max(1, totals.max() ?? 1)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(title: "\(six ? "6 kg+" : "5 kg+") by country", note: "kt gutted")
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(big.years.enumerated()), id: \.offset) { i, y in
                    let fc = big.forecastYears.contains(y)
                    VStack(spacing: 3) {
                        Text(String(format: "%.0f kt", totals[i])).font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(fc ? GC.blue : .primary)
                        if i > 0, totals[i - 1] > 0 {
                            let c = (totals[i] / totals[i - 1] - 1) * 100
                            Text(signed(c)).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(c >= 0 ? GC.up : GC.down)
                        } else {
                            Text(" ").font(.system(size: 10))
                        }
                        VStack(spacing: 0) {
                            ForEach(big.countries.reversed()) { c in
                                let v = c.year(y, six: six) ?? 0
                                Rectangle().fill(Color(hex: c.color)).frame(height: CGFloat(v / mx) * 130)
                            }
                        }
                        .frame(width: 44)
                        .overlay { if fc { Hatch().stroke(Color.white.opacity(0.55), lineWidth: 1.2) } }
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        Text(y).font(.caption2.weight(fc ? .semibold : .regular)).foregroundStyle(fc ? GC.blue : .secondary)
                        Text(fc ? "forecast" : big.estimateYears.contains(y) ? "estimate" : " ").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 5) {
                ForEach(big.countries) { c in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(Color(hex: c.color)).frame(width: 9, height: 9)
                        Text(c.name).font(.caption).lineLimit(1)
                        Spacer(minLength: 4)
                        ForEach(big.years, id: \.self) { y in
                            Text(c.year(y, six: six).map { String(format: "%.0f", $0) } ?? "–")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(big.forecastYears.contains(y) ? GC.blue : .primary)
                                .frame(width: 38, alignment: .trailing)
                        }
                    }
                }
            }
            Text(caveat).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// One country: its level, the reasoning, and how the figures are made.
private struct CountryNote: View {
    let c: BigData.Country
    let big: BigData
    let six: Bool

    private var flag: String { c.id == "GB" ? "SCO" : c.id }

    private var badge: (String, Color) {
        switch c.quality {
        case "measured": ("Measured", GC.up)
        case "rough": ("Rough", GC.coral)
        case "theoretical": ("Theoretical", GC.down)
        default: ("Estimated", GC.blue)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                CountryMark(code: flag, size: 22)
                Text(c.name).font(.headline)
                Spacer()
                Text(badge.0).font(.system(size: 10, weight: .bold)).foregroundStyle(badge.1)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(badge.1.opacity(0.12), in: Capsule())
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(big.years.suffix(3).enumerated()), id: \.offset) { _, y in
                    let v = c.year(y, six: six)
                    let prev = c.year(String((Int(y) ?? 0) - 1), six: six)
                    let fc = big.forecastYears.contains(y)
                    VStack(spacing: 1) {
                        Text(y + (fc ? " forecast" : big.estimateYears.contains(y) ? " est." : "")).font(.system(size: 10)).foregroundStyle(.secondary)
                        Text(v.map { String(format: "%.0f kt", $0) } ?? "–").font(.system(size: 18, weight: .bold).monospacedDigit())
                            .foregroundStyle(fc ? GC.blue : .primary)
                        if let v, let prev, prev > 0 {
                            let ch = (v / prev - 1) * 100
                            Text(signed(ch)).font(.caption2.weight(.semibold)).foregroundStyle(ch >= 0 ? GC.up : GC.down)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("\(six ? "6 kg+" : "5 kg+"), kt gutted").font(.system(size: 10)).foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(c.brief.enumerated()), id: \.offset) { _, p in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Color(hex: c.color)).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                        Text(IntroCard.styled(p)).font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let w = c.whole, let last = w.keys.sorted().last, let cur = w[last] {
                let ly = w[String((Int(last.prefix(4)) ?? 0) - 1) + String(last.dropFirst(4))]
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Text("Whole fish exported, Q\(last.suffix(1)) \(last.prefix(4)) (customs, measured)").font(.caption.weight(.semibold))
                    wholeRow("Fresh, 6 kg+", cur.fresh6, ly?.fresh6)
                    wholeRow("Frozen, 6 kg+", cur.frozen6, ly?.frozen6)
                    wholeRow("Fresh, 5 kg+", cur.fresh5, ly?.fresh5)
                    wholeRow("Frozen, 5 kg+", cur.frozen5, ly?.frozen5)
                }
            }
            Divider()
            Text(c.method).font(.caption2).foregroundStyle(.secondary)
            Text(c.briefBy == "claude" ? "Reasoning written by Claude\(c.briefDate.map { " on \($0)" } ?? "") from these figures only." : "Automatic summary from the figures.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func wholeRow(_ label: String, _ a: Double?, _ b: Double?) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(a.map { String(format: "%.1f kt", $0) } ?? "–").font(.caption.weight(.semibold).monospacedDigit())
            if let a, let b, b > 0 {
                let ch = (a / b - 1) * 100
                Text(signed(ch)).font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(ch >= 0 ? GC.up : GC.down)
                    .frame(width: 46, alignment: .trailing)
            }
        }
    }
}
