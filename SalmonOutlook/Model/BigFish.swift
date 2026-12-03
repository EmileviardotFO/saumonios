import Foundation

/// World, Big fish page: the 'big' block of data/app/big6.json (data/big_fish_global.json, scripts/build_big_fish_global.py).
struct BigData: Decodable, Hashable, Sendable {
    /// Whole Atlantic salmon exported by size, measured by customs (Chile): kt product weight.
    struct Whole: Decodable, Hashable, Sendable {
        let fresh6: Double?; let frozen6: Double?; let fresh5: Double?; let frozen5: Double?
        enum CodingKeys: String, CodingKey { case fresh6 = "fresh_6", frozen6 = "frozen_6", fresh5 = "fresh_5", frozen5 = "frozen_5" }
    }

    struct Country: Decodable, Hashable, Sendable, Identifiable {
        let id: String
        let name: String
        let color: String
        let quality: String            // measured, estimated or rough
        let method: String
        let years6: [String: Double?]
        let years5: [String: Double?]
        let groups6: [GenData.QuarterGroup]
        let groups5: [GenData.QuarterGroup]
        let brief: [String]
        let briefBy: String?
        let briefDate: String?
        let whole: [String: Whole]?

        enum CodingKeys: String, CodingKey {
            case id, name, color, quality, method, years6, years5, groups6, groups5, brief, whole
            case briefBy = "brief_by", briefDate = "brief_date"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(String.self, forKey: .id)) ?? ""
            name = (try? c.decode(String.self, forKey: .name)) ?? id
            color = (try? c.decode(String.self, forKey: .color)) ?? "#888780"
            quality = (try? c.decode(String.self, forKey: .quality)) ?? "estimated"
            method = (try? c.decode(String.self, forKey: .method)) ?? ""
            years6 = (try? c.decode([String: Double?].self, forKey: .years6)) ?? [:]
            years5 = (try? c.decode([String: Double?].self, forKey: .years5)) ?? [:]
            groups6 = (try? c.decode([GenData.QuarterGroup].self, forKey: .groups6)) ?? []
            groups5 = (try? c.decode([GenData.QuarterGroup].self, forKey: .groups5)) ?? []
            brief = (try? c.decode([String].self, forKey: .brief)) ?? []
            briefBy = try? c.decodeIfPresent(String.self, forKey: .briefBy)
            briefDate = try? c.decodeIfPresent(String.self, forKey: .briefDate)
            whole = try? c.decodeIfPresent([String: Whole].self, forKey: .whole)
        }

        func year(_ y: String, six: Bool) -> Double? { (six ? years6[y] : years5[y]) ?? nil }
    }

    struct Total: Decodable, Hashable, Sendable {
        let six: [GenData.QuarterGroup]
        let five: [GenData.QuarterGroup]
    }

    let year: Int
    let note: String
    let insight: [String]
    let years: [String]
    let forecastYears: [String]
    let estimateYears: [String]
    let total: Total?
    let countries: [Country]

    enum CodingKeys: String, CodingKey {
        case year, note, insight, years, total, countries
        case forecastYears = "forecast_years", estimateYears = "estimate_years"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = (try? c.decode(Int.self, forKey: .year)) ?? 0
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        insight = (try? c.decode([String].self, forKey: .insight)) ?? []
        years = (try? c.decode([String].self, forKey: .years)) ?? []
        forecastYears = (try? c.decode([String].self, forKey: .forecastYears)) ?? []
        estimateYears = (try? c.decode([String].self, forKey: .estimateYears)) ?? []
        total = try? c.decodeIfPresent(Total.self, forKey: .total)
        countries = (try? c.decode([Country].self, forKey: .countries)) ?? []
    }
}
