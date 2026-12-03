import SwiftUI

/// One screen for any basin, built from the blocks present in its JSON.
/// A new chart, driver, table or link added to the JSON appears here without an app update.
struct OutlookScreen: View {
    let screen: Screen
    var header: AnyView? = nil
    var colors: [Color]? = nil
    var onScroll: ((Bool) -> Void)? = nil      // true = scrolling down (content goes up)
    @Environment(OutlookStore.self) private var store
    @State var detail: DetailCharts? = nil

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            if let header {
                header
            }
            if let o = store.outlook(screen.id) {
                VStack(alignment: .leading, spacing: 24) {
                    if let b = o.brief {
                        BriefView(brief: b) { withAnimation(.snappy) { proxy.scrollTo("news", anchor: .top) } }
                    } else if let intro = screen.intro ?? o.intro, !intro.isEmpty {
                        IntroCard(text: intro, title: o.introTitle ?? "In short")
                    }
                    if let g = o.gen { GenInsight(gen: g) }
                    if let b = o.big { IntroCard(text: b.insight.joined(separator: "\n"), title: "Big fish, where things stand") }
                    FreshnessLine(meta: o.meta, failed: store.failed.contains(screen.id), info: o.method)
                    if let g = o.gen { GenerationsView(gen: g) }
                    if let b = o.big { BigFishView(big: b) }
                    if let h = o.headline {
                        let charts = o.details?.hero ?? []
                        HeroCard(headline: h,
                                 colors: o.look?.colors.flatMap { $0.count == 2 ? $0.map { Color(hex: $0) } : nil } ?? colors,
                                 tappable: !charts.isEmpty, mark: o.look?.mark, seaMap: o.seaMap)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if !charts.isEmpty { detail = DetailCharts(title: h.label, charts: charts) }
                            }
                    }
                    if let t = o.priceTable {
                        Block(t.title, icon: "scalemass", info: t.note) {
                            PriceTable(grid: t, tappable: !(o.details?.prices.isEmpty ?? true)) { i in
                                if let p = o.details?.prices, i < p.count, !p[i].isEmpty {
                                    detail = DetailCharts(title: "Spot price, \(t.rows[i].label)", charts: p[i])
                                }
                            }
                        }
                    }
                    if !o.tiles.isEmpty {
                        TilesGrid(tiles: o.tiles, charts: o.details?.tiles ?? [], meta: o.tileMeta) { i in
                            if let d = o.details?.tiles, i < d.count, let c = d[i], !c.isEmpty {
                                detail = DetailCharts(title: o.tiles[i].label, charts: c)
                            }
                        }
                    }
                    ForEach(o.rankings, id: \.self) { rk in
                        Block(rk.title, icon: rk.icon ?? "list.number", info: rk.note) {
                            RankingList(ranking: rk) { row in
                                if let c = row.charts, !c.isEmpty { detail = DetailCharts(title: row.label, charts: c) }
                            }
                        }
                    }
                    if !o.news.isEmpty { NewsFeed(items: o.news).id("news") }
                    if !o.basins.isEmpty {
                        BasinsBlock(rows: o.basins, unit: Fmt.unit(in: o.headline?.label ?? ""))
                    }
                    if !o.summary.isEmpty {
                        Block("The story", icon: "text.quote") { Paragraphs(texts: o.summary, colors: colors) }
                    }
                    ForEach(o.charts, id: \.self) { chart in
                        Block(nil, icon: nil) { BarChartView(chart: chart) }
                    }
                    if !o.lastYear.isEmpty {
                        Block("Last year: what happened and why", icon: "clock.arrow.circlepath") {
                            Paragraphs(texts: o.lastYear, colors: colors)
                        }
                    }
                    if !o.drivers.isEmpty {
                        Block("What could change it", icon: "arrow.up.arrow.down") { DriversList(drivers: o.drivers) }
                    }
                    ForEach(o.sections, id: \.self) { section in
                        Block(section.title, icon: "tablecells", info: section.note) { SectionTable(section: section, showNote: false) }
                    }
                    if !o.links.isEmpty || o.page != nil {
                        Block("Sources and full pages", icon: "link") {
                            LinksList(links: o.links, page: o.page, currentID: screen.id)
                        }
                    }
                    if let m = o.method, !m.isEmpty {
                        Block(nil, icon: nil) {
                            DisclosureGroup {
                                Text(m).font(.footnote).foregroundStyle(.secondary).padding(.top, 6)
                            } label: {
                                Label("Method", systemImage: "info.circle").font(.subheadline.weight(.semibold))
                            }
                            .tint(.deep)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 110)   // room under the floating bar
            } else if store.failed.contains(screen.id) {
                ContentUnavailableView("No data yet", systemImage: "wifi.slash",
                                       description: Text("Pull down to try again."))
                    .padding(.top, 80)
            } else {
                ProgressView().padding(.top, 120)
            }
        }
        .modifier(ScrollDirection(onScroll: onScroll))
        .background(Color.appBackground.ignoresSafeArea())
        .refreshable { await store.refresh(screen) }
        .sheet(item: $detail) { d in DetailSheet(detail: d) }
        }
        .task(id: screen.id) { await store.refresh(screen) }
    }
}

