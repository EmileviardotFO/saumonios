import SwiftUI
import Charts

/// Bar charts that adapt to what they show:
/// - over time (months, weeks, quarters): vertical columns, touch and slide to read each period;
/// - by country, company, size...: horizontal bars, touch a group to bring it forward.
struct BarChartView: View {
    let chart: OutlookChart
    @State var period = 0

    var body: some View {
        if chart.periods.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                // Choose the period: the month, or the year so far...
                Picker("Period", selection: $period) {
                    ForEach(Array(chart.periods.enumerated()), id: \.offset) { i, p in Text(p.label).tag(i) }
                }
                .pickerStyle(.segmented)
                BarChartBody(chart: shown).id(period)
            }
        } else {
            BarChartBody(chart: chart)
        }
    }

    private var shown: OutlookChart {
        var c = chart
        if period < chart.periods.count {
            let p = chart.periods[period]
            c.groups = p.groups
            c.title = chart.title + ", " + p.label
        }
        return c
    }
}

private struct BarChartBody: View {
    let chart: OutlookChart

    private var unit: String { Fmt.unit(in: chart.title) }

    /// Months, weeks, quarters or years read better as vertical columns from left to right.
    private var isTime: Bool {
        let labels = chart.groups.map(\.label)
        guard labels.count >= 4 else { return false }
        let pattern = #"^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\b|^W\d|^Q\d|^\d{4}$|^week"#
        let hits = labels.filter { $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        return hits.count * 2 >= labels.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isTime ? "chart.bar.fill" : "chart.bar.xaxis")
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

            if isTime {
                ColumnChart(chart: chart, unit: unit)
            } else {
                HorizontalBars(chart: chart, unit: unit)
            }

            if let note = chart.note, !note.isEmpty {
                Text(note).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Over time: vertical columns, touch to read

private struct ColumnChart: View {
    let chart: OutlookChart
    let unit: String
    @State var selected: String? = nil

    private var focus: OutlookChart.Group? {
        chart.groups.first { $0.label == selected } ?? chart.groups.last
    }

    var body: some View {
        let names = chart.series.map(\.name)
        let colors = chart.series.map { Color.series($0.hex) }
        let labels = chart.groups.map(\.label)
        let step = max(1, Int((Double(labels.count) / 6).rounded(.up)))

        VStack(alignment: .leading, spacing: 10) {
            // Reading of the touched period (the latest one by default)
            if let g = focus {
                VStack(alignment: .leading, spacing: 4) {
                    Text(g.label).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        ForEach(Array(g.vals.enumerated()), id: \.offset) { i, v in
                            if let v, i < chart.series.count {
                                HStack(spacing: 5) {
                                    Circle().fill(Color.series(chart.series[i].hex)).frame(width: 8, height: 8)
                                    Text(Fmt.value(v, unit: unit, decimals: chart.dec))
                                        .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                                }
                            }
                        }
                        if g.vals.count >= 2, let a = g.vals[0], let b = g.vals[1], a != 0 {
                            let p = (b / a - 1) * 100
                            Text(Fmt.change(p)).font(.caption.weight(.bold))
                                .foregroundStyle(Fmt.changeColor(p))
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.deep.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Chart(chart.points) { p in
                BarMark(x: .value("Period", p.group), y: .value("Value", p.value))
                    .position(by: .value("Series", p.series))
                    .foregroundStyle(by: .value("Series", p.series))
                    .cornerRadius(4)
                    .opacity(selected == nil || selected == p.group ? 1 : 0.35)
            }
            .chartForegroundStyleScale(domain: names, range: colors)
            .chartLegend(.hidden)
            .chartXSelection(value: $selected)
            .chartXAxis {
                AxisMarks(values: labels.enumerated().filter { $0.offset % step == 0 || $0.offset == labels.count - 1 }.map(\.element)) { _ in
                    AxisValueLabel().font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Color.cardStroke)
                    AxisValueLabel().font(.caption2)
                }
            }
            .frame(height: 210)
            .sensoryFeedback(.selection, trigger: selected)
        }
    }
}

// MARK: - By category: horizontal bars, touch to bring forward

private struct HorizontalBars: View {
    let chart: OutlookChart
    let unit: String
    @State var selected: String? = nil

    private var maxValue: Double {
        max(chart.groups.flatMap { $0.vals.compactMap { $0 } }.max() ?? 1, 0.0001)
    }

    private func ratio(_ v: Double) -> CGFloat {
        let r = chart.sqrt ? (max(v, 0) / maxValue).squareRoot() : max(v, 0) / maxValue
        return CGFloat(min(max(r, 0), 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(chart.groups.enumerated()), id: \.offset) { _, g in
                let dim = selected != nil && selected != g.label
                Button {
                    withAnimation(.snappy) { selected = selected == g.label ? nil : g.label }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(g.label).font(.footnote.weight(.semibold))
                            Spacer()
                            if g.vals.count >= 2, let a = g.vals[0], let b = g.vals[1], a != 0 {
                                let p = (b / a - 1) * 100
                                Text(Fmt.change(p)).font(.caption2.weight(.bold)).foregroundStyle(Fmt.changeColor(p))
                            }
                        }
                        ForEach(Array(g.vals.enumerated()), id: \.offset) { i, v in
                            if let v, i < chart.series.count {
                                BarRow(ratio: ratio(v),
                                       color: Color.series(chart.series[i].hex),
                                       text: Fmt.value(v, unit: unit, decimals: chart.dec),
                                       emphasised: i == g.vals.count - 1 || i == 1)
                            }
                        }
                    }
                    .opacity(dim ? 0.35 : 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

private struct BarRow: View {
    let ratio: CGFloat
    let color: Color
    let text: String
    let emphasised: Bool
    @State var grown = false

    var body: some View {
        GeometryReader { geo in
            let labelWidth: CGFloat = 78
            HStack(spacing: 8) {
                Capsule()
                    .fill(color)
                    .frame(width: max(4, (geo.size.width - labelWidth - 8) * (grown ? ratio : 0.02)), height: 12)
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
        .onAppear { withAnimation(.spring(duration: 0.7)) { grown = true } }
    }
}
