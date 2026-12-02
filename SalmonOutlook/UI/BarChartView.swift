import SwiftUI

/// Horizontal grouped bars drawn by hand: group name above, one bar per series,
/// value and unit at the end of each bar. Nothing overlaps, everything lines up.
struct BarChartView: View {
    let chart: OutlookChart

    private var unit: String { Fmt.unit(in: chart.title) }

    private var maxValue: Double {
        let m = chart.groups.flatMap { $0.vals.compactMap { $0 } }.max() ?? 1
        return max(m, 0.0001)
    }

    private func ratio(_ v: Double) -> CGFloat {
        let r = chart.sqrt ? (max(v, 0) / maxValue).squareRoot() : max(v, 0) / maxValue
        return CGFloat(min(max(r, 0), 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.deep)
                    .frame(width: 26, height: 26)
                    .background(Color.deep.opacity(0.14), in: Circle())
                Text(chart.title).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }

            // Legend written out in full: it says which bar is observed and which is estimated.
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(chart.series.enumerated()), id: \.offset) { _, s in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.series(s.hex)).frame(width: 12, height: 12)
                        Text(s.name).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(chart.groups.enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(g.label).font(.footnote.weight(.semibold))
                        ForEach(Array(g.vals.enumerated()), id: \.offset) { i, v in
                            if let v, i < chart.series.count {
                                BarRow(ratio: ratio(v),
                                       color: Color.series(chart.series[i].hex),
                                       text: Fmt.value(v, unit: unit, decimals: chart.dec),
                                       emphasised: i == 1)
                            }
                        }
                    }
                }
            }

            if let note = chart.note, !note.isEmpty {
                Text(note).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct BarRow: View {
    let ratio: CGFloat
    let color: Color
    let text: String
    let emphasised: Bool

    var body: some View {
        GeometryReader { geo in
            let labelWidth: CGFloat = 74
            HStack(spacing: 8) {
                Capsule()
                    .fill(color)
                    .frame(width: max(4, (geo.size.width - labelWidth - 8) * ratio), height: 12)
                Text(text)
                    .font(.caption.monospacedDigit().weight(emphasised ? .bold : .regular))
                    .foregroundStyle(emphasised ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 18)
    }
}
