import SwiftUI

/// Search across the whole of Salmon Outlook: the app's screens and every table of the website
/// (data/search_index.json). Understands French and English words: "prix import US Féroé" works.
struct SearchScreen: View {
    @Environment(OutlookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let open: (Screen) -> Void
    @State var query = ""
    @State var index: SearchIndex? = nil
    @State var loading = true

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section("Try") {
                        ForEach(["US import price Faroe", "Norway lice", "Chile wellboats", "Scotland mortality",
                                 "sea temperature Chile", "prix spot Norvège"], id: \.self) { s in
                            Button { query = s } label: { Label(s, systemImage: "magnifyingglass") }
                        }
                    }
                } else {
                    let screens = matchingScreens
                    if !screens.isEmpty {
                        Section("In the app") {
                            ForEach(screens) { s in
                                Button {
                                    dismiss()
                                    open(s)
                                } label: {
                                    Label(s.title, systemImage: s.icon ?? "chart.bar.fill")
                                }
                            }
                        }
                    }
                    let rows = index?.search(query) ?? []
                    if !rows.isEmpty {
                        Section("In the tables (\(rows.count))") {
                            ForEach(rows) { r in ResultRow(result: r) }
                        }
                    }
                    if screens.isEmpty && rows.isEmpty && !loading {
                        Text("Nothing found. Try other words, in English or in French.").foregroundStyle(.secondary)
                    }
                    Section {
                        Link(destination: Source.page("production.html") ?? Source.site) {
                            Label("Full search on the website", systemImage: "safari")
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Price, country, farm, disease…")
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } }
            }
            .overlay { if loading && index == nil && !query.isEmpty { ProgressView() } }
            .task {
                if index == nil { index = await SearchIndex.load() }
                loading = false
            }
        }
        .tint(.deep)
    }

    private var matchingScreens: [Screen] {
        let words = SearchIndex.words(query)
        guard !words.isEmpty else { return [] }
        return store.manifest.tabs.flatMap { tab in
            tab.screens.filter { s in
                let o = store.outlook(s.id)
                let text = SearchIndex.normalise([tab.title, s.title, s.intro ?? "", o?.name ?? "", o?.headline?.label ?? "",
                                                  (o?.summary ?? []).joined(separator: " ")].joined(separator: " "))
                return words.allSatisfy { w in SearchIndex.variants(w).contains { text.contains($0) } }
            }.map { Screen(id: $0.id, title: "\(tab.title) · \($0.title)", file: $0.file, icon: $0.icon, intro: $0.intro) }
        }
    }
}

