import SwiftUI

/// Root of the app, like the website: a side menu on the left (logo top left, or swipe from left to right
/// anywhere) with the main categories, and for each category a floating bar at the bottom with its sections
/// (five at most). The bar folds into a round button on the right, with the country's flag.
/// Categories and sections come from data/app/manifest.json.
struct ContentView: View {
    @Environment(OutlookStore.self) private var store
    @State private var categoryID = "home"
    @State private var sectionID: [String: String] = [:]
    @State private var menuOpen = false
    @State private var barFolded = false
    @State private var searching = false
    @State private var notifNotice: NotifNotice? = nil
    enum NotifNotice { case scheduled, denied }
    @State private var pushed: [Screen] = []

    private var category: AppTab {
        store.manifest.tabs.first { $0.id == categoryID } ?? store.manifest.tabs[0]
    }
    private var section: Screen {
        let id = sectionID[category.id]
        return category.screens.first { $0.id == id } ?? category.screens[0]
    }
    /// The bottom bar follows the page: inside a market, its own sections (overview, by origin, by product).
    private var bar: AppTab {
        if let top = pushed.last, let o = store.outlook(top.id), !o.subpages.isEmpty {
            return AppTab(id: "sub_" + (o.subpages.first?.id ?? top.id), title: o.name, icon: "globe",
                          flag: o.look?.mark, colors: o.look?.colors, screens: o.subpages)
        }
        if !pushed.isEmpty { return AppTab(id: "none", title: "", icon: "circle", screens: []) }
        return category
    }

