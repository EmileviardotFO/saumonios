import Foundation

/// A text cell that accepts a string, a number or null in the JSON,
/// so that a small change in the data never breaks decoding.
struct FlexString: Decodable, Hashable, Sendable {
    let text: String

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { text = "" }
        else if let s = try? c.decode(String.self) { text = s }
        else if let d = try? c.decode(Double.self) {
            text = d == d.rounded() ? String(Int(d)) : String(d)
        }
        else if let b = try? c.decode(Bool.self) { text = b ? "yes" : "no" }
        else { text = "" }
    }
}

extension Array where Element == FlexString {
    subscript(safe i: Int) -> String { indices.contains(i) ? self[i].text : "" }
}

/// One basin outlook: data/outlook_<id>.json in the public repository.
/// Every block is optional: a missing block is simply not shown.
struct Outlook: Decodable, Sendable {
    struct Meta: Decodable, Sendable {
        let updated: String?
        let dataTo: String?
        let next: String?
        enum CodingKeys: String, CodingKey { case updated, dataTo = "data_to", next }
    }

    struct Headline: Decodable, Sendable {
        let label: String
        let value: Double?
        let change: Double?
        let cur: Double?
        let curLabel: String?
        let range: [Double]?
        /// Other key figures shown in the same card: [label, value, comparison].
        let extras: [[FlexString]]?
        /// The value is itself a change in % (shown with its sign).
        let signed: Bool?
        enum CodingKeys: String, CodingKey { case label, value, change, cur, curLabel = "cur_label", range, extras, signed }
    }

    struct Tile: Hashable, Sendable {
        let label, value, sub: String
        var value2 = "", sub2 = ""     // optional second figure (e.g. price under volume)
    }

    struct Driver: Hashable, Sendable { let kind, title, text: String }

    struct Link: Hashable, Sendable { let title, href: String }

    struct Section: Decodable, Hashable, Sendable {
        let title: String
        let cols: [FlexString]
        let rows: [[FlexString]]
        let note: String?
    }

    /// One news subject: title (in its original language), source, link, country and themes.
    struct NewsItem: Decodable, Hashable, Sendable, Identifiable {
        let title: String
        let source: String
        let url: String
        let date: String?
        let lang: String?
        let basin: String?
        let flag: String?
        let themes: [String]?
        let more: Int?
        var id: String { url }
    }

    struct BasinRow: Decodable, Hashable, Sendable {
        let name: String
        let cur: Double?
        let next: Double?
        let href: String?
        let outlook: Bool?
    }

    let basin: String
    let name: String
    let page: String?
    let intro: String?
    let meta: Meta?
    let headline: Headline?
    let tiles: [Tile]
    let summary: [String]
    let charts: [OutlookChart]
    let lastYear: [String]
    let drivers: [Driver]
    let sections: [Section]
    let links: [Link]
    let method: String?
    let basins: [BasinRow]
    let news: [NewsItem]
    let notification: NotificationText?
    let priceTable: PriceGrid?
    let details: Details?
    let rankings: [Ranking]
    let look: Look?
    let seaMap: SeaMap?
    let introTitle: String?
    let brief: Brief?
    /// Norway, Generations page (a page of its own, drawn by GenerationsView).
    let gen: GenData?
    /// World, Big fish page (drawn by BigFishView).
    let big: BigData?

    /// "The week in brief" on the home page.
    struct Brief: Decodable, Hashable, Sendable {
        struct Story: Decodable, Hashable, Sendable {
            let title: String
            let tags: [String]?
            let why: String?
            let n: Int?
            let sources: String?
            let url: String?
            let lang: String?
            let translated: Bool?
        }
        struct Change: Decodable, Hashable, Sendable {
            let basin: String?
            let code: String?
            let status: String?
            let text: String
            let screen: Screen?
            let url: String?
        }
        struct Price: Decodable, Hashable, Sendable { let text: String; let label: String? }
        struct Coming: Decodable, Hashable, Sendable { let when: String; let what: String }
        let week: String?
        let stories: [Story]
        let changes: [Change]
        let price: Price?
        let coming: [Coming]
    }
    let tileMeta: [TileMeta?]

