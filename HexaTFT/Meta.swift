import Foundation
import Combine

struct MetaUnit: Codable, Identifiable {
    let name: String
    let items: [String]?
    let star_level: Double?
    var id: String { name }
}
struct MetaPosition: Codable { let board_position: Int; let unit_api_name: String }
struct MetaStats: Codable {
    let avg_placement: Double
    let nb_games: Int
    let pick_rate: Double
    let top_1_percent: Double
    let top_4_percent: Double
    let tier: Int
}
struct MetaVariant: Codable {
    let units: [MetaUnit]
    let units_positions: [MetaPosition]?
    let nb_boards: Int?
    let avg_placement: Double?
}
struct MetaVariations: Codable {
    let early: [MetaVariant]?
    let flex_options: [MetaVariant]?
    let levels: [String: [MetaVariant]]?
    let stages: [String: [MetaVariant]]?
}
struct MetaStrategy: Codable {
    let type: String?
    let level_stage: [String: String]?
}
struct MetaHolder: Codable {
    struct Holder: Codable { let early_game_carry_api_name: String }
    let end_game_carry_api_name: String
    let stats: [Holder]
}
struct MetaUnitStats: Codable {
    struct Trio: Codable {
        let item_api_names: [String]
        let nb_boards: Int?
        let avg_placement: Double?
        let pick_rate: Double?
    }
    let name: String
    let item_trios: [Trio]?
}
struct MetaTrait: Codable { let trait_api_name: String }
struct MetaCondition: Codable {
    let name: String
    let type: String
    let avg_placement: Double?
    let avg_placement_without: Double?
    let unit_star_level: Int?
    let trait_min_count: Int?
}
struct AuthoredGuide: Codable {
    let title: String
    let stages: [String: String]
    let conditions: String
    let pivot: String
    let positioning: String
    let itemPlans: [String: String]
    var traitThresholds: [Int]? = nil
}
struct PublishedMetaPlan: Codable {
    let name: String
    let difficulty: Int?
    let targetLevel: Int?
    let requirements: [String]
    let primaryUnit: String?
    let frontline: String?
    let smallSample: Bool
    var flexUnits: [String]? = nil
}
struct MetaComp: Codable, Identifiable {
    let comp_id: String
    let slug: String
    let stats: MetaStats?
    let units: [MetaUnit]
    let units_positions: [MetaPosition]?
    let carry_units: [String]?
    let traits: [MetaTrait]?
    let strategy: MetaStrategy?
    let variations: MetaVariations?
    let augments: [String]?
    let carry_item_holders: [MetaHolder]?
    let units_stats: [MetaUnitStats]?
    let carousel_priority: [String]?
    let play_conditions: [MetaCondition]?
    let display_patch: String?
    let rank: String?
    let region: String?
    let sourceURL: URL?
    var authored: AuthoredGuide? = nil
    var publishedPlan: PublishedMetaPlan? = nil
    var isDuo: Bool { sourceURL?.host == "topmeta.gg" }
    var id: String { (isDuo ? "duo:" : publishedPlan != nil ? "opgg:" : authored == nil ? "blitz:" : "hexa:") + comp_id }
    var tier: String { stats.flatMap { [1:"S",2:"A",3:"B",4:"C",5:"D"][$0.tier] } ?? "—" }
    var style: String {
        switch strategy?.type {
        case "fast_8": return "Fast 8"
        case "fast_9": return "Fast 9"
        case "fast_10": return "Fast 10"
        case "standard": return "Standard"
        case "slow_roll_5", "roll_5": return "Reroll niveau 5"
        case "slow_roll_6", "roll_6": return "Reroll niveau 6"
        case "slow_roll_7", "roll_7": return "Reroll niveau 7"
        default: return (strategy?.type ?? "Flexible").replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
    func economy(at stage: Stage) -> String {
        if let plan = authored?.stages[stage.rawValue] { return plan }
        let type = strategy?.type ?? "standard"
        let reroll = type.hasPrefix("roll_") || type.hasPrefix("slow_roll_")
        if reroll {
            let target = type.last.map(String.init) ?? "6"
            switch stage {
            case .opening: return "Garde les copies de tes unités clés. Vise progressivement 10 puis 20 PO ; évite les relances dispersées."
            case .early: return "Construis ton économie vers 30 à 50 PO. Garde tes porteurs temporaires et prépare le niveau " + target + "."
            case .mid: return "Au niveau " + target + ", conserve si possible 50 PO et relance l’excédent pour les unités à trois étoiles. Stabilise plus tôt si tu perds trop de PV."
            case .transition: return "Vérifie tes copies et la concurrence. Continue les relances au niveau " + target + " tant que les améliorations clés restent atteignables."
            case .late: return "Après les trois étoiles prioritaires, investis dans les niveaux et ajoute les unités de soutien du plateau final."
            case .end: return "Dépense ta réserve pour les dernières améliorations et adapte le placement à l’adversaire que tu risques de rencontrer."
            }
        }
        switch stage {
        case .opening: return "Repère habituel : niveau 4 au 2-1 si ton ouverture le justifie. Joue tes meilleures unités deux étoiles et construis les premiers paliers d’intérêts."
        case .early: return "Repère habituel : niveau 5 vers le 2-5. Développe l’économie sans multiplier les relances et garde une première ligne solide."
        case .mid: return "Repère habituel : niveau 6 au 3-2. Vise 50 PO quand ton plateau le permet ; dépense pour stabiliser si tes PV chutent."
        case .transition: return type == "fast_9" || type == "fast_10" ? "Prépare le niveau 8 avec un plateau stable et conserve l’économie pour le niveau 9. Une montée rapide dépend de tes PV et de ton or." : "Prépare le niveau 8 vers 4-1 ou 4-2, puis cherche les carries et tanks deux étoiles du plateau cible."
        case .late: return "Stabilise les unités clés avant d’investir au niveau supérieur. Consulte les variantes 8 et 9 pour choisir les soutiens disponibles."
        case .end: return "Utilise l’or restant pour les dernières améliorations. Revois le côté de ton carry, les menaces adverses et la protection de ta première ligne."
        }
    }
    var url: URL { URL(string: "https://blitz.gg/tft/comps/" + slug)! }
    func title(_ reference: ReferenceData?) -> String {
        if let publishedPlan { return publishedPlan.name }
        if let title = authored?.title { return title }
        let carries = (carry_units ?? []).prefix(2).map { key in reference?.entries.first { $0.id == "champion:" + key }?.name ?? key }
        return carries.isEmpty ? slug.replacingOccurrences(of: "-", with: " ").capitalized : carries.joined(separator: " · ")
    }
    func variants(for stage: Stage) -> [MetaVariant] {
        let key = String(stage.rawValue.prefix(1))
        if let matches = variations?.stages?[key], !matches.isEmpty { return Array(matches.prefix(3)) }
        if stage == .opening || stage == .early { return Array((variations?.early ?? []).prefix(3)) }
        return []
    }
}
struct MetaPack: Codable {
    let data: [MetaComp]
    var retrievedAt: String?
    var set: String?
    var patch: String?
    static func decode(_ data: Data) throws -> MetaPack {
        guard data.count <= 20_000_000 else { throw DataIssue.invalid("Réponse trop volumineuse.") }
        let pack = try JSONDecoder().decode(Self.self, from: data)
        guard !pack.data.isEmpty, Set(pack.data.map(\.id)).count == pack.data.count,
              pack.data.allSatisfy({ comp in
                  guard let stats = comp.stats, comp.authored == nil else { return false }
                  return (1...8).contains(stats.avg_placement) && (0...1).contains(stats.top_4_percent) &&
                  comp.slug.range(of: #"^[a-z0-9-]+$"#, options: .regularExpression) != nil &&
                  !comp.units.isEmpty && Set(comp.units.map(\.name)).count == comp.units.count &&
                  (comp.units_positions ?? []).allSatisfy { (0..<28).contains($0.board_position) }
              }) else { throw DataIssue.invalid("Les compositions reçues sont incomplètes.") }
        return pack
    }
}
@MainActor final class MetaStore: ObservableObject {
    struct RefreshServices {
        var latestOfficialPatch: () async -> String? = { nil }
        static var production: Self {
            var services = Self()
            services.latestOfficialPatch = {
                #if DEBUG
                if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1" { return nil }
                #endif
                let news = await RiotNewsStore.fetch("game-updates")
                return news?.articles.compactMap(\.patchNumber).max { $0.compare($1, options: .numeric) == .orderedAscending }
            }
            return services
        }
        var liveEUW: () async throws -> String = {
            #if DEBUG
            if let build = ProcessInfo.processInfo.environment["HEXA_EUW_BUILD_FIXTURE"] { return build }
            #endif
            return try await DragonFeed.liveEUW()
        }
        var reference: (String) async throws -> ReferenceData = { branch in
            #if DEBUG
            if ProcessInfo.processInfo.environment["HEXA_EUW_BUILD_FIXTURE"] != nil { throw DataIssue.invalid("Référentiel en publication") }
            #endif
            let revision = try await DragonFeed.build(at: branch)
            return try await DragonFeed.reference(branch: branch, revision: revision, set: nil)
        }
        var doubleUp: () async throws -> DuoFeed = { try await DuoFeed.fetch() }
        var publicMeta: (OPGGMetaSnapshot.Audience) async -> OPGGMetaSnapshot.Page? = { await OPGGMetaSnapshot.fetch(audience: $0) }
    }
    private let refreshServices: RefreshServices
    @Published private(set) var live: PatchSnapshot?
    @Published private(set) var archives: [PatchSnapshot] = []
    @Published private(set) var selection = PatchSelection()
    @Published private(set) var refreshing = false
    @Published private(set) var message: String?
    @Published private(set) var archiveMessage: String?
    @Published private(set) var experimental: ReferenceData?
    @Published private(set) var experimentalHistory: [ReferenceData] = []
    @Published private(set) var pbeCheckedAt: Date?
    @Published private(set) var pbeMessage: String?
    private var pbeBusy = false
    private var lastPBEAttempt: Date?
    @Published private(set) var euwVersion: String?
    private let feedURL: URL?
    @Published private(set) var partnerGuides: ExperimentalGuides? {
        didSet { checkedPBEVersion = nil }
    }
    @Published private var partnerRadar: MetaRadarSnapshot?
    @Published private(set) var publicMeta: OPGGMetaSnapshot?
    @Published private(set) var publicMetaCheckedAt: Date?
    @Published private(set) var publicMetaError: String?
    @Published private(set) var publicMetaAudience = OPGGMetaSnapshot.Audience.global
    @Published private(set) var loadingRadarPage = false
    @Published private(set) var radarPageError: String?
    private var loadedRadarCursors: Set<String> = []
    let context: UltimateContext?
    private let directory: URL
    @Published private(set) var doubleUp: DuoFeed?
    @Published private(set) var duoLoading = false
    @Published private(set) var duoError: String?
    private var duoAttempt: Date?
    @Published private(set) var officialPatch: String?
    private var officialChecked: Date?
    private var lastAttempt: Date?
    private var lastReferenceAttempt: (branch: String, date: Date)?

    init(directory: URL? = nil, refreshServices: RefreshServices = .production) {
        self.refreshServices = refreshServices
        self.directory = directory ?? URL.applicationSupportDirectory.appendingPathComponent("HexaTFT")
        experimental = Self.bundle("pbe-reference")
        context = Self.bundle("ultimate-context")
        let livePack: MetaPack? = Self.bundle("live-meta")
        if let livePack {
            live = PatchSnapshot(pack: livePack, reference: Self.bundle("live-reference"), provider: "Riot · CommunityDragon")
        }
        feedURL = DragonFeed.bundledEndpoint("HexaMetaService")
        doubleUp = read("duo-feed.json")
        if directory == nil, let html: String = Self.bundle("double-up"), let bundled = DuoFeed(html: html),
           bundled.supersedes(doubleUp) { doubleUp = bundled }
        officialPatch = read("tft-official-patch.json")
        publicMeta = read("opgg-meta.json")
        if let audience: OPGGMetaSnapshot.Audience = read("opgg-meta-audience.json") { publicMetaAudience = audience }
        #if DEBUG
        if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1" { publicMeta = nil }
        #endif
        if feedURL != nil {
            partnerGuides = read("partner-pbe.json")
            partnerRadar = read("partner-radar.json")
        }
        if let legacy = Self.loadBundledSnapshot(packName: "meta", referenceName: "reference") {
            archives = [legacy]
        }
        if let previous: MetaPack = read("meta-cache.json"), let legacy = archives.first,
           previous.patch == legacy.pack.patch && previous.set == legacy.pack.set {
            archives = [PatchSnapshot(pack: previous, reference: legacy.reference)]
        }
        if let saved: [PatchSnapshot] = read("patch-archives.json") {
            let bundled = archives
            archives = saved + bundled.filter { snapshot in !saved.contains(where: { $0.id == snapshot.id }) }
        }
        if let saved: PatchSnapshot = read("patch-live.json") {
            if live == nil || (saved.pack.retrievedAt ?? "") >= (live?.pack.retrievedAt ?? "") {
                if let bundled = live, bundled.id != saved.id, !archives.contains(where: { $0.id == bundled.id }) { archives.insert(bundled, at: 0) }
                live = saved
            } else if saved.id != live?.id, !archives.contains(where: { $0.id == saved.id }) {
                archives.insert(saved, at: 0)
            }
        }
        if let saved: ReferenceData = read("patch-pbe.json"),
           (experimental?.retrievedAt ?? "") <= saved.retrievedAt { experimental = saved }
        experimentalHistory = read("patch-pbe-history.json") ?? []
        if let previous: ReferenceData = read("patch-pbe-previous.json"),
           !experimentalHistory.contains(where: { $0.version == previous.version }) {
            experimentalHistory.append(previous)
        }
        if let saved: PatchSelection = read("patch-selection.json") { selection = saved }
        if directory == nil && ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] != "1" {
            loadLaunchPublication()
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1" {
            live = livePack.map { PatchSnapshot(pack:$0,reference:Self.bundle("live-reference"),provider:"Riot · CommunityDragon") }
            archives = Self.loadBundledSnapshot(packName:"meta",referenceName:"reference").map { [$0] } ?? []
            experimental = Self.bundle("pbe-reference")
            experimentalHistory = []
            selection = PatchSelection(); officialPatch = nil; publicMeta = nil; publicMetaAudience = .global
            if ProcessInfo.processInfo.environment["HEXA_LAUNCH_PUBLICATION"] == "1" { loadLaunchPublication() }
        }
        #endif
    }

    private struct LaunchPublication: Decodable {
        let patch: String
        let build: String
        let page: String
    }
    private func loadLaunchPublication() {
        guard let seed: LaunchPublication = Self.bundle("launch-meta"),
              live?.pack.patch.map({ $0.compare(seed.patch, options: .numeric) != .orderedDescending }) != false,
              officialPatch.map({ $0.compare(seed.patch, options: .numeric) != .orderedDescending }) != false,
              let page = OPGGMetaSnapshot.Page(seed.page),
              let ref = page.reference(branch: seed.build, patch: seed.patch, officialPatch: seed.patch),
              let stats = page.snapshot(reference: ref, branch: seed.build, patch: seed.patch) else { return }
        if live?.pack.patch == seed.patch, let existing = publicMeta, existing.pack.patch == seed.patch,
           existing.build == live?.reference?.version.split(separator: ".").prefix(2).joined(separator: "."),
           existing.publishedAt >= stats.publishedAt || publicMetaAudience != .global { return }
        if let current = live, !archives.contains(where: { $0.id == current.id }) { archives.insert(current, at: 0) }
        live = PatchSnapshot(pack: MetaPack(data: [], retrievedAt: ref.retrievedAt, set: stats.pack.set, patch: seed.patch),
                             reference: ref, provider: "OP.GG")
        publicMeta = stats
        publicMetaAudience = .global
    }

    var archive: PatchSnapshot? {
        archives.first { $0.id == selection.archiveID } ??
            archives.first { !$0.pack.data.isEmpty } ??
            archives.first { $0.pack.patch == "18.6" && $0.reference?.version.hasPrefix("16.22.") == true } ?? archives.first
    }
    var pack: MetaPack? {
        switch selection.channel {
        case .live: return live?.pack
        case .pbe: return nil
        case .archives: return archive?.pack
        }
    }
    var reference: ReferenceData? {
        switch selection.channel {
        case .live: return live?.reference
        case .pbe: return experimental
        case .archives: return archive?.reference
        }
    }
    var sourceName: String {
        switch selection.channel {
        case .live: return live?.sourceName ?? "Riot"
        case .archives: return archive?.sourceName ?? "Archive"
        case .pbe: return activePBECatalogue?.provider ?? "CommunityDragon"
        }
    }
    var currentPartnerRadar: MetaRadarSnapshot? {
        guard let partnerRadar, partnerRadar.isValid(for: live?.reference, patch: live?.pack.patch) else { return nil }
        return partnerRadar
    }
    var radar: MetaRadarSnapshot { currentPartnerRadar ?? .editorial }
    func catalogue(for radar: MetaRadarSnapshot) -> PatchSnapshot? {
        ([live].compactMap { $0 } + archives).first {
            $0.pack.patch == radar.patch && $0.pack.set == radar.set && radar.matches($0.reference)
        }
    }
    func nativeGuide(for entry: MetaObservation, in radar: MetaRadarSnapshot,
                     catalogue: PatchSnapshot?) -> MetaComp? {
        guard let id = entry.relatedGuide, let reference = catalogue?.reference, radar.matches(reference) else { return nil }
        if entry.guideID != nil, let guide = catalogue?.pack.data.first(where: { $0.comp_id == id }),
           !guide.finalBoard.positions.isEmpty, Set(entry.champions).isSubset(of: guide.finalBoard.keys) {
            return guide
        }
        guard radar.patch == "18.6", reference.version.hasPrefix("16.22.") else { return nil }
        return LiveGuideCatalogue.guides.first { $0.comp_id == id && LiveGuideCatalogue.isCompatible($0, with: reference) }
    }
    var activePartnerGuides: ExperimentalGuides? {
        guard partnerGuides?.revision == experimental?.version,
              partnerGuides?.set == experimental?.entries.first?.set else { return nil }
        return partnerGuides
    }
    private var checkedPBEVersion: String?
    private var checkedPBECatalogue: PatchSnapshot?
    private var activePBECatalogue: PatchSnapshot? {
        guard let experimental, let guides = activePartnerGuides else { return nil }
        if checkedPBEVersion != experimental.version {
            checkedPBECatalogue = guides.validatedCatalogue(for: experimental)
            checkedPBEVersion = experimental.version
        }
        return checkedPBECatalogue
    }
    private var pbeCatalogueVersion: String?
    private var pbeCatalogue: [MetaComp] = []
    // News articles can lag the live publisher. Only a newer official patch
    // invalidates a verified publication, never an older article.
    private func supersededByRiot(_ patch: String?) -> Bool {
        guard let officialPatch else { return false }
        guard let patch else { return true }
        return officialPatch.compare(patch, options: .numeric) == .orderedDescending
    }
    var awaitingOfficialCatalogue: Bool {
        supersededByRiot(live?.pack.patch)
    }
    var editorialComps: [MetaComp] {
        if selection.channel == .live && awaitingOfficialCatalogue { return [] }
        if selection.channel == .pbe, let reference {
            if pbeCatalogueVersion != reference.version {
                pbeCatalogue = LiveGuideCatalogue.experimentalGuides(reference: reference)
                pbeCatalogueVersion = reference.version
            }
            return pbeCatalogue
        }
        guard pack?.patch == "18.6",
              let reference, reference.version.hasPrefix("16.22.") else { return [] }
        return LiveGuideCatalogue.guides.filter { LiveGuideCatalogue.isCompatible($0, with: reference) }
    }
    var comps: [MetaComp] {
        if selection.channel == .live && awaitingOfficialCatalogue { return [] }
        let entries = selection.channel == .pbe ? activePBECatalogue?.pack.data : pack?.data
        let published = selection.channel == .live ? currentPublicMeta?.pack.data ?? [] : []
        return ((entries ?? []) + published).sorted { ($0.stats?.avg_placement ?? .infinity) < ($1.stats?.avg_placement ?? .infinity) }
    }

    var currentPublicMeta: OPGGMetaSnapshot? {
        guard let publicMeta, let reference = live?.reference,
              !supersededByRiot(publicMeta.pack.patch),
              (publicMeta.audience ?? .global) == publicMetaAudience,
              publicMeta.pack.set == reference.entries.first?.set,
              publicMeta.pack.patch == live?.pack.patch,
              euwVersion.map({ $0.split(separator: ".").prefix(2).joined(separator: ".") == publicMeta.build }) != false,
              reference.version.hasPrefix(publicMeta.build + ".") else { return nil }
        return publicMeta
    }

    var detectedPatch: String? {
        if let officialPatch {
            if supersededByRiot(live?.pack.patch) { return officialPatch }
            if !hasPendingLiveBuild { return live?.pack.patch }
        }
        guard let euwVersion else { return live?.pack.patch }
        let branch = euwVersion.split(separator: ".").prefix(2).joined(separator: ".")
        if live?.reference?.version.hasPrefix(branch + ".") == true, let patch = live?.pack.patch { return patch }
        return Self.patchNumber(for: branch, set: live?.pack.set)
    }

    var hasPendingLiveBuild: Bool {
        guard let euwVersion else { return false }
        let branch = euwVersion.split(separator: ".").prefix(2).joined(separator: ".")
        return live?.reference?.version.hasPrefix(branch + ".") != true
    }

    var latestArchivedPublicMeta: (snapshot: OPGGMetaSnapshot, catalogue: PatchSnapshot)? {
        guard currentPublicMeta == nil, let publicMeta, (publicMeta.audience ?? .global) == publicMetaAudience,
              let catalogue = ([live].compactMap { $0 } + archives).first(where: {
                  $0.pack.set == publicMeta.pack.set && $0.pack.patch == publicMeta.pack.patch &&
                  $0.reference?.version.hasPrefix(publicMeta.build + ".") == true
              }) else { return nil }
        return (publicMeta, catalogue)
    }

    func selectPublicMetaAudience(_ audience: OPGGMetaSnapshot.Audience) {
        guard audience != publicMetaAudience else { return }
        publicMetaAudience = audience
        try? save(audience, to: "opgg-meta-audience.json")
        publicMetaCheckedAt = nil
        publicMetaError = nil
        lastAttempt = nil
    }

    var publicMetaIsFromOlderBuild: Bool {
        guard let publicMeta, let euwVersion else { return false }
        return euwVersion.split(separator: ".").prefix(2).joined(separator: ".") != publicMeta.build
    }

    func select(_ channel: PatchSelection.Channel, archiveID: String? = nil) {
        selection = PatchSelection(channel: channel, archiveID: archiveID ?? selection.archiveID)
        try? save(selection, to: "patch-selection.json")
    }

    func report(_ message: String?) { archiveMessage = message }

    func importArchive(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 20_000_000 else {
                throw DataIssue.invalid("Taille maximale de 20 Mo.")
            }
            let snapshot = try JSONDecoder().decode(PatchSnapshot.self, from: Data(contentsOf: url))
            _ = try MetaPack.decode(JSONEncoder().encode(snapshot.pack))
            guard let patch = snapshot.pack.patch, let set = snapshot.pack.set, !patch.isEmpty, !set.isEmpty,
                  let reference = snapshot.reference, !reference.entries.isEmpty, Set(reference.entries.map(\.set)) == Set([set]),
                  snapshot.id != live?.id, !archives.contains(where: { $0.id == snapshot.id }) else {
                throw DataIssue.invalid("Version déjà présente ou Codex incompatible avec le set de l’instantané.")
            }
            let ids = Set(reference.entries.map(\.id))
            guard snapshot.pack.data.allSatisfy({ comp in
                comp.units.allSatisfy { ids.contains("champion:" + $0.name) } &&
                comp.slug.range(of: #"^[a-z0-9-]+$"#, options: .regularExpression) != nil
            }) else { throw DataIssue.invalid("Unités ou identifiants de composition invalides.") }
            let next = archives + [snapshot]
            try save(next, to: "patch-archives.json")
            archives = next
            select(.archives, archiveID: snapshot.id)
            archiveMessage = "Patch \(patch) archivé."
        } catch { archiveMessage = error.localizedDescription }
    }

    func autoRefresh(returningToApp: Bool = false) async {
        let interval: TimeInterval = returningToApp ? 5 : 30
        guard lastAttempt.map({ Date().timeIntervalSince($0) >= interval }) ?? true else { return }
        await refresh(reference: live?.reference, retryReference: false)
    }

    func refresh(reference _: ReferenceData?, retryReference: Bool = true) async {
        guard !refreshing else { return }
        #if DEBUG
        if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1",
           ProcessInfo.processInfo.environment["HEXA_EUW_BUILD_FIXTURE"] == nil {
            lastAttempt = .now
            if ProcessInfo.processInfo.environment["HEXA_OPGG_META_FIXTURE"] != nil,
               let version = live?.reference?.version {
                let audience = publicMetaAudience
                let page = await OPGGMetaSnapshot.fetch(audience: audience)
                updatePublicMeta(page, branch: version.split(separator:".").prefix(2).joined(separator:"."), audience: audience)
            }
            return
        }
        #endif
        let previousAttempt = lastAttempt
        let audience = publicMetaAudience
        refreshing = true; message = nil; lastAttempt = Date()
        defer {
            if Task.isCancelled, publicMetaAudience == audience { lastAttempt = previousAttempt }
            refreshing = false
        }
        async let publicResult = refreshServices.publicMeta(audience)
        do {
            let euw: String
            do {
                euw = try await refreshServices.liveEUW()
            } catch {
                try Task.checkCancellation()
                // If the realm is unreachable, refresh only the already verified patch.
                let page = await publicResult
                if let page, let version = live?.reference?.version, let patch = live?.pack.patch,
                   page.publishedPatch == patch, audience == publicMetaAudience {
                    let branch = version.split(separator: ".").prefix(2).joined(separator: ".")
                    updatePublicMeta(page, branch: branch, audience: audience)
                    if publicMetaError == nil { publicMetaError = "Version EUW à reconfirmer · relevé OP.GG du patch " + patch }
                    return
                }
                throw error
            }
            try Task.checkCancellation()
            euwVersion = euw
            let branch = euw.split(separator: ".").prefix(2).joined(separator: ".")
            guard branch.range(of: #"^[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil else {
                throw DataIssue.invalid("Riot n’a pas fourni de version EUW exploitable.")
            }
            if retryReference || officialChecked.map({ Date().timeIntervalSince($0) >= 60 }) != false {
                officialChecked = .now
                if let patch = await refreshServices.latestOfficialPatch(),
                   officialPatch.map({ patch.compare($0, options: .numeric) != .orderedAscending }) != false {
                    officialPatch = patch
                    try? save(patch, to: "tft-official-patch.json")
                }
            }
            try Task.checkCancellation()
            let current = live
            let currentBranch = current?.reference?.version.split(separator: ".").prefix(2).joined(separator: ".")
            let needsReference = currentBranch != branch
            let mayRetryReference = retryReference || lastReferenceAttempt?.branch != branch ||
                lastReferenceAttempt.map({ Date().timeIntervalSince($0.date) >= 300 }) == true
            let result = await publicResult
            try Task.checkCancellation()
            guard audience == publicMetaAudience else { return }
            let newerRoster = current?.provider == "OP.GG" && result?.publishedTimestamp != current?.reference?.retrievedAt
            let needsTFTCatalogue = hasPendingLiveBuild || newerRoster || current?.pack.patch != result?.publishedPatch || current?.pack.set != result?.setNumber
            let sameCatalogue = currentBranch == branch && result?.setNumber == current?.pack.set
            let knownPublisher = current?.provider == "OP.GG" && current?.pack.set == result?.setNumber
            if needsTFTCatalogue, let result, let patch = result.publishedPatch,
               !supersededByRiot(patch),
               officialPatch != nil || knownPublisher || sameCatalogue,
               current?.pack.patch.map({ previous in
                   let order = patch.compare(previous, options: .numeric)
                   return order == .orderedDescending || (order == .orderedSame && (currentBranch == branch || officialPatch != nil))
               }) != false,
               let reference = result.validatedRoster(branch: branch, patch: patch),
               let snapshot = result.snapshot(reference: reference, branch: branch, patch: patch, audience: audience),
               acceptsPublicMeta(snapshot) {
                try install(PatchSnapshot(pack: MetaPack(data: [], retrievedAt: reference.retrievedAt,
                    set: snapshot.pack.set, patch: patch), reference: reference, provider: "OP.GG"))
            } else if needsReference && mayRetryReference {
                lastReferenceAttempt = (branch, .now)
                do {
                    let reference = try await refreshServices.reference(branch)
                    try Task.checkCancellation()
                    guard reference.version.hasPrefix(branch + "."), let set = reference.entries.first?.set,
                          !set.isEmpty, reference.entries.allSatisfy({ $0.set == set }) else {
                        throw DataIssue.invalid("Le référentiel ne correspond pas au build EUW.")
                    }
                    guard officialPatch == nil || officialPatch?.split(separator: ".").first.map(String.init) == set else {
                        throw DataIssue.invalid("Le catalogue disponible appartient au set précédent.")
                    }
                    let patch = awaitingOfficialCatalogue ? officialPatch : Self.patchNumber(for: branch, set: set)
                    let pack = MetaPack(data: [], retrievedAt: Date().ISO8601Format(), set: reference.entries.first?.set, patch: patch)
                    try install(PatchSnapshot(pack: pack, reference: reference, provider: "Riot · CommunityDragon"))
                } catch {
                    try Task.checkCancellation()
                    message = "Le référentiel du nouveau build EUW est en cours de publication."
                }
            }
            if hasPendingLiveBuild, let patch = detectedPatch, !supersededByRiot(patch), let reference = result?.reference(branch: branch, patch: patch) {
                let pack = MetaPack(data: [], retrievedAt: reference.retrievedAt, set: reference.entries.first?.set, patch: patch)
                try install(PatchSnapshot(pack: pack, reference: reference, provider: "OP.GG"))
            }
            if audience == publicMetaAudience { updatePublicMeta(result, branch: branch, audience: audience) }
            guard !Task.isCancelled else { return }
            guard let feedURL else { return }
            let data = try await DragonFeed.get(feedURL, max: 20_000_000)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let feed = try decoder.decode(PartnerFeed.self, from: data)
            if let pbe = feed.pbe {
                guard pbe.guides.allSatisfy({ $0.source.scheme == "https" && !$0.provider.isEmpty && !$0.title.isEmpty }),
                      Set(pbe.guides.map(\.id)).count == pbe.guides.count else {
                    throw DataIssue.invalid("Guides PBE du flux incompatibles.")
                }
                try save(pbe, to: "partner-pbe.json")
                partnerGuides = pbe
            }
            if let offered = feed.live {
                let validated = try MetaPack.decode(JSONEncoder().encode(offered.pack))
                guard let reference = live?.reference, reference.version.hasPrefix(branch + "."), let source = offered.provider, !source.isEmpty,
                      validated.set == reference.entries.first?.set, validated.patch?.isEmpty == false, validated.patch == detectedPatch,
                      validated.data.allSatisfy({ $0.display_patch == branch }) else {
                    throw DataIssue.invalid("Le catalogue partenaire ne correspond pas au build EUW.")
                }
                let ids = Set(reference.entries.map(\.id))
                guard validated.data.allSatisfy({ $0.units.allSatisfy { ids.contains("champion:" + $0.name) } }) else {
                    throw DataIssue.invalid("Les champions du flux ne correspondent pas au Codex.")
                }
                try install(PatchSnapshot(pack: validated, reference: reference, provider: source))
                message = "Catalogue du flux actualisé."
            }
            if let offered = feed.radar, offered.isValid(for: live?.reference, patch: live?.pack.patch),
               currentPartnerRadar.map({ offered.retrievedAt > $0.retrievedAt }) ?? true {
                try save(offered, to: "partner-radar.json")
                partnerRadar = offered
                loadedRadarCursors.removeAll()
                radarPageError = nil
            }
        } catch {
            if !Task.isCancelled {
                message = "\(error.localizedDescription) Les dernières fiches restent disponibles."
                if publicMetaError == nil { publicMetaError = "La vérification du patch ou du relevé n’a pas abouti." }
            }
        }
    }

    nonisolated static func patchNumber(for branch: String, set: String?) -> String? {
        // During set 18, TFT 18.1–18.7 map to client branches 16.17–16.23.
        guard set == "18", branch.hasPrefix("16."),
              let minor = Int(branch.dropFirst(3)), (17...23).contains(minor) else { return nil }
        return "18.\(minor - 16)"
    }

    private func updatePublicMeta(_ result: OPGGMetaSnapshot.Page?, branch: String, audience: OPGGMetaSnapshot.Audience) {
        guard !Task.isCancelled, let reference = live?.reference else { return }
        publicMetaCheckedAt = .now
        guard let result else {
            publicMetaError = "La lecture du relevé OP.GG n’a pas abouti. Réessaie l’actualisation."
            return
        }
        let mismatchedPatch = detectedPatch.map { result.publishedPatch != $0 } ?? false
        if awaitingOfficialCatalogue || hasPendingLiveBuild || mismatchedPatch || result.isAnalyzing {
            let target = detectedPatch ?? branch
            if let old = result.publishedPatch, old != target {
                if currentPublicMeta == nil { cachePreviousPublicMeta(result, patch: old, audience: audience) }
                if old.compare(target, options: .numeric) == .orderedAscending {
                    publicMetaError = "Patch EUW \(target) détecté · OP.GG publie encore le patch \(old)."
                } else {
                    publicMetaError = "OP.GG indique le patch \(old) · catalogue EUW en cours de vérification."
                }
            } else {
                publicMetaError = "Patch EUW \(target) détecté · publication des nouvelles statistiques en cours."
            }
            return
        }
        guard let snapshot = result.snapshot(reference: reference, branch: branch, patch: live?.pack.patch, audience: audience),
              acceptsPublicMeta(snapshot) else {
            publicMetaError = "OP.GG ne fournit pas de relevé compatible pour le moment."
            return
        }
        if let published = currentPublicMeta, published.publishedAt >= snapshot.publishedAt {
            publicMetaError = nil
            return
        }
        do {
            if let current = live, current.pack.patch == nil {
                var pack = current.pack
                pack.patch = snapshot.pack.patch
                try install(PatchSnapshot(pack: pack, reference: reference, provider: current.provider))
            }
            try save(snapshot, to: "opgg-meta.json")
            publicMeta = snapshot
            publicMetaError = nil
            message = nil
        } catch {
            publicMetaError = "Impossible d’enregistrer le relevé OP.GG."
        }
    }

    private func cachePreviousPublicMeta(_ result: OPGGMetaSnapshot.Page, patch: String, audience: OPGGMetaSnapshot.Audience) {
        guard let catalogue = ([live].compactMap { $0 } + archives).first(where: {
            $0.pack.patch == patch && $0.pack.set == result.setNumber
        }), let reference = catalogue.reference else { return }
        let branch = reference.version.split(separator: ".").prefix(2).joined(separator: ".")
        guard let snapshot = result.snapshot(reference: reference, branch: branch, patch: patch, audience: audience),
              acceptsPublicMeta(snapshot) else { return }
        if let existing = publicMeta, existing.pack.patch == patch,
           (existing.audience ?? .global) == audience, existing.publishedAt >= snapshot.publishedAt { return }
        do {
            try save(snapshot, to: "opgg-meta.json")
            publicMeta = snapshot
        } catch {
            message = "Le dernier relevé OP.GG n’a pas pu être enregistré."
        }
    }

    private func acceptsPublicMeta(_ incoming: OPGGMetaSnapshot) -> Bool {
        guard let newPatch = incoming.pack.patch else { return false }
        if let previous = publicMeta, let previousPatch = previous.pack.patch {
            let order = newPatch.compare(previousPatch, options: .numeric)
            if order == .orderedAscending { return false }
            if order == .orderedSame {
                if previous.build != incoming.build {
                    // A client-only rollout can span the same TFT patch.
                    return OPGGMetaSnapshot.matchesOfficial(newPatch, officialPatch) &&
                        incoming.publishedAt > previous.publishedAt
                }
                if previous.audience == incoming.audience && incoming.publishedAt < previous.publishedAt { return false }
            }
        }
        // A fresh client catalogue must not relabel statistics still published for
        // the previous patch, including builds absent from the bundled patch map.
        let previousPatches = archives.compactMap { snapshot -> String? in
            guard snapshot.pack.set == incoming.pack.set,
                  snapshot.reference?.version.hasPrefix(incoming.build + ".") == false else { return nil }
            return snapshot.pack.patch
        } + [publicMeta].compactMap { previous -> String? in
            guard let previous, previous.build != incoming.build, previous.pack.set == incoming.pack.set else { return nil }
            return previous.pack.patch
        }
        return previousPatches.allSatisfy {
            newPatch.compare($0, options: .numeric) == .orderedDescending ||
                (newPatch == $0 && OPGGMetaSnapshot.matchesOfficial(newPatch, officialPatch))
        }
    }

    func loadNextRadarPage() async {
        guard !loadingRadarPage, let cursor = radar.nextCursor,
              let feedURL, var components = URLComponents(url: feedURL, resolvingAgainstBaseURL: false) else { return }
        components.queryItems = [URLQueryItem(name: "cursor", value: cursor)]
        guard let url = components.url else { return }
        let current = radar
        loadingRadarPage = true
        radarPageError = nil
        defer { loadingRadarPage = false }
        do {
            let data = try await DragonFeed.get(url, max: 20_000_000)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            guard !Task.isCancelled, radar.retrievedAt == current.retrievedAt, radar.nextCursor == cursor else { return }
            guard let page = try decoder.decode(PartnerFeed.self, from: data).radar,
                  page.isValid(for: live?.reference, patch: live?.pack.patch),
                  var merged = current.merging(page, after: cursor) else {
                throw DataIssue.invalid("La page suivante ne correspond pas au relevé affiché.")
            }
            if let next = merged.nextCursor, loadedRadarCursors.contains(next) { merged.nextCursor = nil }
            try save(merged, to: "partner-radar.json")
            loadedRadarCursors.insert(cursor)
            partnerRadar = merged
        } catch {
            if !Task.isCancelled { radarPageError = error.localizedDescription }
        }
    }

    private func install(_ updated: PatchSnapshot) throws {
        if let current = live, current.id != updated.id, (!current.pack.data.isEmpty || current.pack.patch != nil) {
            let next = [current] + archives.filter { $0.id != current.id && $0.id != updated.id }
            try save(next, to: "patch-archives.json")
            archives = next
        }
        try save(updated, to: "patch-live.json")
        live = updated
    }

    func refreshDuo(force: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1" { return }
        #endif
        let waitingForPatch = detectedPatch.map { current in
            doubleUp.map { current.compare($0.patch, options: .numeric) == .orderedDescending } ?? true
        } ?? false
        let interval: TimeInterval = waitingForPatch ? 60 : 300
        guard !duoLoading, force || duoAttempt.map({ Date().timeIntervalSince($0) >= interval }) != false else { return }
        duoLoading = true
        duoAttempt = .now
        defer {
            if Task.isCancelled { duoAttempt = nil }
            duoLoading = false
        }
        do {
            let incoming = try await refreshServices.doubleUp()
            try Task.checkCancellation()
            guard incoming.supersedes(doubleUp) else {
                if incoming.patch == doubleUp?.patch && incoming.date == doubleUp?.date {
                    duoError = nil
                } else {
                    duoError = "TopMETA a renvoyé un relevé plus ancien. Le dernier relevé vérifié reste affiché."
                }
                return
            }
            try save(incoming, to: "duo-feed.json")
            doubleUp = incoming
            duoError = nil
        } catch {
            if !Task.isCancelled {
                duoError = "TopMETA indisponible · dernier relevé enregistré"
                duoAttempt = nil
            }
        }
    }

    func autoRefreshPBE() async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HEXA_META_OFFLINE_TEST"] == "1" { return }
        #endif
        guard !pbeBusy, lastPBEAttempt.map({ Date().timeIntervalSince($0) >= 600 }) ?? true else { return }
        pbeBusy = true; lastPBEAttempt = Date()
        defer { pbeBusy = false }
        do {
            let revision = try await DragonFeed.build(at: "pbe")
            if experimental?.version != revision {
                let next = try await DragonFeed.reference(branch: "pbe", revision: revision, set: nil)
                let checkedRevision = try await DragonFeed.build(at: "pbe")
                guard checkedRevision == revision else { throw DataIssue.invalid("Une nouvelle révision PBE est en cours de publication.") }
                if let experimental, !experimentalHistory.contains(where: { $0.version == experimental.version }) {
                    let next = [experimental] + experimentalHistory
                    try save(next, to: "patch-pbe-history.json")
                    experimentalHistory = next
                }
                try save(next, to: "patch-pbe.json")
                experimental = next
            }
            pbeCheckedAt = Date()
            pbeMessage = nil
        } catch { if !Task.isCancelled { pbeMessage = error.localizedDescription } }
    }

    private static func bundle<T: Decodable>(_ name: String) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    private static func loadBundledSnapshot(packName: String, referenceName: String) -> PatchSnapshot? {
        guard let url = Bundle.main.url(forResource: packName, withExtension: "json"),
              let data = try? Data(contentsOf: url), let pack = try? MetaPack.decode(data) else { return nil }
        return PatchSnapshot(pack: pack, reference: bundle(referenceName))
    }
    private func read<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    private func save<T: Encodable>(_ value: T, to name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}

// Source boards can include summoned structures that are not purchasable champions.
extension ReferenceEntry {
    static func boardEntity(_ key: String) -> ReferenceEntry {
        let names = ["DA_Elderwood18_Lifeblossom": "Fleur de vie", "DA_Elderwood18_StonebarkTree": "Rochécorce", "DA_Elderwood18_Protector": "Protecteur de Fonds-de-bois"]
        return ReferenceEntry(id: "entity:" + key, name: names[key] ?? "Invocation", kind: "entity", set: "18", cost: 0, description: "Élément invoqué présent dans le plateau de la source.", imageURL: "")
    }
}
