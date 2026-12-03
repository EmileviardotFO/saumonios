import SwiftUI

/// "The week in brief": four cards — top stories, what changed (each opens the page behind it),
/// the price in one line, and what comes next.
struct BriefView: View {
    let brief: Outlook.Brief
    var seeAllNews: () -> Void
    @State var translated: [String: String] = [:]

    private var asNews: [Outlook.NewsItem] {
        brief.stories.compactMap { s in
            guard let url = s.url else { return nil }
            return Outlook.NewsItem(title: s.title, source: s.sources ?? "", url: url, date: nil, lang: s.lang,
                                    basin: nil, flag: nil, themes: nil, more: nil)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if !brief.stories.isEmpty { stories }
            if !brief.changes.isEmpty { changes }
            if let p = brief.price { priceLine(p) }
            if !brief.coming.isEmpty { coming }
        }
        .modifier(NewsTranslation(items: asNews, translated: $translated))
    }

    // MARK: cards

    private func card<C: View>(_ title: String, _ icon: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(title, systemImage: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .labelStyle(TintedIcon())
                .padding(.bottom, 10)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
    }

    private var stories: some View {
        card("Top stories · \(brief.week ?? "this week")", "newspaper") {
            ForEach(Array(brief.stories.enumerated()), id: \.offset) { i, s in
                if i > 0 { Divider().padding(.vertical, 10) }
                let item = asNews.first { $0.url == s.url }
                Group {
                    if let item, let url = NewsFeed.link(item) {
                        Link(destination: url) { story(s) }.buttonStyle(.plain)
                    } else {
                        story(s)
                    }
                }
            }
            Divider().padding(.top, 10)
            Button(action: seeAllNews) {
                HStack(spacing: 6) {
                    Text("See all the news of the week")
                    Image(systemName: "arrow.down")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.deep)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            }
            .buttonStyle(.plain)
        }
    }

    private func story(_ s: Outlook.Brief.Story) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                ForEach(Array((s.tags ?? []).enumerated()), id: \.offset) { i, t in
                    Text(t).font(.caption2.weight(.medium))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .foregroundStyle(i == 0 ? Color.deep : Color(red: 0.05, green: 0.27, blue: 0.49))
                        .background((i == 0 ? Color.deep : Color(red: 0.22, green: 0.54, blue: 0.87)).opacity(0.12), in: Capsule())
                }
            }
            Text(s.url.flatMap { translated[$0] } ?? s.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let why = s.why, !why.isEmpty {
                Text(why).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 4) {
                Text("\(s.n ?? 1) articles" + (s.sources.map { " · \($0)" } ?? "")
                     + (s.translated == true ? " · translated" : ""))
                Image(systemName: "arrow.up.right.square")
            }
            .font(.caption)
            .foregroundStyle(Color.deep)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var changes: some View {
        card("What changed this week", "arrow.left.arrow.right") {
            ForEach(Array(brief.changes.enumerated()), id: \.offset) { i, c in
                if i > 0 { Divider().padding(.vertical, 8) }
                if let s = c.screen {
                    NavigationLink(value: s) { change(c, link: true) }.buttonStyle(.plain)
                } else if let u = c.url, let url = URL(string: u) {
                    Link(destination: url) { change(c, link: true) }.buttonStyle(.plain)
                } else {
                    change(c, link: false)
                }
            }
        }
    }

    private func change(_ c: Outlook.Brief.Change, link: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            let good = c.status == "good"
            Image(systemName: good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(good ? Color.up : Color.down)
                .frame(width: 22)
            if let code = c.code.flatMap({ Fmt.code($0) }) { CountryMark(code: code, size: 18) }
            VStack(alignment: .leading, spacing: 1) {
                Text(c.basin ?? "").font(.subheadline.weight(.semibold))
                Text(Fmt.emphasised(c.text)).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if link {
                Image(systemName: "chart.bar.xaxis").font(.caption.weight(.bold)).foregroundStyle(Color.deep)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }

    private func priceLine(_ p: Outlook.Brief.Price) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "eurosign.circle").foregroundStyle(Color.deep)
            Text("Price, \(p.label ?? "")").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(Fmt.emphasised(p.text)).font(.footnote).multilineTextAlignment(.trailing)
        }
        .padding(14)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
    }

    private var coming: some View {
        card("Coming up", "calendar") {
            ForEach(Array(brief.coming.enumerated()), id: \.offset) { _, c in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(c.when).font(.footnote.weight(.semibold).monospacedDigit()).frame(width: 82, alignment: .leading)
                    Text(c.what).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }
        }
    }
}

/// Section icon in the app's green, label in grey.
struct TintedIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(Color.deep)
            configuration.title
        }
    }
}