    /// Sea temperature: one point per farming zone, and the gap with normal over 12 months.
    struct SeaMap: Decodable, Hashable, Sendable {
        struct Point: Decodable, Hashable, Sendable { let name: String; let lat: Double; let lon: Double; let anom: Double? }
        let points: [Point]
        let series: [Double?]?
        let seriesLabel: String?
        let normal: String?
        enum CodingKeys: String, CodingKey { case points, series, normal; case seriesLabel = "series_label" }
    }
    /// Extra for a tile: where it is, its gap with normal month by month, and what "normal" means.
    struct TileMeta: Decodable, Hashable, Sendable {
        let lat: Double?
        let lon: Double?
        let series: [Double?]?
        let normal: String?
    }
    let subpages: [Screen]      // a page with its own sections (a market: overview, by origin, by product)

    /// Colours of the key-figure card and the country code shown faintly behind it (market pages).
    struct Look: Decodable, Hashable, Sendable {
        let colors: [String]?
        let mark: String?
    }

    /// A ranked list (exports by country, imports by market...). A row with a screen opens it.
    struct Ranking: Decodable, Hashable, Sendable {
        struct Row: Decodable, Hashable, Sendable {
            let label: String
            let flag: String?
            let code: String?
            let value: String?
            let sub: String?
            let change: Double?
            let price: String?
            let priceChange: Double?
            let screen: Screen?
            let charts: [OutlookChart]?
            let icon: String?
            let parts: [Part]?
            let url: String?
            enum CodingKeys: String, CodingKey {
                case label, flag, code, value, sub, change, price, screen, charts, icon, parts, url
                case priceChange = "price_change"
            }
        }
        /// A line inside a row: a product of a country, or a country of a product.
        struct Part: Decodable, Hashable, Sendable {
            let label: String
            let code: String?
            let icon: String?
            let value: String?
            let change: Double?
            let price: String?
            let priceChange: Double?
            enum CodingKeys: String, CodingKey {
                case label, code, icon, value, change, price
                case priceChange = "price_change"
            }
        }
        let title: String
        let icon: String?
        let note: String?
        let collapsed: Bool?
        let searchable: Bool?
        let rows: [Row]
    }

