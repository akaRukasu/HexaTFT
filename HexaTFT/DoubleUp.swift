import SwiftUI

struct DuoFeed: Codable {
    static let source = URL(string: "https://topmeta.gg/en/comps/double-up/")!
    let patch: String
    let date: Date
    let reference: ReferenceData
    let comps: [MetaComp]

    func supersedes(_ previous: DuoFeed?) -> Bool {
        guard let previous else { return true }
        let order = patch.compare(previous.patch, options: .numeric)
        return order == .orderedDescending || (order == .orderedSame && date > previous.date)
    }

    static func fetch() async throws -> DuoFeed {
        let data = try await DragonFeed.get(source, max: 8_000_000)
        return try await Task.detached(priority: .utility) {
            guard let html = String(data: data, encoding: .utf8), let feed = DuoFeed(html: html) else {
                throw DataIssue.invalid("Relevé Double Up illisible.")
            }
            return feed
        }.value
    }

    // TopMETA transmits dictionaries as arrays keyed by a schema index.
    private struct Table {
        let strings: [String]
        let schemas: [[String]]
        let values: [Any]

        init?(_ raw: Any?) {
            guard let data = raw as? [String: Any], let strings = data["c"] as? [String],
                  let schemas = data["k"] as? [[String]], let values = data["v"] as? [Any] else { return nil }
            self.strings = strings
            self.schemas = schemas
            self.values = values
        }

        func expand(_ value: Any, depth: Int = 0) -> Any {
            if depth > 12 { return NSNull() }
            if let text = value as? String, text.hasPrefix("~"),
               let i = Int(text.dropFirst(), radix: 36), strings.indices.contains(i) { return strings[i] }
            guard let array = value as? [Any] else { return value }
            if let tag = array.first as? String, tag.hasPrefix("~#"),
               let index = Int(tag.dropFirst(2), radix: 36), schemas.indices.contains(index) {
                var fields: [String: Any] = [:]
                for (field, entry) in zip(schemas[index], array.dropFirst()) {
                    fields[field] = expand(entry, depth: depth + 1)
                }
                return fields
            }
            return array.map { expand($0, depth: depth + 1) }
        }

        var rows: [[String: Any]] { values.compactMap { expand($0) as? [String: Any] } }
    }

    init?(html: String) {
        let page = OPGGPublicPage(html)
        guard let root = page.payload(containing: ["initialComps", "queue", "patch"]),
              root["queue"] as? Int == 1160, root["scope"] as? String == "ALL",
              let patch = root["patch"] as? String,
              patch.range(of: #"^\d{1,2}\.\d{1,2}[a-z]?$"#, options: .regularExpression) != nil,
              let set = patch.split(separator: ".").first.map(String.init),
              let table = Table(page.resolve(root["initialComps"])),
              let items = Table(page.resolve(root["initialItems"])) else { return nil }
        var names: [Int: String] = [:]
        for item in items.rows {
            if let id = item["id"] as? Int { names[id] = item["name"] as? String }
        }
        var roster = DuoRoster(set: set, names: names)
        var accepted: [MetaComp] = []
        var dates: [Date] = []
        for row in table.rows {
            guard row["queue"] as? Int == 1160, let scope = row["patch_scope"] as? [String: Any],
                  scope["patch"] as? String == patch, scope["pure"] as? Bool == true,
                  let board = row["final_board"] as? [[String: Any]], !board.isEmpty,
                  board.allSatisfy({ unit in
                      guard let champ = unit["champion"] as? [String: Any], let path = champ["icon_path"] as? String else { return false }
                      return path.contains("/set" + set + "/")
                  }),
                  let stamp = row["scope_built_at"] as? String,
                  let built = OPGGTracker.timestampDate(stamp), built <= Date.now.addingTimeInterval(300),
                  let comp = roster.parse(row, patch: patch) else { continue }
            accepted.append(comp)
            dates.append(built)
        }
        guard let date = dates.max(), Set(accepted.map(\.id)).count == accepted.count else { return nil }
        self.date = date
        self.patch = patch
        self.comps = accepted
        self.reference = ReferenceData(version: patch + ".duo", source: Self.source.absoluteString,
            retrievedAt: date.ISO8601Format(), entries: roster.entries.values.sorted { $0.id < $1.id })
    }
}

private struct DuoRoster {
    let set: String
    let names: [Int: String]
    var entries: [String: ReferenceEntry] = [:]