    private var colors: [Color]? {
        guard let c = category.colors, c.count == 2 else { return nil }
        return c.map { Color(hex: $0) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $pushed) {
                OutlookScreen(screen: section,
                              header: AnyView(CategoryBanner(category: category, section: section, colors: colors)),
                              colors: colors,
                              onScroll: { down in withAnimation(.snappy) { barFolded = down } })
                    .id(section.id)
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Screen.self) { s in
                        OutlookScreen(screen: s, header: AnyView(PageTitle(screen: s)), colors: colors)
                            .id(s.id)
                            .toolbar(.hidden, for: .navigationBar)
                    }
            }
            .id(category.id)
            .overlay(alignment: .top) { topButtons }
            .alert(notifNotice == .denied ? "Notifications are off" : "Notification on its way",
                   isPresented: Binding(get: { notifNotice != nil }, set: { if !$0 { notifNotice = nil } })) {
                if notifNotice == .denied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    Button("Not now", role: .cancel) {}
                } else {
                    Button("OK", role: .cancel) {}
                }
            } message: {
                Text(notifNotice == .denied
                     ? "Allow notifications for Salmon Outlook in Settings, then try again."
                     : "It arrives in 5 seconds. Lock your phone or stay here, then tap it to open the report.")
            }
            .onChange(of: pushed) { _, _ in withAnimation(.snappy) { barFolded = false } }
            .scaleEffect(menuOpen ? 0.94 : 1, anchor: .trailing)
            .blur(radius: menuOpen ? 2 : 0)

            if bar.screens.count > 1 && !menuOpen {
                SectionBar(category: bar, selected: pushed.last?.id ?? section.id, folded: $barFolded) { id in
                    if pushed.isEmpty {
                        withAnimation(.snappy) {
                            sectionID[category.id] = id
                            pushed = []
                        }
                    } else if let s = bar.screens.first(where: { $0.id == id }) {
                        // Inside a page with its own sections: switch section in place, no push animation
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) { pushed[pushed.count - 1] = s }
                    }
                }
                .id(bar.id)
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if menuOpen {
                SideMenu(categories: store.manifest.tabs, selected: category.id) { id in
                    withAnimation(.spring(duration: 0.45, bounce: 0.18)) {
                        categoryID = id
                        pushed = []
                        menuOpen = false
                        barFolded = false
                    }
                } search: {
                    withAnimation(.snappy) { menuOpen = false }
                    searching = true
                } test: {
                    withAnimation(.snappy) { menuOpen = false }
                    // The alert page, or a built-in fallback if the manifest in cache is older
                    let alert = store.manifest.alerts.first
                        ?? Screen(id: "alert_gb_mortality", title: "Scotland mortality report",
                                  file: "app/alert_gb_mortality.json", icon: "bell.badge.fill", intro: nil)
                    Task {
                        switch await Notifier.simulate(alert, store: store) {
                        case .scheduled: notifNotice = .scheduled
                        case .denied: notifNotice = .denied
                        }
                    }
                } close: {
                    withAnimation(.spring(duration: 0.45, bounce: 0.18)) { menuOpen = false }
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
                .zIndex(2)
            }
        }
        // Swipe from left to right anywhere to open the menu
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { v in
                // not from the bottom bar: sliding along it changes section
                guard !menuOpen, v.translation.width > 70, abs(v.translation.height) < 60,
                      v.startLocation.y < UIScreen.main.bounds.height - 130 else { return }
                if pushed.isEmpty {
                    withAnimation(.spring(duration: 0.45, bounce: 0.18)) { menuOpen = true }
                } else {
                    pushed.removeLast()      // inside a page: the swipe goes back, like everywhere on iPhone
                }
            }
        )
        .sheet(isPresented: $searching) {
            SearchScreen { s in open(s) }
        }
        // Page opened by tapping a notification: the whole report, ready to read
        .sheet(item: notificationScreen) { s in
            NavigationStack {
                OutlookScreen(screen: s)
                    .navigationTitle(store.outlook(s.id)?.name ?? s.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { store.notificationScreenID = nil }
                        }
                    }
            }
            .tint(.deep)
        }
        .tint(.deep)
        .task { await store.refreshAll() }
    }

    private var notificationScreen: Binding<Screen?> {
        Binding(
            get: { store.notificationScreenID.flatMap { id in store.manifest.all.first { $0.id == id } } },
            set: { store.notificationScreenID = $0?.id }
        )
    }

    /// Logo (menu) top left, search top right, floating over the coloured header.
    private var topButtons: some View {
        HStack {
            if !pushed.isEmpty {
                // Inside a page opened from a list: a back button takes the place of the logo
                Button { pushed.removeLast() } label: {
                    Image(systemName: "chevron.left").font(.headline.weight(.bold)).foregroundStyle(Color.primary)
                        .frame(width: 40, height: 40)
                        .glassCircle()
                }
                .accessibilityLabel("Back")
            } else {
            Button {
                withAnimation(.spring(duration: 0.45, bounce: 0.18)) { menuOpen = true }
            } label: {
                let size: CGFloat = barFolded ? 32 : 44
                Image("Logo").resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    .animation(.spring(duration: 0.35), value: barFolded)
            }
            .accessibilityLabel("Open the menu")
            }
            Spacer()
            Button { searching = true } label: {
                Image(systemName: "magnifyingglass").font(.headline).foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40)
                    .glassCircle()
            }
            .accessibilityLabel("Search")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .background(alignment: .top) {
            // Soft fade under the status bar and the buttons, so text never runs under them
            LinearGradient(colors: [Color.appBackground, Color.appBackground.opacity(0.85), Color.appBackground.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 110)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    /// Opens a screen found by the search: its category and section if it has one.
    private func open(_ s: Screen) {
        if let cat = store.manifest.tabs.first(where: { $0.screens.contains { $0.id == s.id } }) {
            withAnimation(.snappy) {
                categoryID = cat.id
                sectionID[cat.id] = s.id
                pushed = []
            }
        }
    }
}

// MARK: - Header of each category

/// Title of a page opened from a list (a market, a country): centred, on the line of the back button.
struct PageTitle: View {
    let screen: Screen
    @Environment(OutlookStore.self) private var store
    var body: some View {
        let name = store.outlook(screen.id)?.name ?? screen.title
        let parts = name.components(separatedBy: " · ")
        Text(parts.first == "Markets" && parts.count > 1 ? parts[1] : (parts.first ?? name))
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .padding(.horizontal, 64)
            .padding(.top, 4)
    }
}

/// Light, centred title: flag, country, section. No coloured block: the colours stay on the key-figure card.
struct CategoryBanner: View {
    let category: AppTab
    let section: Screen
    let colors: [Color]?

    var body: some View {
        // Same line as the logo (left) and the search button (right): no empty band at the top.
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                if let code = Fmt.code(category.flag), !["news", "home", "markets"].contains(category.id) {
                    CountryMark(code: code, size: 24)
                }
                Text(category.title).font(.system(size: 22, weight: .bold, design: .rounded)).lineLimit(1)
            }
            .frame(height: 44)
            if category.screens.count > 1 {
                Text(section.title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 64)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }
}

// MARK: - Bottom bar

/// The sections of the bar, App Store style: the selected one sits in a bubble that slides to the next one
/// with a spring; slide your finger along the bar, the bubble follows, and the section under it opens on release.
struct SlidingTabs: View {
    let screens: [Screen]
    let selected: String
    let tint: Color
    let select: (String) -> Void
    @State var dragX: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width / CGFloat(max(screens.count, 1))
            let selIndex = screens.firstIndex { $0.id == selected } ?? 0
            let hover = dragX.map { min(max(Int($0 / w), 0), screens.count - 1) }
            let shown = hover ?? selIndex
            ZStack(alignment: .leading) {
                // the bubble
                // a soft rounded rectangle, never a circle, however narrow the section
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(tint.opacity(dragX == nil ? 0.16 : 0.24))
                    .frame(width: max(w - 4, 40), height: geo.size.height - 10)
                    .scaleEffect(dragX == nil ? 1 : 1.06)
                    .offset(x: CGFloat(shown) * w + (w - max(w - 4, 40)) / 2)
                    .animation(.spring(response: 0.35, dampingFraction: 0.72), value: shown)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dragX == nil)
                HStack(spacing: 0) {
                    ForEach(Array(screens.enumerated()), id: \.element.id) { i, s in
                        let on = i == shown
                        VStack(spacing: 3) {
                            Image(systemName: s.icon ?? "circle")
                                .font(.system(size: 19, weight: on ? .bold : .regular))
                                .symbolVariant(on ? .fill : .none)
                                .scaleEffect(on && dragX != nil ? 1.12 : 1)
                            Text(s.title).font(.system(size: screens.count > 6 ? 9 : 10, weight: on ? .bold : .medium))
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(on ? tint : Color.primary.opacity(0.75))
                        .frame(width: w, height: geo.size.height)
                        .contentShape(Rectangle())
                        .animation(.snappy, value: on)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in dragX = v.location.x }
                    .onEnded { v in
                        let i = min(max(Int(v.location.x / w), 0), screens.count - 1)
                        dragX = nil
                        if screens[i].id != selected {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { select(screens[i].id) }
                        }
                    }
            )
            .sensoryFeedback(.selection, trigger: hover)
        }
        .frame(height: 58)
        .padding(.horizontal, 6)
    }
}

/// Section bar: centred at the bottom like the iPhone tab bar; while scrolling down it folds into a round
/// button on the right with the country's flag. Touch the flag to unfold it.
struct SectionBar: View {
    let category: AppTab
    let selected: String
    @Binding var folded: Bool
    let select: (String) -> Void

    /// The country's main colour: a light wash on the bar (15 %) and the colour of the selected section.
    private var tint: Color? {
        guard !["home", "news", "markets"].contains(category.id), let hex = category.colors?.first else { return nil }
        return Color(hex: hex)
    }

    var body: some View {
        HStack {
            if folded {
                Spacer()
                Button {
                    withAnimation(.snappy) { folded = false }
                } label: {
                    Group {
                        if ["home", "news", "markets", "biology"].contains(category.id) || category.flag == nil {
                            Image(systemName: category.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.deep)
                        } else {
                            CountryMark(code: Fmt.code(category.flag) ?? "•", size: 30)
                        }
                    }
                    .frame(width: 58, height: 58)
                    .background(Circle().fill((tint ?? .clear).opacity(0.15)))
                    .glassCircle()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show the sections")
            } else {
                SlidingTabs(screens: category.screens, selected: selected, tint: tint ?? Color.deep, select: select)
                    .frame(maxWidth: 420)
                    .background(Capsule().fill((tint ?? .clear).opacity(0.15)))
                    .glassCapsule()
                .frame(maxWidth: .infinity)
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

extension View {
    /// Liquid Glass on iOS 26+, frosted material before.
    @ViewBuilder func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(Color.card.opacity(0.72)).interactive(), in: Capsule())
        } else {
            self.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.cardStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }

    @ViewBuilder func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(Color.card.opacity(0.72)).interactive(), in: Circle())
        } else {
            self.background(.regularMaterial, in: Circle())
                .overlay(Circle().stroke(Color.cardStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
        }
    }

    /// Side menu panel: Liquid Glass lightly tinted so the text stays easy to read.
    @ViewBuilder func glassPanel() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(Color.card.opacity(0.55)), in: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 34, topTrailingRadius: 34, style: .continuous))
        } else {
            self.background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 34, topTrailingRadius: 34, style: .continuous))
        }
    }
}