private struct ResultRow: View {
    let result: SearchIndex.Result
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(result.place).font(.caption.weight(.semibold)).foregroundStyle(Color.deep)
            Text(result.title).font(.subheadline.weight(.semibold))
            if !result.cells.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(result.cells.prefix(8).enumerated()), id: \.offset) { _, c in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.0).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                Text(c.1).font(.caption.weight(.semibold).monospacedDigit()).lineLimit(1)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(Color.deep.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// The website's index of all its tables and notes, searched on the phone.
struct SearchIndex: Sendable {
    struct Result: Identifiable, Sendable {
        let id = UUID()
        let place: String          // tab and section
        let title: String          // first cell of the row, or the note
        let cells: [(String, String)]
        let score: Int
    }

    private struct Row: Sendable {
        let place: String
        let title: String
        let cells: [(String, String)]
        let text: String
    }

    private let rows: [Row]

    static func load() async -> SearchIndex? {
        guard let result = try? await URLSession.shared.data(from: Source.data.appendingPathComponent("search_index.json")),
              let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
              let tabs = json["tabs"] as? [[String: Any]] else { return nil }
        var rows: [Row] = []
        for tab in tabs {
            let label = (tab["label"] as? String) ?? (tab["panel"] as? String) ?? ""
            for table in (tab["tables"] as? [[String: Any]]) ?? [] {
                let sec = (table["sec"] as? String) ?? ""
                let head = ((table["h"] as? [Any]) ?? []).map { "\($0)" }
                for r in (table["r"] as? [[Any]]) ?? [] {
                    let cells = r.map { "\($0)" }
                    guard let first = cells.first else { continue }
                    let pairs = zip(head.dropFirst(), cells.dropFirst()).map { ($0, $1) }.filter { !$0.1.isEmpty }
                    let place = sec.isEmpty ? label : "\(label) · \(sec)"
                    rows.append(Row(place: place, title: first, cells: pairs,
                                    text: normalise(([place] + head + cells).joined(separator: " "))))
                }
            }
            for note in (tab["notes"] as? [[String: Any]]) ?? [] {
                let sec = (note["sec"] as? String) ?? ""
                let t = (note["t"] as? String) ?? ""
                rows.append(Row(place: label, title: sec.isEmpty ? String(t.prefix(140)) : sec, cells: [],
                                text: normalise([label, sec, t].joined(separator: " "))))
            }
        }
        return SearchIndex(rows: rows)
    }

    func search(_ query: String) -> [Result] {
        let words = Self.words(query)
        guard !words.isEmpty else { return [] }
        var out: [Result] = []
        for r in rows {
            var score = 0
            var all = true
            for w in words {
                let hit = Self.variants(w).contains { r.text.contains($0) }
                if !hit { all = false; break }
                score += Self.normalise(r.title).contains(w) ? 3 : 1
            }
            if all { out.append(Result(place: r.place, title: r.title, cells: r.cells, score: score)) }
        }
        return Array(out.sorted { $0.score > $1.score }.prefix(60))
    }

    // MARK: words

    static func normalise(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en")).lowercased()
    }

    static let stop: Set<String> = ["de", "du", "des", "la", "le", "les", "en", "et", "a", "au", "aux", "of", "the", "in", "for", "and", "to", "par", "pour", "sur"]

    static func words(_ q: String) -> [String] {
        normalise(q).split { !$0.isLetter && !$0.isNumber && $0 != "+" }.map(String.init)
            .filter { !$0.isEmpty && !stop.contains($0) }
    }

    /// French words and short forms mapped to the English words of the data.
    static let synonyms: [String: [String]] = [
        "prix": ["price"], "import": ["import"], "importation": ["import"], "importations": ["import"],
        "export": ["export"], "exportation": ["export"], "exportations": ["export"],
        "feroe": ["faroe", "faroes", "fo"], "feroes": ["faroe", "faroes"], "faroe": ["faroe", "faroes"],
        "norvege": ["norway", "norwegian"], "norway": ["norway", "norwegian"], "chili": ["chile", "chilean"],
        "ecosse": ["scotland", "scottish"], "islande": ["iceland"], "canada": ["canada"], "irlande": ["ireland"],
        "us": ["us", "usa", "united states"], "usa": ["us", "usa", "united states"], "etats": ["united states", "us"],
        "unis": ["united states", "us"], "chine": ["china"], "japon": ["japan"], "pologne": ["poland"],
        "saumon": ["salmon"], "mortalite": ["mortality"], "poux": ["lice"], "temperature": ["temperature", "sea"],
        "mer": ["sea"], "abattage": ["harvest"], "recolte": ["harvest"], "biomasse": ["biomass"],
        "maladie": ["disease"], "maladies": ["disease"], "aliment": ["feed"], "calibre": ["size", "kg"],
        "frais": ["fresh"], "congele": ["frozen"], "filet": ["fillet"], "filets": ["fillet"], "entier": ["whole"],
        "ferme": ["farm", "site"], "fermes": ["farm", "site"], "zone": ["zone", "po"],
    ]

    static func variants(_ w: String) -> [String] {
        var v = [w]
        if let s = synonyms[w] { v += s }
        if w.count > 4, w.hasSuffix("s") { v.append(String(w.dropLast())) }
        return v
    }
}