    mutating func parse(_ row: [String: Any], patch: String) -> MetaComp? {
        guard let slug = row["slug"] as? String, !slug.isEmpty,
              let board = row["final_board"] as? [[String: Any]], (1...28).contains(board.count),
              let count = row["games"] as? Int, count > 0,
              let mean = row["avg_placement"] as? Double, (1...8).contains(mean),
              let win = row["win_rate"] as? Double, let top = row["top4_rate"] as? Double,
              (0...100).contains(top), (0...top).contains(win) else { return nil }
        var units: [MetaUnit] = []
        var positions: [MetaPosition] = []
        var carries: [String] = []
        var secondary: String?
        var tank: String?
        var tankItems = 0
        for unit in board {
            guard let champion = unit["champion"] as? [String: Any], let key = champion["slug"] as? String,
                  let name = champion["name"] as? String, let price = champion["cost"] as? Int,
                  let image = champion["icon_path"] as? String, image.hasPrefix("https://cdn.topmeta.gg/"),
                  let cell = unit["hex"] as? Int, (0..<28).contains(cell) else { return nil }
            let front = cell < 14
            let unlock = (champion["unlock_condition"] as? String).map { [$0] }
            entries["champion:" + key] = ReferenceEntry(id: "champion:" + key, name: name, kind: "champion",
                set: set, cost: price, description: "", imageURL: image, balance: ["range": front ? 1 : 4], unlock: unlock)
            var equipped: [String] = []
            for item in unit["items"] as? [[String: Any]] ?? [] {
                guard let id = item["id"] as? Int, let icon = item["image"] as? String,
                      icon.hasPrefix("https://cdn.topmeta.gg/"), let label = item["name"] as? String ?? names[id] else { return nil }
                let itemKey = String(id)
                entries["item:" + itemKey] = ReferenceEntry(id: "item:" + itemKey, name: label,
                    kind: "item", set: set, cost: 0, description: "", imageURL: icon)
                equipped.append(itemKey)
            }
            if unit["is_carry"] as? Bool == true { carries.append(key) }
            else if unit["is_co_carry"] as? Bool == true { secondary = key }
            else if front && equipped.count > tankItems { tank = key; tankItems = equipped.count }
            units.append(MetaUnit(name: key, items: equipped, star_level: unit["is_three_star"] as? Bool == true ? 3 : nil))
            positions.append(MetaPosition(board_position: cell, unit_api_name: key))
        }
        guard let primary = carries.first, Set(units.map(\.name)).count == units.count,
              Set(positions.map(\.board_position)).count == units.count else { return nil }
        if let secondary { carries.append(secondary) }
        let title = carries.compactMap { entries["champion:" + $0]?.name }.joined(separator: " · ")
        let style = row["leveling_tag"] as? String ?? ""
        let level = style.split(separator: " ").last.flatMap { Int($0) }
        let type = level.map { (style.hasPrefix("Roll") ? "roll_" : "fast_") + String($0) }
        let tier = ["S": 1, "A": 2, "B": 3, "C": 4, "D": 5][row["tier"] as? String ?? ""] ?? 0
        let stats = MetaStats(avg_placement: mean, nb_games: count, pick_rate: row["pick_rate"] as? Double ?? 0,
                              top_1_percent: win / 100, top_4_percent: top / 100, tier: tier)
        let plan = PublishedMetaPlan(name: title, difficulty: nil, targetLevel: level, requirements: [],
                                     primaryUnit: primary, frontline: tank, smallSample: count < 100)
        return MetaComp(comp_id: slug, slug: slug, stats: stats, units: units, units_positions: positions,
            carry_units: carries, traits: nil, strategy: MetaStrategy(type: type, level_stage: nil), variations: nil,
            augments: nil, carry_item_holders: nil, units_stats: nil, carousel_priority: nil, play_conditions: nil,
            display_patch: patch, rank: nil, region: "global", sourceURL: DuoFeed.source, publishedPlan: plan)
    }
}


let duoTint = Color(red: 0.79, green: 0.68, blue: 1)

struct DuoShelf: View {
    @EnvironmentObject private var meta: MetaStore
    @State private var sort: MetaSort = .top4
    let query: String

    private func ranked(_ feed: DuoFeed) -> [MetaComp] {
        let filtered = feed.comps.filter { comp in
            query.isEmpty || comp.title(feed.reference).localizedStandardContains(query) ||
            comp.style.localizedStandardContains(query) ||
            comp.units.contains { feed.reference.champion(key: $0.name)?.name.localizedStandardContains(query) == true }
        }
        return sort.guides(filtered) { comp in
            guard let stats = comp.stats else { return -.infinity }
            return sort.score(average: stats.avg_placement, top4: stats.top_4_percent, top1: stats.top_1_percent)
        }
    }