// MARK: - Side menu

struct SideMenu: View {
    let categories: [AppTab]
    let selected: String
    let pick: (String) -> Void
    let search: () -> Void
    let test: () -> Void
    let close: () -> Void
    @GestureState var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.25).ignoresSafeArea().onTapGesture(perform: close)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image("Logo").resizable().scaledToFill()
                        .frame(width: 46, height: 46)
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Salmon Outlook").font(.title3.weight(.bold))
                        Text("Farmed salmon, worldwide").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)

                Button(action: search) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                        Text("Search prices, farms, countries…").lineLimit(1)
                        Spacer()
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Color.primary.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(categories) { c in
                            if c.id == "markets" { header("Markets") }
                            else if c.id == "news" { header("News") }
                            else if c.id == "norway" { header("Basins") }
                            else if c.id == "biology" { header("Biology") }
                            Button { pick(c.id) } label: { row(c) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }

                Divider().padding(.horizontal, 20)
                Button(action: test) {
                    Label("Try a notification (in 5 s)", systemImage: "bell.badge").font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 20).padding(.top, 16)
                Link(destination: Source.site) {
                    Label("Open the website", systemImage: "safari").font(.subheadline.weight(.medium))
                }
                .padding(20)
            }
            .padding(.top, 64)     // clear of the Dynamic Island
            .frame(width: 310)
            .frame(maxHeight: .infinity, alignment: .top)
            .glassPanel()
            .ignoresSafeArea(edges: .vertical)
            .shadow(color: .black.opacity(0.25), radius: 30, x: 8)
            .offset(x: min(0, drag))
            .gesture(DragGesture().updating($drag) { v, s, _ in s = v.translation.width }
                .onEnded { v in if v.translation.width < -80 { close() } })
        }
    }

    private func header(_ t: String) -> some View {
        Text(t.uppercased()).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 4)
    }

    private func row(_ c: AppTab) -> some View {
        let on = c.id == selected
        return HStack(spacing: 14) {
            Group {
                if ["home", "news", "markets", "biology"].contains(c.id) {
                    Image(systemName: c.icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.deep)
                } else {
                    CountryMark(code: Fmt.code(c.flag) ?? "•", size: 26)
                }
            }
            .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.title).font(.body.weight(on ? .bold : .semibold))
                Text(c.screens.map(\.title).joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(on ? Color.deep.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}
