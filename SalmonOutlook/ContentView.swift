import SwiftUI

/// Root of the app. The tabs (World, Norway, Chile, Prices, More) and their screens
/// come from data/app/manifest.json in the data repository.
struct ContentView: View {
    @Environment(OutlookStore.self) private var store

    var body: some View {
        TabView {
            ForEach(store.manifest.tabs) { tab in
                NavigationStack {
                    TabRoot(tab: tab)
                        .navigationDestination(for: Screen.self) { OutlookScreen(screen: $0) }
                }
                .tabItem { Label(tab.title, systemImage: tab.icon) }
                .tag(tab.id)
            }
        }
        .tint(.deep)
        .glassTabBar()
        .task { await store.refreshAll() }
    }
}

extension View {
    /// iOS 26+: Liquid Glass tab bar that shrinks when scrolling down, like the App Store.
    /// Older iOS versions keep the classic tab bar.
    @ViewBuilder func glassTabBar() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}

/// What a tab shows: one screen directly, several screens with chips on top, or (More) a list of cards.
struct TabRoot: View {
    let tab: AppTab

    var body: some View {
        if tab.id == "more" {
            MoreList(screens: tab.screens)
        } else if tab.screens.count == 1, let s = tab.screens.first {
            OutlookScreen(screen: s)
        } else {
            ChipsHub(tab: tab)
        }
    }
}

/// Several screens in one tab: a row of chips on top, like the filters of a social app.
struct ChipsHub: View {
    let tab: AppTab
    @State private var selected: String = ""

    private var current: Screen {
        tab.screens.first { $0.id == selected } ?? tab.screens[0]
    }

    var body: some View {
        OutlookScreen(screen: current, chips: AnyView(chips))
            .id(current.id)
            .navigationTitle(tab.title)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tab.screens) { s in
                    let on = s.id == current.id
                    Button {
                        withAnimation(.snappy) { selected = s.id }
                    } label: {
                        Label(s.title, systemImage: s.icon ?? "circle")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .background(on ? Color.deep : Color.card, in: Capsule())
                            .overlay(Capsule().stroke(on ? Color.clear : Color.cardStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - More

/// Other basins, grouped by country ("Scotland · Mortality" goes under Scotland).
struct MoreList: View {
    let screens: [Screen]
    @Environment(OutlookStore.self) private var store

    private struct ScreenGroup: Identifiable {
        let id: String
        let screens: [Screen]
    }

    private var groups: [ScreenGroup] {
        var order: [String] = []
        var map: [String: [Screen]] = [:]
        for s in screens {
            let key = s.title.components(separatedBy: " · ").first ?? s.title
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(s)
        }
        return order.map { ScreenGroup(id: $0, screens: map[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(groups) { g in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(g.id).font(.title3.weight(.bold)).padding(.horizontal, 4)
                        ForEach(g.screens) { s in
                            NavigationLink(value: s) {
                                ScreenCard(screen: s, outlook: store.outlook(s.id))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                AboutCard()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle("More")
        .refreshable { await store.refreshAll() }
    }
}

/// A card with the screen's key figure, its unit and its change.
struct ScreenCard: View {
    let screen: Screen
    let outlook: Outlook?

    var body: some View {
        let h = outlook?.headline
        let unit = Fmt.unit(in: h?.label ?? "")
        let title = screen.title.components(separatedBy: " · ").last ?? screen.title
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: screen.icon ?? "chart.bar.fill")
                .font(.headline)
                .foregroundStyle(Color.deep)
                .frame(width: 42, height: 42)
                .background(Color.deep.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if let label = h?.label {
                    Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if let v = h?.value {
                    Text(Fmt.value(v, unit: unit))
                        .font(.system(.headline, design: .rounded).weight(.bold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if let c = h?.change {
                    Text(Fmt.change(c))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Fmt.changeColor(c))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Fmt.changeColor(c).opacity(0.14), in: Capsule())
                }
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

struct AboutCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About").font(.title3.weight(.bold)).padding(.horizontal, 4)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Forecasts and indicators of farmed Atlantic salmon supply, read from the public Salmon Outlook data. Figures marked as estimates are projections, not observations.")
                        .font(.callout)
                    Divider()
                    Link(destination: Source.site) {
                        Label("Website", systemImage: "safari")
                    }
                    Link(destination: URL(string: "https://github.com/EmileviardotFO/saumon")!) {
                        Label("Public data on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                .tint(.deep)
            }
        }
    }
}