    var body: some View {
        if let feed = meta.doubleUp {
            let rows = ranked(feed)
            if let error = meta.duoError {
                Label(error, systemImage: "wifi.exclamationmark").font(.caption).foregroundStyle(.orange)
            }
            if let patch = meta.detectedPatch, patch != feed.patch {
                Label("Classé \(patch) · le relevé Double Up porte sur le patch \(feed.patch).", systemImage: "clock")
                    .font(.caption).foregroundStyle(.orange)
            } else if Date.now.timeIntervalSince(feed.date) > 86400 {
                Label("Relevé Double Up de plus de 24 h", systemImage: "clock").font(.caption).foregroundStyle(.orange)
            }
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(rows.count) compositions").font(.headline)
                    Text("Double Up · toutes régions").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Picker("Trier", selection: $sort) {
                        Text("Top 4").tag(MetaSort.top4)
                        Text("Victoire").tag(MetaSort.top1)
                        Text("Moyenne").tag(MetaSort.average)
                    }
                } label: { Label(sort == .top1 ? "Victoire" : sort.rawValue, systemImage: "arrow.up.arrow.down").font(.subheadline.bold()) }
                    .tint(duoTint)
            }
            if rows.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, comp in
                NavigationLink { DuoDetail(comp: comp, feed: feed) } label: {
                    RankedLineup(comp: comp, reference: feed.reference, rank: index + 1)
                }.buttonStyle(.plain).accessibilityIdentifier("duo-lineup-" + comp.comp_id)
                if index == 0 {
                    Label("Ouvre une compo pour comparer vos deux équipes et repérer les champions en commun.", systemImage: "person.2.fill")
                        .font(.subheadline).foregroundStyle(duoTint)
                    Text("Statistiques individuelles sur 8 joueurs · vérification automatique toutes les 5 min dans l’app.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } else if meta.duoLoading { ProgressView("Récupération des équipes Double Up…") }
        else {
            ContentUnavailableView("Double Up indisponible", systemImage: "person.2",
                                   description: Text("TopMETA n’a pas fourni de relevé exploitable."))
            Button("Réessayer") { Task { await meta.refreshDuo(force: true) } }
        }
    }
}

struct DuoDetail: View {
    @EnvironmentObject private var store: Store
    let comp: MetaComp
    let feed: DuoFeed
    @State private var stage = Stage.opening
    @State private var partner: MetaComp?
    @State private var comparing = false
    @State private var search = ""

    private func shared(_ other: MetaComp) -> [String] {
        let keys = Set(other.units.map(\.name))
        return comp.units.map(\.name).filter { keys.contains($0) }
    }
    private var candidates: [MetaComp] {
        feed.comps.filter { other in
            other.id != comp.id && (search.isEmpty || other.title(feed.reference).localizedStandardContains(search) ||
                other.units.contains { feed.reference.champion(key: $0.name)?.name.localizedStandardContains(search) == true })
        }.sorted { (shared($0).count, $0.id) < (shared($1).count, $1.id) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Text("TOPMETA   /   \(feed.patch)   /   \(comp.style.uppercased())").font(.caption.bold()).tracking(1).foregroundStyle(duoTint)
                Text(comp.title(feed.reference)).font(.title.bold())
                if let stats = comp.stats { LineupMetrics(stats: stats, duo: true) }
                HStack {
                    Button { store.pinMeta(comp, reference: feed.reference) } label: {
                        Label(store.state.pinnedID == comp.id ? "Épinglée" : "Suivre dans Partie", systemImage: "pin.fill")
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }.buttonStyle(.borderedProminent).tint(duoTint).foregroundStyle(hexaNavy).accessibilityIdentifier("duo-pin")
                    Button { comparing = true } label: {
                        Label("Binôme", systemImage: "person.2.fill").frame(minHeight: 34)
                    }.buttonStyle(.bordered).tint(duoTint).accessibilityIdentifier("duo-compare")
                }.font(.subheadline.bold())
                if let partner {
                    let overlap = shared(partner)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Binôme · " + partner.title(feed.reference)).font(.headline)
                        MetaRoster(keys: partner.units.map(\.name), reference: feed.reference)
                        if overlap.isEmpty {
                            Label("Aucun champion en commun", systemImage: "checkmark.circle.fill").foregroundStyle(.mint)
                        } else {
                            let names = overlap.compactMap { feed.reference.champion(key: $0)?.name }
                            Label("En commun · " + names.joined(separator: ", "), systemImage: "arrow.left.arrow.right").foregroundStyle(hexaGold)
                            Text("Décidez qui garde les copies avant de viser trois étoiles.").font(.caption)
                        }
                    }.font(.subheadline).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(duoTint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityElement(children: .combine).accessibilityIdentifier("duo-comparison")
                }
                VisualCompositionGuide(comp: comp, stage: $stage)
                EquipmentRoster(comp: comp)
                Link("Consulter le relevé Double Up sur TopMETA", destination: DuoFeed.source)
            }.padding()
        }.background(hexaNavy).navigationTitle("Double Up").navigationBarTitleDisplayMode(.inline)
        .environment(\.guideReference, feed.reference)
        .sheet(isPresented: $comparing) {
            NavigationStack {
                List(candidates) { other in
                    Button { partner = other; comparing = false; search = "" } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(other.title(feed.reference)).font(.headline).foregroundStyle(.white)
                            MetaRoster(keys: other.units.map(\.name), reference: feed.reference)
                            Text("\(shared(other).count) en commun · " + other.style).font(.caption).foregroundStyle(duoTint)
                        }
                    }.accessibilityIdentifier("partner-" + other.comp_id)
                }.navigationTitle("Compo du binôme").navigationBarTitleDisplayMode(.inline)
                    .searchable(text: $search, prompt: "Champion ou composition")
                    .toolbar { Button("Fermer") { comparing = false } }
            }
        }
    }
}