/// Tells the parent when the user scrolls down or up (iOS 18+), to fold the bottom bar.
struct ScrollDirection: ViewModifier {
    let onScroll: ((Bool) -> Void)?
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let onScroll {
            content.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { old, new in
                if new - old > 6, new > 40 { onScroll(true) }
                else if old - new > 6 { onScroll(false) }
            }
        } else {
            content
        }
    }
}

// MARK: - Trend

/// Direction of a change, read from a text like "+21 %", "-10 %" or from two numbers.
enum Trend {
    case up, down, flat

    static func of(_ text: String) -> Trend? {
        let t = text.replacingOccurrences(of: "−", with: "-")
        // Only a signed change ("+22 %", "-3 %") is a trend; "2.51 %" is a level, not a change.
        guard let r = t.range(of: #"[+-]\d+([.,]\d+)?\s?%"#, options: .regularExpression) else { return nil }
        let n = Double(t[r].replacingOccurrences(of: "%", with: "").replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)) ?? 0
        return n > 0.05 ? .up : n < -0.05 ? .down : .flat
    }

    /// "4.96 kg" against "5.58 kg a year ago" -> down.
    static func compare(_ now: String, _ before: String) -> Trend? {
        func num(_ s: String) -> Double? {
            guard let r = s.range(of: #"\d+([.,]\d+)?"#, options: .regularExpression) else { return nil }
            return Double(s[r].replacingOccurrences(of: ",", with: "."))
        }
        guard let a = num(now), let b = num(before), b != 0 else { return nil }
        let p = (a / b - 1) * 100
        return p > 1 ? .up : p < -1 ? .down : .flat
    }

    var icon: String {
        switch self { case .up: "arrow.up.right"; case .down: "arrow.down.right"; case .flat: "arrow.right" }
    }

    /// Colour: green when it goes up, orange when it goes down, unless up is bad news (mortality, lice...).
    func color(badWhenUp: Bool) -> Color {
        switch self {
        case .flat: return .secondary
        case .up: return badWhenUp ? .down : .up
        case .down: return badWhenUp ? .up : .down
        }
    }

    static func badWhenUp(_ label: String) -> Bool {
        let l = label.lowercased()
        // Whole words only: "licence" must not count as "lice".
        return l.range(of: #"\b(mortality|died|deaths?|lice|disease|dead)\b"#, options: .regularExpression) != nil
    }
}

struct TrendBadge: View {
    let trend: Trend
    let color: Color
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: trend.icon)
            .font(.system(size: size * 0.5, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .accessibilityLabel(trend == .up ? "Up" : trend == .down ? "Down" : "Stable")
    }
}

// MARK: - Intro

/// "In short": what this screen measures and why it matters, in plain words.
struct IntroCard: View {
    let text: String
    var title = "In short"
    @State var open = true
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { open.toggle() }
            } label: {
                HStack {
                    Label(title, systemImage: "lightbulb.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.deep)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(IntroCard.points(text).enumerated()), id: \.offset) { _, p in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            marker(p)
                            Text(IntroCard.styled(p)).font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.deep.opacity(0.10), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// An arrow when the point says something went up or down, otherwise a small dot.
    @ViewBuilder private func marker(_ p: String) -> some View {
        if let t = Trend.of(p) {
            Image(systemName: t.icon)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(t.color(badWhenUp: Trend.badWhenUp(p)), in: Circle())
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
        } else {
            Circle().fill(Color.deep).frame(width: 6, height: 6)
                .frame(width: 18)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
        }
    }

    /// One point per line when the data gives lines, otherwise one point per sentence; shorter wording.
    static func points(_ text: String) -> [String] {
        var t = text
        for (a, b) in [(" thousand tonnes of salmon (whole-fish equivalent)", " kt of salmon"),
                       (" (whole-fish equivalent)", ""), (" thousand tonnes", " kt"),
                       (" on a year earlier", " on a year"), (" than a year earlier", " than a year ago")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        // Points already cut by the data (one per line, e.g. the weekly analysis): keep each whole.
        if t.contains("\n") {
            return t.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        var out: [String] = []
        var cur = ""
        let chars = Array(t)
        for (i, c) in chars.enumerated() {
            cur.append(c)
            let next = i + 1 < chars.count ? chars[i + 1] : " "
            let after = i + 2 < chars.count ? chars[i + 2] : "A"
            if (c == "." || c == "!" || c == "?") && next == " " && (after.isUppercase || after.isNumber) {
                out.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            }
        }
        let last = cur.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { out.append(last) }
        return out
    }

    /// Figures in bold, and the words before a colon ("Main origins:") as a bold label.
    static func styled(_ p: String) -> AttributedString {
        var out = Fmt.emphasised(p)
        if let colon = p.firstIndex(of: ":"), p.distance(from: p.startIndex, to: colon) < 28,
           let r = out.range(of: String(p[...colon])) {
            out[r].inlinePresentationIntent = .stronglyEmphasized
            out[r].foregroundColor = Color.deep
        }
        return out
    }
}

// MARK: - Key figure

/// The key figure in a coloured card: value with its unit, a clear trend arrow, then plain comparisons.
struct HeroCard: View {
    let headline: Outlook.Headline
    var colors: [Color]? = nil
    var tappable = false
    var mark: String? = nil        // country code, very faint, behind the figures
    var seaMap: Outlook.SeaMap? = nil

    var body: some View {
        let unit = Fmt.unit(in: headline.label)
        let bad = Trend.badWhenUp(headline.label)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text(headline.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if tappable { ChartHint(light: true) }
            }
            if let sm = seaMap, let series = sm.series, series.contains(where: { $0 != nil }) {
                VStack(alignment: .leading, spacing: 4) {
                    AnomalyLine(series: series, color: .white, normalColor: .white.opacity(0.5))
                        .frame(width: 170, height: 40)
                    Text(sm.seriesLabel ?? "Gap with normal").font(.caption2).foregroundStyle(.white.opacity(0.8))
                }
            }
            HStack(alignment: .center, spacing: 12) {
                if let v = headline.value, headline.signed == true {
                    let t: Trend = v > 0.5 ? .up : v < -0.5 ? .down : .flat
                    HStack(alignment: .center, spacing: 12) {
                        Text(Fmt.change(v)).font(.system(size: 52, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.6).lineLimit(1)
                        TrendBadge(trend: t, color: .white.opacity(0.25), size: 44)
                    }
                } else if let v = headline.value {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.number(v)).font(.system(size: 52, weight: .bold, design: .rounded))
                        if !unit.isEmpty {
                            Text(unit).font(.system(size: 22, weight: .semibold, design: .rounded)).opacity(0.85)
                        }
                    }
                    .minimumScaleFactor(0.6).lineLimit(1)
                }
                Spacer(minLength: 4)
                if let c = headline.change {
                    let t: Trend = c > 0.05 ? .up : c < -0.05 ? .down : .flat
                    VStack(spacing: 4) {
                        TrendBadge(trend: t, color: .white.opacity(0.25), size: 40)
                        Text(Fmt.change(c)).font(.system(.headline, design: .rounded).weight(.bold))
                    }
                } else if let v = headline.value, let cur = headline.cur, cur != 0 {
                    let p = (v / cur - 1) * 100
                    let t: Trend = p > 1 ? .up : p < -1 ? .down : .flat
                    TrendBadge(trend: t, color: .white.opacity(0.25), size: 40)
                        .accessibilityHint(bad ? "Up is bad news here" : "")
                }
            }
            .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 4) {
                if let cur = headline.cur {
                    Text("\((headline.curLabel ?? "Before").capitalizedFirst): \(Fmt.value(cur, unit: unit))")
                }
                if let r = headline.range, r.count == 2 {
                    Text("Possible range: \(Fmt.number(r[0], decimals: 0)) to \(Fmt.value(r[1], unit: unit, decimals: 0))")
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white.opacity(0.88))

            // Other key figures in the same card (lice, treatments, trips...)
            if let extras = headline.extras, !extras.isEmpty {
                Divider().overlay(.white.opacity(0.35))
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(extras.prefix(3).enumerated()), id: \.offset) { i, e in
                        let label = e[safe: 0]
                        let value = e[safe: 1]
                        let sub = e[safe: 2]
                        let t = Trend.of(value) ?? Trend.compare(value, sub)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(label).font(.caption2.weight(.semibold)).opacity(0.85)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 4) {
                                Text(value).font(.system(.title3, design: .rounded).weight(.bold))
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                if let t, t != .flat {
                                    Image(systemName: t.icon).font(.caption.weight(.heavy))
                                }
                            }
                            Text(sub).font(.caption2).opacity(0.8).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if i < min(extras.count, 3) - 1 {
                            Rectangle().fill(.white.opacity(0.3)).frame(width: 1).padding(.horizontal, 8)
                        }
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            // One layer behind the figures: the colour, then the faint flag or the satellite map
            ZStack {
                LinearGradient(colors: colors ?? [.heroTop, .heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let mark, FlatFlag.has(mark) {
                    FlatFlag(code: mark)
                        .frame(width: 240, height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .opacity(0.16)
                        .rotationEffect(.degrees(-8))
                        .offset(x: 50, y: 40)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                if let sm = seaMap, !sm.points.isEmpty {
                    MapSnapshot(dots: sm.points.map { MapDot(lat: $0.lat, lon: $0.lon, anom: $0.anom) }, minSpan: 4, dotSize: 13)
                        .frame(width: 190)
                        .mask(LinearGradient(colors: [.clear, .black.opacity(0.85), .black], startPoint: .leading, endPoint: .trailing))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                }
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: (colors?.last ?? .heroBottom).opacity(0.35), radius: 14, y: 8)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Four key numbers: what it is (with period), the number, and an arrow you read in a glance.
struct TilesGrid: View {
    let tiles: [Outlook.Tile]
    var charts: [[OutlookChart]?] = []
    var meta: [Outlook.TileMeta?] = []
    var onTap: ((Int) -> Void)? = nil
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { i, t in
                let trend = Trend.of(t.sub) ?? Trend.of(t.value) ?? Trend.compare(t.value, t.sub)
                let bad = Trend.badWhenUp(t.label)
                let hasChart = i < charts.count && !(charts[i]?.isEmpty ?? true)
                let m: Outlook.TileMeta? = i < meta.count ? meta[i] : nil
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 6) {
                        Text(Fmt.noFlags(t.label)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let lat = m?.lat, let lon = m?.lon {
                            MapSnapshot(dots: [MapDot(lat: lat, lon: lon, anom: nil)], minSpan: 3, dotSize: 9)
                                .frame(width: 54, height: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
                        } else if hasChart { ChartHint(light: false) }
                    }
                    if let s = m?.series, s.contains(where: { $0 != nil }) {
                        AnomalyLine(series: s, color: AnomalyLine.tone(s), normalColor: .secondary.opacity(0.6))
                            .frame(height: 30)
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: 8) {
                        Text(Fmt.minus(t.value)).font(.system(.title2, design: .rounded).weight(.bold))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                        if let trend {
                            TrendBadge(trend: trend, color: trend.color(badWhenUp: bad), size: 30)
                        }
                    }
                    Text(Fmt.minus(t.sub)).font(.caption.weight(.semibold))
                        .foregroundStyle(trend.map { $0.color(badWhenUp: bad) } ?? .secondary)
                        .lineLimit(2)
                    if let n = m?.normal {
                        Text(n).font(.caption2).foregroundStyle(.tertiary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    if !t.value2.isEmpty {
                        // Second figure (the price under the volume), with its own trend
                        let t2 = Trend.of(t.sub2)
                        Divider().padding(.vertical, 2)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(Fmt.minus(t.value2)).font(.system(.headline, design: .rounded).weight(.bold))
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            if let t2 {
                                Image(systemName: t2.icon).font(.caption.weight(.heavy))
                                    .foregroundStyle(t2.color(badWhenUp: false))
                            }
                        }
                        Text(Fmt.minus(t.sub2)).font(.caption.weight(.semibold))
                            .foregroundStyle(t2.map { $0.color(badWhenUp: false) } ?? .secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .padding(14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture { if hasChart { onTap?(i) } }
            }
        }
    }
}

/// Countries or markets, one per line: flag, name, detail, volume and change. Tap a line to open its page.
struct RankingList: View {
    let ranking: Outlook.Ranking
    var openCharts: ((Outlook.Ranking.Row) -> Void)? = nil
    @State var open = false
    @State var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if ranking.collapsed == true {
                Button {
                    withAnimation(.snappy) { open.toggle() }
                } label: {
                    HStack {
                        Text(open ? "Hide the list" : "Show all \(ranking.rows.count)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.weight(.bold))
                    }
                    .foregroundStyle(Color.deep)
                }
                .buttonStyle(.plain)
                if open {
                    if ranking.searchable == true {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Country", text: $query).textInputAutocapitalization(.words).autocorrectionDisabled()
                        }
                        .padding(10)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    rows(filtered)
                }
            } else {
                rows(ranking.rows)
            }

        }
    }

    private var filtered: [Outlook.Ranking.Row] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? ranking.rows : ranking.rows.filter { $0.label.lowercased().contains(q) }
    }

    @ViewBuilder private func rows(_ list: [Outlook.Ranking.Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, row in
                if i > 0 { Divider() }
                if let s = row.screen {
                    NavigationLink(value: s) { line(row, link: true) }.buttonStyle(.plain)
                } else if let c = row.charts, !c.isEmpty {
                    Button { openCharts?(row) } label: { line(row, link: true, chart: true) }.buttonStyle(.plain)
                } else if let u = row.url, let url = URL(string: u) {
                    Link(destination: url) { line(row, link: true) }.buttonStyle(.plain)
                } else {
                    line(row, link: false)
                }
            }
        }
    }

    private func line(_ row: Outlook.Ranking.Row, link: Bool, chart: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            mainLine(row, link: link, chart: chart)
            if let parts = row.parts, !parts.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, p in partLine(p) }
                }
                .padding(.leading, 42)
                .padding(.bottom, 8)
            }
        }
    }

    /// One product of a country (or one country of a product): small, under the main line.
    private func partLine(_ p: Outlook.Ranking.Part) -> some View {
        HStack(spacing: 8) {
            if let icon = p.icon, icon.hasPrefix("s:") {
                // positive / negative / neutral sign of a biology measure
                let good = icon == "s:good", bad = icon == "s:bad"
                Image(systemName: good ? "checkmark.circle.fill" : bad ? "exclamationmark.triangle.fill" : "minus.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(good ? Color.up : bad ? Color.down : Color.secondary)
                    .frame(width: 22)
            } else if let icon = p.icon, icon.hasPrefix("p:") {
                ProductIcon(kind: String(icon.dropFirst(2)), size: 18).frame(width: 26)
            } else if let icon = p.icon {
                Image(systemName: icon).font(.caption.weight(.semibold)).foregroundStyle(Color.deep).frame(width: 22)
            } else if let code = p.code {
                CountryMark(code: code, size: 16)
            } else {
                Image(systemName: "globe").font(.caption).foregroundStyle(.secondary).frame(width: 22)
            }
            Text(p.label).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Spacer(minLength: 4)
            mini(p.value, p.change).frame(minWidth: 64, alignment: .trailing)
            if p.price != nil {
                mini(p.price, p.priceChange).frame(minWidth: 70, alignment: .trailing)
            }
            Color.clear.frame(width: 12, height: 1)
        }
    }

    private func mini(_ value: String?, _ change: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value ?? "–").font(.caption.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
            if let c = change {
                let t: Trend = c > 0.5 ? .up : c < -0.5 ? .down : .flat
                Text(abs(c) < 0.5 ? "0\u{00A0}%" : (c > 0 ? "+" : "−") + Fmt.number(abs(c), decimals: 0) + "\u{00A0}%")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(t.color(badWhenUp: false))
            }
        }
    }

    private func mainLine(_ row: Outlook.Ranking.Row, link: Bool, chart: Bool) -> some View {
        HStack(spacing: 10) {
            if let icon = row.icon, icon.hasPrefix("p:") {
                ProductIcon(kind: String(icon.dropFirst(2)), size: 28).frame(width: 36)
            } else if let icon = row.icon {
                Image(systemName: icon).font(.callout.weight(.semibold)).foregroundStyle(Color.deep)
                    .frame(width: 32, height: 26)
                    .background(Color.deep.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else if let code = row.code ?? Fmt.code(row.flag) {
                CountryMark(code: code, size: 26)
            } else {
                Image(systemName: "fish").font(.callout.weight(.semibold)).foregroundStyle(Color.deep)
                    .frame(width: 32)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let sub = row.sub, !sub.isEmpty {
                    Text(sub).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            figure(row.value, row.change)
                .frame(minWidth: 64, alignment: .trailing)
            if row.price != nil {
                figure(row.price, row.priceChange)
                    .frame(minWidth: 70, alignment: .trailing)
            }
            if link {
                Image(systemName: chart ? "chart.bar.fill" : "chevron.right")
                    .font(.caption2.weight(.bold)).foregroundStyle(chart ? Color.deep : Color.secondary)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    /// A figure with its change underneath: "6.63 €/kg" / "↗ +2 %".
    private func figure(_ value: String?, _ change: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(value ?? "–").font(.footnote.weight(.bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
            if let c = change {
                let t: Trend = c > 0.5 ? .up : c < -0.5 ? .down : .flat
                HStack(spacing: 2) {
                    Image(systemName: t.icon).font(.system(size: 8, weight: .heavy))
                    Text(abs(c) < 0.5 ? "0\u{00A0}%" : (c > 0 ? "+" : "−") + Fmt.number(abs(c), decimals: 0) + "\u{00A0}%")
                }
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(t.color(badWhenUp: false))
            } else {
                Text(" ").font(.caption2)
            }
        }
    }
}

/// Small "i": the sources and how the figures are made, in a bubble.
struct InfoButton: View {
    let text: String
    var title = "Sources"
    @State var shown = false
    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "info.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.deep)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .popover(isPresented: $shown, arrowEdge: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Label(title, systemImage: "info.circle.fill")
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.deep)
                    Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
            .frame(idealWidth: 320, maxWidth: 340, maxHeight: 420)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// Small chart icon: this card opens a chart when tapped.
struct ChartHint: View {
    var light: Bool
    var body: some View {
        Image(systemName: "chart.bar.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(light ? Color.white.opacity(0.85) : Color.deep)
            .padding(6)
            .background(light ? Color.white.opacity(0.18) : Color.deep.opacity(0.12), in: Circle())
            .accessibilityLabel("Tap for a chart")
    }
}

/// The charts behind a card, in a sheet.
struct DetailCharts: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let charts: [OutlookChart]
}

struct DetailSheet: View {
    let detail: DetailCharts
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(detail.charts.enumerated()), id: \.offset) { _, c in
                        Block(nil, icon: nil) { BarChartView(chart: c) }
                    }
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(detail.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Text

/// The story: the first paragraph as a large lead, the others as short cards.
struct Paragraphs: View {
    let texts: [String]
    var colors: [Color]? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(texts.enumerated()), id: \.offset) { i, t in
                if i == 0 {
                    HStack(alignment: .top, spacing: 12) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(LinearGradient(colors: colors ?? [.heroTop, .heroBottom], startPoint: .top, endPoint: .bottom))
                            .frame(width: 4)
                        Text(Fmt.emphasised(t))
                            .font(.system(.title3, design: .default).weight(.medium))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 4)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.deep)
                            .frame(width: 22, height: 22)
                            .background(Color.deep.opacity(0.14), in: Circle())
                        Text(Fmt.emphasised(t))
                            .font(.callout)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - News

/// News feed: filters by country and theme, titles translated on the phone (iOS 18+), source and link on every line.
struct NewsFeed: View {
    let items: [Outlook.NewsItem]
    @State var country = "All"
    @State var theme = "All"
    @State var translated: [String: String] = [:]
    @State var limit = 10

    /// Articles not in English open through Google Translate, as on the website (Google News links stay as they are).
    static func link(_ item: Outlook.NewsItem) -> URL? {
        guard let lang = item.lang, lang != "en", !item.url.contains("news.google."),
              let enc = item.url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            return URL(string: item.url)
        }
        return URL(string: "https://translate.google.com/translate?sl=auto&tl=en&u=" + enc)
    }

    private var countries: [String] {
        var seen: [String] = []
        for i in items { if let b = i.basin, !seen.contains(b) { seen.append(b) } }
        return ["All"] + seen
    }
    private var themes: [String] {
        var seen: [String] = []
        for i in items { for t in i.themes ?? [] where !seen.contains(t) { seen.append(t) } }
        return ["All"] + seen.sorted()
    }
    private var shown: [Outlook.NewsItem] {
        items.filter { (country == "All" || $0.basin == country) && (theme == "All" || ($0.themes ?? []).contains(theme)) }
    }
    private func flag(_ country: String) -> String {
        items.first { $0.basin == country }?.flag ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if countries.count > 2 {
                chips(countries, selection: $country) { $0 }
            }
            if themes.count > 2 {
                chips(themes, selection: $theme) { $0 }
            }
            ForEach(Array(shown.prefix(limit))) { item in
                if let url = NewsFeed.link(item) {
                    Link(destination: url) { NewsRow(item: item, title: translated[item.url] ?? item.title) }
                        .buttonStyle(.plain)
                }
            }
            if shown.count > limit {
                Button {
                    withAnimation(.snappy) { limit += 10 }
                } label: {
                    Label("Show more (\(shown.count - limit))", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.deep)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.deep.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if shown.isEmpty {
                Text("Nothing for this filter this week.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .modifier(NewsTranslation(items: items, translated: $translated))
    }

    private func chips(_ values: [String], selection: Binding<String>, label: @escaping (String) -> String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { v in
                    let on = selection.wrappedValue == v
                    Button { withAnimation(.snappy) { selection.wrappedValue = v } } label: {
                        Text(label(v))
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .background(on ? Color.deep : Color.card, in: Capsule())
                            .overlay(Capsule().stroke(on ? Color.clear : Color.cardStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct NewsRow: View {
    let item: Outlook.NewsItem
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // same look as the top stories: tags, a firm title, source and date
            HStack(spacing: 5) {
                if let t = item.themes?.first, !t.isEmpty {
                    Text(t.capitalizedFirst).font(.caption2.weight(.medium))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .foregroundStyle(Color.deep)
                        .background(Color.deep.opacity(0.12), in: Capsule())
                }
                if let b = item.basin, !b.isEmpty, b != "World" {
                    HStack(spacing: 4) {
                        if let code = Fmt.code(item.flag) { CountryMark(code: code, size: 12) }
                        Text(b)
                    }
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .foregroundStyle(Color(red: 0.05, green: 0.27, blue: 0.49))
                    .background(Color(red: 0.22, green: 0.54, blue: 0.87).opacity(0.12), in: Capsule())
                }
            }
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                Text(item.source)
                if let d = Fmt.day(item.date) { Text("· \(d.formatted(.dateTime.day().month(.abbreviated)))") }
                if let m = item.more, m > 0 { Text("· +\(m) articles") }
                if let l = item.lang, l != "en" { Text("· translated") }
                Image(systemName: "arrow.up.right.square")
            }
            .font(.caption)
            .foregroundStyle(Color.deep)
            if title != item.title {
                Text("Original: \(item.title)").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
    }
}

struct Block<Content: View>: View {
    let title: String?
    let icon: String?
    var info: String? = nil
    @ViewBuilder var content: Content
    init(_ title: String?, icon: String?, info: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.info = info
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.deep)
                            .frame(width: 26, height: 26)
                            .background(Color.deep.opacity(0.14), in: Circle())
                    }
                    Text(title).font(.headline)
                    Spacer(minLength: 4)
                    if let info, !info.isEmpty { InfoButton(text: info) }
                }
                .padding(.horizontal, 4)
            }
            Card { content }
        }
    }
}

// MARK: - Top of the screen

struct FreshnessLine: View {
    let meta: Outlook.Meta?
    let failed: Bool
    var info: String? = nil

    var body: some View {
        let updated = Fmt.day(meta?.updated)
        let age = updated.map { Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0 }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if let age {
                    Label(age <= 7 ? "Fresh" : "\(age) days old",
                          systemImage: age <= 7 ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(age <= 7 ? Color.up : Color.alt)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background((age <= 7 ? Color.up : Color.alt).opacity(0.14), in: Capsule())
                }
                if let updated {
                    Text("Updated \(updated.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if failed {
                    Label("Offline", systemImage: "wifi.slash").font(.caption).foregroundStyle(Color.alt)
                }
                Spacer(minLength: 4)
                if let info, !info.isEmpty { InfoButton(text: info, title: "Sources and method") }
            }
            if let d = meta?.dataTo, !d.isEmpty {
                Text("Latest data: \(d)").font(.caption).foregroundStyle(.secondary)
            }
            if let n = meta?.next, !n.isEmpty {
                Text("Next: \(n)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

/// The key figure, in a green card: value with its unit, change, comparison, range.
struct BasinsBlock: View {
    let rows: [Outlook.BasinRow]
    let unit: String
    @Environment(OutlookStore.self) private var store
    var body: some View {
        Block("Basins · next year vs this year", icon: "globe.europe.africa.fill") {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    let ref = row.href.flatMap { store.manifest.screen(forHref: $0) }
                    Group {
                        if let ref, row.outlook == true {
                            NavigationLink(value: ref) { BasinLine(row: row, unit: unit, chevron: true) }
                        } else {
                            BasinLine(row: row, unit: unit, chevron: false)
                        }
                    }
                    .buttonStyle(.plain)
                    if i < rows.count - 1 { Divider() }
                }
            }
        }
    }
}

/// Fixed columns so that values and changes line up from row to row.
private struct BasinLine: View {
    let row: Outlook.BasinRow
    let unit: String
    let chevron: Bool
    var body: some View {
        HStack(spacing: 10) {
            Text(row.name).font(.body).lineLimit(1)
            Spacer(minLength: 8)
            Text(row.next.map { Fmt.value($0, unit: unit) } ?? "–")
                .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                .frame(width: 90, alignment: .trailing)
            Group {
                if let n = row.next, let c = row.cur, c > 0 {
                    let pct = (n / c - 1) * 100
                    Text(Fmt.change(pct)).foregroundStyle(Fmt.changeColor(pct))
                } else {
                    Text("")
                }
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .frame(width: 62, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .opacity(chevron ? 1 : 0)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

// MARK: - Text blocks

/// Long texts cut into separate paragraphs, figures in bold.
struct DriversList: View {
    let drivers: [Outlook.Driver]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(drivers.enumerated()), id: \.offset) { i, d in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 10) {
                        KindTag(kind: d.kind)
                        Text(d.title).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(Fmt.emphasised(d.text)).font(.footnote).foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12)
                if i < drivers.count - 1 { Divider() }
            }
        }
    }
}

struct KindTag: View {
    let kind: String
    var body: some View {
        Label(style.label, systemImage: style.icon)
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.bold))
            .foregroundStyle(style.color)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(style.color.opacity(0.15), in: Capsule())
            .fixedSize()
    }
    private var style: (label: String, icon: String, color: Color) {
        switch kind.lowercased() {
        case "up": return ("UP", "arrow.up", Color.up)
        case "down": return ("DOWN", "arrow.down", Color.down)
        case "timing": return ("TIMING", "clock", Color.alt)
        default: return (kind.uppercased(), "arrow.up.arrow.down", Color.secondary)
        }
    }
}

/// Price by size group in three currencies. Each cell: the price, and under it the change on a year in that
/// currency. The gap between the columns is the exchange-rate effect, spelled out underneath.
struct PriceTable: View {
    let grid: Outlook.PriceGrid
    var tappable = false
    var onTap: ((Int) -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .trailing, horizontalSpacing: grid.currencies.count > 3 ? 7 : 10, verticalSpacing: 10) {
                GridRow {
                    Text("Size").gridColumnAlignment(.leading)
                    ForEach(grid.currencies, id: \.self) { Text(grid.currencies.count > 3 ? $0 : "\($0)/kg") }
                }
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Divider()
                ForEach(Array(grid.rows.enumerated()), id: \.offset) { n, row in
                    let total = n == grid.rows.count - 1
                    if total { Divider() }
                    GridRow(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(row.label).font(.subheadline.weight(.semibold))
                                if tappable {
                                    Image(systemName: "chart.bar.fill").font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(Color.deep)
                                }
                            }
                            if let sub = row.sub { Text(sub).font(.caption2).foregroundStyle(.secondary) }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { onTap?(n) }
                        ForEach(row.vals, id: \.cur) { cell in
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(cell.price.map { Fmt.number($0, decimals: 2) } ?? "–")
                                    .font((grid.currencies.count > 3 ? Font.footnote : Font.subheadline).monospacedDigit().weight(total ? .bold : .medium))
                                change(cell.change)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { onTap?(n) }
                        }
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)

            if let e = grid.effect, !e.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "dollarsign.arrow.circlepath").font(.title3).foregroundStyle(Color.salmon)
                    Text(e).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.salmon.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

        }
    }

    @ViewBuilder private func change(_ v: Double?) -> some View {
        if let v {
            let t: Trend = v > 0.5 ? .up : v < -0.5 ? .down : .flat
            HStack(spacing: 2) {
                Image(systemName: t.icon).font(.system(size: 9, weight: .heavy))
                Text(abs(v) < 0.5 ? "0\u{00A0}%" : (v > 0 ? "+" : "−") + Fmt.number(abs(v), decimals: 0) + "\u{00A0}%")
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(t.color(badWhenUp: false))
        } else {
            Text("–").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct SectionTable: View {
    let section: Outlook.Section
    var showNote = true
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 10) {
                    GridRow {
                        ForEach(Array(section.cols.enumerated()), id: \.offset) { i, c in
                            Text(c.text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .gridColumnAlignment(i == 0 ? .leading : .trailing)
                        }
                    }
                    Divider()
                    ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { i, cell in
                                Text(cell.text).font(.subheadline.monospacedDigit())
                                    .fontWeight(i == 0 ? .semibold : .regular)
                            }
                        }
                    }
                }
            }
            if showNote, let n = section.note, !n.isEmpty {
                Text(n).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct LinksList: View {
    let links: [Outlook.Link]
    let page: String?
    let currentID: String
    @Environment(OutlookStore.self) private var store
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(allLinks.enumerated()), id: \.offset) { i, l in
                if let ref = store.manifest.screen(forHref: l.href), ref.id != currentID {
                    NavigationLink(value: ref) { row(l.title, icon: "chevron.right") }.buttonStyle(.plain)
                } else if let url = Source.page(l.href) {
                    Link(destination: url) { row(l.title, icon: "arrow.up.right") }.buttonStyle(.plain)
                }
                if i < allLinks.count - 1 { Divider() }
            }
        }
    }
    private var allLinks: [Outlook.Link] {
        var out = links
        if let page, !links.contains(where: { $0.href == page }) {
            out.insert(Outlook.Link(title: "Full page on the website", href: page), at: 0)
        }
        return out
    }
    private func row(_ title: String, icon: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.primary)
            Spacer()
            Image(systemName: icon).font(.caption.weight(.semibold)).foregroundStyle(Color.deep)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}
