import SwiftUI

/// Root of the app, like the website: a side menu on the left (opened from the logo, top left)
/// with the main categories, and for each category a floating bar at the bottom right
/// with its sections (five at most), within easy reach of the right thumb.
/// Categories and sections come from data/app/manifest.json.
struct ContentView: View {
    @Environment(OutlookStore.self) private var store
    @State private var categoryID = "news"
    @State private var sectionID: [String: String] = [:]
    @State private var menuOpen = false
    @State private var barCollapsed = false

    private var category: AppTab {
        store.manifest.tabs.first { $0.id == categoryID } ?? store.manifest.tabs[0]
    }
    private var section: Screen {
        let id = sectionID[category.id]
        return category.screens.first { $0.id == id } ?? category.screens[0]
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            NavigationStack {
                OutlookScreen(screen: section)
                    .id(section.id)
                    .navigationTitle(category.screens.count > 1 ? "\(category.title) · \(section.title)" : category.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationDestination(for: Screen.self) { OutlookScreen(screen: $0) }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                withAnimation(.snappy) { menuOpen = true }
                            } label: {
                                HStack(spacing: 6) {
                                    Image("Logo").resizable().scaledToFill()
                                        .frame(width: 30, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Image(systemName: "line.3.horizontal").font(.footnote.weight(.bold))
                                }
                            }
                            .accessibilityLabel("Open the menu")
                        }
                    }
            }
            .id(category.id)

            if category.screens.count > 1 {
                SectionBar(screens: category.screens, selected: section.id, collapsed: $barCollapsed) { id in
                    withAnimation(.snappy) { sectionID[category.id] = id }
                }
                .padding(.trailing, 14)
                .padding(.bottom, 6)
            }

            if menuOpen {
                SideMenu(categories: store.manifest.tabs, selected: category.id) { id in
                    withAnimation(.snappy) {
                        categoryID = id
                        menuOpen = false
                        barCollapsed = false
                    }
                } close: {
                    withAnimation(.snappy) { menuOpen = false }
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .tint(.deep)
        .task { await store.refreshAll() }
    }
}

// MARK: - Bottom bar, on the right

/// Floating bar with the sections of the current category. It folds into one button
/// (the current section) so it never hides the content.
struct SectionBar: View {
    let screens: [Screen]
    let selected: String
    @Binding var collapsed: Bool
    let select: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            if collapsed {
                let s = screens.first { $0.id == selected } ?? screens[0]
                Button {
                    withAnimation(.snappy) { collapsed = false }
                } label: {
                    item(s, on: true)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    withAnimation(.snappy) { collapsed = true }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 52)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fold the bar")
                ForEach(screens) { s in
                    Button { select(s.id) } label: { item(s, on: s.id == selected) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(4)
        .glassCapsule()
    }

    private func item(_ s: Screen, on: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: s.icon ?? "circle").font(.system(size: 18, weight: .semibold))
            Text(s.title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(on ? Color.deep : Color.primary)
        .frame(width: 62, height: 52)
        .background(on ? Color.deep.opacity(0.16) : Color.clear, in: Capsule())
        .contentShape(Capsule())
    }
}

extension View {
    /// Liquid Glass on iOS 26+, frosted material before.
    @ViewBuilder func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.cardStroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

// MARK: - Side menu, on the left

struct SideMenu: View {
    let categories: [AppTab]
    let selected: String
    let pick: (String) -> Void
    let close: () -> Void
    @GestureState var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture(perform: close)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image("Logo").resizable().scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Salmon Outlook").font(.headline)
                        Text("Farmed salmon supply").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("Close the menu")
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 18)

                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(categories) { c in
                            if c.id == "markets" { header("Markets") }
                            else if c.id == "norway" { header("Basins") }
                            Button { pick(c.id) } label: { row(c) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                }

                Spacer(minLength: 0)
                Divider()
                Link(destination: Source.site) {
                    Label("Open the website", systemImage: "safari").font(.subheadline)
                }
                .padding(18)
            }
            .frame(width: 300)
            .frame(maxHeight: .infinity)
            .background(Color.card.ignoresSafeArea())
            .offset(x: min(0, drag))
            .gesture(DragGesture().updating($drag) { v, s, _ in s = v.translation.width }
                .onEnded { v in if v.translation.width < -80 { close() } })
            .transition(.move(edge: .leading))
        }
    }

    private func header(_ t: String) -> some View {
        Text(t.uppercased()).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 4)
    }

    private func row(_ c: AppTab) -> some View {
        let on = c.id == selected
        return HStack(spacing: 14) {
            Image(systemName: c.icon).font(.title3)
                .foregroundStyle(on ? Color.white : Color.deep)
                .frame(width: 38, height: 38)
                .background(on ? Color.deep : Color.deep.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(c.title).font(.body.weight(on ? .bold : .medium))
            Spacer()
            Text("\(c.screens.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(on ? Color.deep.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - Cards and about (used by other screens)

/// A card with a screen's key figure, its unit and its change.
struct ScreenCard: View {
    let screen: Screen
    let outlook: Outlook?

    var body: some View {
        let h = outlook?.headline
        let unit = Fmt.unit(in: h?.label ?? "")
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: screen.icon ?? "chart.bar.fill")
                .font(.headline)
                .foregroundStyle(Color.deep)
                .frame(width: 42, height: 42)
                .background(Color.deep.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(screen.title).font(.headline)
                if let label = h?.label {
                    Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let v = h?.value {
                Text(Fmt.value(v, unit: unit))
                    .font(.system(.headline, design: .rounded).weight(.bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
