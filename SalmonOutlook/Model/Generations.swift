import Foundation

/// Norway, Generations page: the 'gen' block of data/app/no_gen.json (written by scripts/app_generations.py).
struct GenData: Decodable, Hashable, Sendable {
    struct Insight: Decodable, Hashable, Sendable { let title: String; let points: [String] }

    struct QuarterGroup: Decodable, Hashable, Sendable {
        let label: String
        let vals: [Double?]          // 3 years earlier, 2 years, 1 year, this year
        let years: [Int]
        let forecast: Bool
    }
    struct Quarters: Decodable, Hashable, Sendable { let title: String; let note: String; let groups: [QuarterGroup] }

    struct Miss: Decodable, Hashable, Sendable { let title: String; let text: String }

    struct GradeRow: Decodable, Hashable, Sendable {
        let year: Int; let vol: Double; let prodKt: Double; let prodPct: Double
        enum CodingKeys: String, CodingKey { case year, vol, prodKt = "prod_kt", prodPct = "prod_pct" }
    }
    struct Grades: Decodable, Hashable, Sendable { let span: String; let rows: [GradeRow]; let note: String; let source: String }

    struct Smolt: Decodable, Hashable, Sendable {
        let year: Int; let toMonth: Double; let fullYear: Double?; let w: Double?; let share1kg: Double?
        enum CodingKeys: String, CodingKey { case year, toMonth = "to_month", fullYear = "full_year", w, share1kg }
    }

    struct MonthPair: Decodable, Hashable, Sendable { let label: String; let cur: Double?; let ly: Double? }

    struct Series: Decodable, Hashable, Sendable { let name: String; let vals: [Double?] }
    struct GrowthSet: Decodable, Hashable, Sendable { let title: String; let series: [Series] }
    struct Growth: Decodable, Hashable, Sendable { let labels: [String]; let harvest: GrowthSet; let growing: GrowthSet }

    struct ZoneMap: Decodable, Hashable, Sendable {
        let box: [Double]
        let names: [String: String]
        let zones: [String: [[Double]]]
    }

    /// One zone, or all Norway (po 0). Pairs are [this year, a year earlier].
    struct Zone: Decodable, Hashable, Sendable, Identifiable {
        struct Period: Decodable, Hashable, Sendable {
            let tgc: [Double?]; let temp: [Double?]; let mort: [Double?]; let hage: [Double?]
        }
        let po: Int
        let name: String
        let fish: [Double?]; let w: [Double?]; let s5: [Double?]; let s6kt: [Double?]
        let recent: Period
        let ytd: Period
        var id: Int { po }
    }

    /// Farmers: expected harvest of the next two months and its size mix (site model, big_fish.json).
    struct Farmer: Decodable, Hashable, Sendable {
        let co: String
        let harvestT: Double?; let t5: Double?; let t6: Double?; let s5: Double?
        let sites: Int?; let age: Double?; let cycle: Double?; let due: Int?; let mtb: Double?; let pd: Int?; let ila: Int?
        enum CodingKeys: String, CodingKey { case co, harvestT = "harvest_t", t5, t6, s5, sites, age, cycle, due, mtb, pd, ila }
    }
    struct FarmerTotals: Decodable, Hashable, Sendable {
        let harvestT: Double?; let t5: Double?; let t6: Double?; let lyT5: Double?; let lyT6: Double?
        enum CodingKeys: String, CodingKey { case harvestT = "harvest_t", t5, t6, lyT5 = "ly_t5", lyT6 = "ly_t6" }
    }
    struct Farmers: Decodable, Hashable, Sendable {
        let span: String; let byZone: [String: [Farmer]]; let norway: FarmerTotals?; let note: String
        enum CodingKeys: String, CodingKey { case span, byZone = "by_zone", norway, note }
    }

    struct Factor: Decodable, Hashable, Sendable { let dir: String; let label: String; let value: String; let why: String }

    let register: String?
    let old: Int
    let new: Int
    let spanRecent: String
    let insight: Insight
    let six: Quarters?
    let five: Quarters?
    let reliability: String
    let misses: [Miss]
    let whatIs6kg: String
    let grades: Grades?
    let smolt: [Smolt]
    let tgc: [MonthPair]
    let growth: Growth?
    let map: ZoneMap?
    let zones: [Zone]
    let factors: [Factor]
    let farmers: Farmers?

    enum CodingKeys: String, CodingKey {
        case register, old, new, insight, six, five, reliability, misses, grades, smolt, tgc, growth, map, zones, factors, farmers
        case spanRecent = "span_recent", whatIs6kg = "what_is_6kg"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        register = try? c.decodeIfPresent(String.self, forKey: .register)
        old = (try? c.decode(Int.self, forKey: .old)) ?? 0
        new = (try? c.decode(Int.self, forKey: .new)) ?? 0
        spanRecent = (try? c.decode(String.self, forKey: .spanRecent)) ?? "Last 3 months"
        insight = (try? c.decode(Insight.self, forKey: .insight)) ?? Insight(title: "Where things stand", points: [])
        six = try? c.decodeIfPresent(Quarters.self, forKey: .six)
        five = try? c.decodeIfPresent(Quarters.self, forKey: .five)
        reliability = (try? c.decode(String.self, forKey: .reliability)) ?? ""
        misses = (try? c.decode([Miss].self, forKey: .misses)) ?? []
        whatIs6kg = (try? c.decode(String.self, forKey: .whatIs6kg)) ?? ""
        grades = try? c.decodeIfPresent(Grades.self, forKey: .grades)
        smolt = (try? c.decode([Smolt].self, forKey: .smolt)) ?? []
        tgc = (try? c.decode([MonthPair].self, forKey: .tgc)) ?? []
        growth = try? c.decodeIfPresent(Growth.self, forKey: .growth)
        map = try? c.decodeIfPresent(ZoneMap.self, forKey: .map)
        zones = (try? c.decode([Zone].self, forKey: .zones)) ?? []
        factors = (try? c.decode([Factor].self, forKey: .factors)) ?? []
        farmers = try? c.decodeIfPresent(Farmers.self, forKey: .farmers)
    }
}
