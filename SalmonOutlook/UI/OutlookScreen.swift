import SwiftUI

/// One screen for any basin, built from the blocks present in its JSON.
/// A new chart, driver, table or link added to the JSON appears here without an app update.
struct OutlookScreen: View {
    let screen: Screen
    var chips: AnyView? = nil
    @Environment(OutlookStore.self) private var store

    var body: some View {
        ScrollView {
            if let chips {
                chips.padding(.top, 4)
            }
            if let o = store.outlook(screen.id) {
                VStack(alignment: .leading, spacing: 24) {
                    if let intro = screen.intro ?? o.intro, !intro.isEmpty {
                        IntroCard(text: intro)
                    }
                    FreshnessLine(meta: o.meta, failed: store.failed.contains(screen.id))
                    if let h = o.headline { HeroCard(headline: h) }
                    if !o.tiles.isEmpty { TilesGrid(tiles: o.tiles, unit: Fmt.unit(in: o.headline?.label ?? "")) }
                    if !o.basins.isEmpty {
                        BasinsBlock(rows: o.basins, unit: Fmt.unit(in: o.headline?.label ?? ""))
                    }
                    if !o.summary.isEmpty {
                        Block("Summary", icon: "text.alignleft") { Paragraphs(texts: o.summary) }
                    }
                    ForEach(o.charts, id: \.self) { chart in
                        Block(nil, icon: nil) { BarChartView(chart: chart) }
                    }
                    if !o.lastYear.isEmpty {
                        Block("Last year: what happened and why", icon: "clock.arrow.circlepath") {
                            Paragraphs(texts: o.lastYear)
                        }
                    }
                    if !o.drivers.isEmpty {
                        Block("What could change it", icon: "arrow.up.arrow.down") { DriversList(drivers: o.drivers) }
                    }
                    ForEach(o.sections, id: \.self) { section in
                        Block(section.title, icon: "tablecells") { SectionTable(section: section) }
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
                .padding(.bottom, 100)   // room under the floating tab bar
            } else if store.failed.contains(screen.id) {
                ContentUnavailableView("No data yet", systemImage: "wifi.slash",
                                       description: Text("Pull down to try again."))
                    .padding(.top, 80)
            } else {
                ProgressView().padding(.top, 120)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle(store.outlook(screen.id)?.name ?? screen.title)
        .refreshable { await store.refresh(screen) }
        .task { await store.refresh(screen) }
    }
}

// MARK: - Containers

/// "In short": what this screen measures and why it matters, in plain words.
struct IntroCard: View {
    let text: String
    @State private var open = true
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { open.toggle() }
            } label: {
                HStack {
                    Label("In short", systemImage: "lightbulb.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.deep)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            if open {
                Text(text).font(.callout).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.deep.opacity(0.10), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
    @ViewBuilder var content: Content
    init(_ title: String?, icon: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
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
            }
            if let d = meta?.dataTo, !d.isEmpty {
                Text("Data to \(d)").font(.caption).foregroundStyle(.secondary)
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
struct HeroCard: View {
    let headline: Outlook.Headline
    var body: some View {
        let unit = Fmt.unit(in: headline.label)
        VStack(alignment: .leading, spacing: 10) {
            Text(headline.label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let v = headline.value {
                    Text(Fmt.number(v)).font(.system(size: 52, weight: .bold, design: .rounded))
                    if !unit.isEmpty {
                        Text(unit).font(.system(size: 24, weight: .semibold, design: .rounded)).opacity(0.85)
                    }
                }
                Spacer(minLength: 8)
                if let c = headline.change {
                    Text(Fmt.change(c))
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            HStack(spacing: 14) {
                if let cur = headline.cur {
                    Label("\(Fmt.value(cur, unit: unit)) · \(headline.curLabel ?? "previous")", systemImage: "arrow.uturn.backward")
                }
                if let r = headline.range, r.count == 2 {
                    Label("\(Fmt.number(r[0], decimals: 0))–\(Fmt.value(r[1], unit: unit, decimals: 0))", systemImage: "arrow.left.and.right")
                }
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.85))
            .labelStyle(.titleAndIcon)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [.heroTop, .heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .shadow(color: Color.heroBottom.opacity(0.35), radius: 14, y: 8)
    }
}

struct TilesGrid: View {
    let tiles: [Outlook.Tile]
    let unit: String
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(tiles, id: \.self) { t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.label).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                    Text(t.value).font(.system(.title2, design: .rounded).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(Fmt.minus(t.sub)).font(.caption.weight(.semibold)).foregroundStyle(tint(t.sub)).lineLimit(2)
                }
                .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
                .padding(14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
            }
        }
    }
    private func tint(_ s: String) -> Color {
        s.hasPrefix("+") ? .up : (s.hasPrefix("-") || s.hasPrefix("−")) ? .down : .secondary
    }
}

/// World screen: one row per basin, tapping opens its outlook when it has one.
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
struct Paragraphs: View {
    let texts: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(texts.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(Color.deep).frame(width: 6, height: 6).offset(y: -2)
                    Text(Fmt.emphasised(t))
                        .font(.callout)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12)
                if i < texts.count - 1 { Divider().padding(.leading, 16) }
            }
        }
    }
}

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

struct SectionTable: View {
    let section: Outlook.Section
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
            if let n = section.note, !n.isEmpty {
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