    /// Charts opened by tapping the main card, a tile or a row of the price table.
    struct Details: Decodable, Hashable, Sendable {
        let hero: [OutlookChart]
        let tiles: [[OutlookChart]?]
        let prices: [[OutlookChart]]
        enum CodingKeys: String, CodingKey { case hero, tiles, prices }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            hero = (try? c.decodeIfPresent([OutlookChart].self, forKey: .hero)) ?? []
            tiles = (try? c.decodeIfPresent([[OutlookChart]?].self, forKey: .tiles)) ?? []
            prices = (try? c.decodeIfPresent([[OutlookChart]].self, forKey: .prices)) ?? []
        }
    }

    /// Spot price by size group, in several currencies, with the change on a year in each one.
    struct PriceGrid: Decodable, Hashable, Sendable {
        struct Cell: Decodable, Hashable, Sendable { let cur: String; let price: Double?; let change: Double? }
        struct Row: Decodable, Hashable, Sendable { let label: String; let sub: String?; let vals: [Cell] }
        struct FX: Decodable, Hashable, Sendable { let pair: String; let now: Double?; let before: Double?; let change: Double? }
        let title: String
        let currencies: [String]
        let rows: [Row]
        let fx: [FX]?
        let effect: String?
        let note: String?
    }

    struct NotificationText: Decodable, Hashable, Sendable {
        let title: String
        let body: String
    }

    enum CodingKeys: String, CodingKey {
        case basin, name, page, intro, meta, headline, tiles, summary, charts
        case lastYear = "last_year"
        case drivers, sections, links, method, basins, news, notification
        case priceTable = "price_table"
        case details, rankings, look, subpages
        case seaMap = "map", tileMeta = "tile_meta", introTitle = "intro_title", brief, gen, big
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        basin = (try? c.decode(String.self, forKey: .basin)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? basin
        page = try? c.decodeIfPresent(String.self, forKey: .page)
        intro = try? c.decodeIfPresent(String.self, forKey: .intro)
        meta = try? c.decodeIfPresent(Meta.self, forKey: .meta)
        headline = try? c.decodeIfPresent(Headline.self, forKey: .headline)
        summary = (try? c.decodeIfPresent([String].self, forKey: .summary)) ?? []
        charts = (try? c.decodeIfPresent([OutlookChart].self, forKey: .charts)) ?? []
        lastYear = (try? c.decodeIfPresent([String].self, forKey: .lastYear)) ?? []
        sections = (try? c.decodeIfPresent([Section].self, forKey: .sections)) ?? []
        method = try? c.decodeIfPresent(String.self, forKey: .method)
        basins = (try? c.decodeIfPresent([BasinRow].self, forKey: .basins)) ?? []
        news = (try? c.decodeIfPresent([NewsItem].self, forKey: .news)) ?? []
        notification = try? c.decodeIfPresent(NotificationText.self, forKey: .notification)
        priceTable = try? c.decodeIfPresent(PriceGrid.self, forKey: .priceTable)
        details = try? c.decodeIfPresent(Details.self, forKey: .details)
        rankings = (try? c.decodeIfPresent([Ranking].self, forKey: .rankings)) ?? []
        look = try? c.decodeIfPresent(Look.self, forKey: .look)
        subpages = (try? c.decodeIfPresent([Screen].self, forKey: .subpages)) ?? []
        seaMap = try? c.decodeIfPresent(SeaMap.self, forKey: .seaMap)
        introTitle = try? c.decodeIfPresent(String.self, forKey: .introTitle)
        brief = try? c.decodeIfPresent(Brief.self, forKey: .brief)
        gen = try? c.decodeIfPresent(GenData.self, forKey: .gen)
        big = try? c.decodeIfPresent(BigData.self, forKey: .big)
        tileMeta = (try? c.decodeIfPresent([TileMeta?].self, forKey: .tileMeta)) ?? []

        let rawTiles = (try? c.decodeIfPresent([[FlexString]].self, forKey: .tiles)) ?? []
        tiles = rawTiles.map { Tile(label: $0[safe: 0], value: $0[safe: 1], sub: $0[safe: 2],
                                    value2: $0[safe: 3], sub2: $0[safe: 4]) }

        let rawDrivers = (try? c.decodeIfPresent([[FlexString]].self, forKey: .drivers)) ?? []
        drivers = rawDrivers.map { Driver(kind: $0[safe: 0], title: $0[safe: 1], text: $0[safe: 2]) }

        let rawLinks = (try? c.decodeIfPresent([[FlexString]].self, forKey: .links)) ?? []
        links = rawLinks.map { Link(title: $0[safe: 0], href: $0[safe: 1]) }
    }
}

/// A bar chart as described in the JSON: groups on one axis, one bar per series.
struct OutlookChart: Decodable, Hashable, Sendable {
    struct Series: Hashable, Sendable { let name: String; let hex: String }
    struct Group: Decodable, Hashable, Sendable {
        let label: String
        let vals: [Double?]
    }
    struct Point: Identifiable, Hashable, Sendable {
        let group: String
        let series: String
        let value: Double
        var id: String { group + "|" + series }
    }

    struct Period: Decodable, Hashable, Sendable {
        let label: String
        let groups: [Group]
    }

    var title: String
    let series: [Series]
    var groups: [Group]
    let note: String?
    let sqrt: Bool
    let dec: Int
    let periods: [Period]      // same chart over other periods (month, year to date...): a switch above the chart

    enum CodingKeys: String, CodingKey { case title, series, groups, note, sqrt, dec, periods }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        let raw = (try? c.decodeIfPresent([[FlexString]].self, forKey: .series)) ?? []
        series = raw.map { Series(name: $0[safe: 0], hex: $0[safe: 1]) }
        groups = (try? c.decodeIfPresent([Group].self, forKey: .groups)) ?? []
        note = try? c.decodeIfPresent(String.self, forKey: .note)
        sqrt = (try? c.decodeIfPresent(Bool.self, forKey: .sqrt)) ?? false
        dec = (try? c.decodeIfPresent(Int.self, forKey: .dec)) ?? 1
        periods = (try? c.decodeIfPresent([Period].self, forKey: .periods)) ?? []
    }

    var points: [Point] {
        groups.flatMap { g in
            g.vals.enumerated().compactMap { i, v in
                guard let v, i < series.count else { return nil }
                return Point(group: g.label, series: series[i].name, value: v)
            }
        }
    }
}
