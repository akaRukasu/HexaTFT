import SwiftUI

let hexaGold = Color(red: 0.96, green: 0.76, blue: 0.35)
let hexaNavy = Color(red: 0.025, green: 0.045, blue: 0.105)
struct HexaBrand: View {
    var body: some View {
        HStack(spacing: 12) {
            Image("HexaLogo").resizable().scaledToFit().frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 2) {
                Text("HEXA").font(.title.bold()).tracking(5)
                Text("Ton prochain top 4 commence ici.").font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
}
struct MetaView: View {
    @EnvironmentObject private var meta: MetaStore
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var tracker: TrackerStore
    @State private var query = ""
    @SceneStorage("hexa.meta.doubleUp") private var duo = false
    @State private var searching = false
    @State private var favorites = false
    @State private var style = "Tous"
    @State private var sort: MetaSort = .top4
    @State private var gems = false
    @State private var showingObservations = true
    @State private var provider: MetaObservation.Provider?
    @State private var easierComps = false
    @State private var startingKit = Set<String>()
    @State private var pickingKit = false
    @State private var showPastReadings = false
    @State private var showOriginalReadings = false
    private var localAudience: OPGGMetaSnapshot.Audience? {
        guard let identity = tracker.identity, let profile = tracker.profile else { return nil }
        return .init(identity: identity, profile: profile)
    }
    private var styles: [String] { ["Tous"] + Set((meta.comps + meta.editorialComps).map(\.style)).sorted() }
    private var filtered: [MetaComp] {
        let comps = (meta.comps + meta.editorialComps).filter { comp in
            (!favorites || store.state.favorites.contains(comp.id)) &&
            (style == "Tous" || comp.style == style) &&
            (!gems || comp.stats.map { $0.nb_games >= 500 && $0.pick_rate <= 0.03 && $0.avg_placement < 4.5 } == true) &&
            (query.isEmpty || searchable(comp).localizedStandardContains(query))
        }
        if meta.selection.channel == .pbe, meta.comps.isEmpty { return comps }
        let related = meta.selection.channel == .live && meta.radar.matches(meta.reference) ?
            Dictionary(meta.radar.readings.compactMap { reading in reading.relatedGuide.map { ($0, reading) } },
                       uniquingKeysWith: { first, _ in first }) : [:]
        return sort.guides(comps) { comp in
            if let stats = comp.stats {
                return sort.score(average: stats.avg_placement, top4: stats.top_4_percent, top1: stats.top_1_percent)
            }
            guard let reading = related[comp.comp_id] else { return -.infinity }
            return sort.score(average: reading.average, top4: reading.top4, top1: reading.top1)
        }
    }
    private func searchable(_ comp: MetaComp) -> String {
        let ids = Set(comp.units.flatMap { ["champion:" + $0.name] + ($0.items ?? []).map { "item:" + $0 } } +
            (comp.traits ?? []).map { "trait:" + $0.trait_api_name } + (comp.augments ?? []).map { "augment:" + $0 })
        let names = store.reference?.entries.filter { ids.contains($0.id) }.map(\.name) ?? []
        return ([comp.title(store.reference), comp.style, comp.rank ?? "", comp.region ?? "", comp.authored == nil ? meta.sourceName : "Hexa"] + names).joined(separator: " ")
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if meta.selection.channel == .live {
                    dashboard
                    if meta.currentPublicMeta == nil && !duo {
                        PatchPicker()
                        Picker("Catalogue", selection: $showingObservations) {
                            Text("Stats et compos").tag(true)
                            Text("Guides").tag(false)
                        }.pickerStyle(.segmented).accessibilityIdentifier("meta-library")
                    }
                    if duo {
                        DuoShelf(query: query)
                    } else if showingObservations {
                        observations
                    } else {
                        guideShelf
                    }
                } else {
                    PatchPicker()
                    if meta.selection.channel == .pbe {
                        Badge(text: "SET " + (meta.experimental?.entries.first?.set ?? "—"), color: hexaGold)
                    } else {
                        Badge(text: "PATCH " + (meta.pack?.patch ?? "—"), color: hexaGold)
                    }
                    searchBar
                    guideShelf
                    if meta.selection.channel == .pbe {
                        NavigationLink("Archives et sources PBE") { ScrollView { PBEGuideList().padding() }.navigationTitle("Sources PBE") }
                    }
                }
                NavigationLink { SourcesView() } label: {
                    Label("Sources et méthodologie", systemImage: "globe")
                }.foregroundStyle(hexaGold)
            }.padding()
        }
        .background(hexaNavy).navigationTitle("Méta").navigationBarTitleDisplayMode(.inline)
        .toolbar(meta.selection.channel == .live ? .hidden : .visible, for: .navigationBar)
        .refreshable { await reload() }
        .onChange(of: localAudience) { previous, current in
            if previous != nil, meta.publicMetaAudience == previous {
                Task { await changeAudience(current ?? .global) }
            }
        }
        .task {
            if meta.publicMetaAudience != .global, meta.publicMetaAudience != localAudience {
                await changeAudience(localAudience ?? .global)
            }
        }
        .onChange(of: meta.selection) { _, _ in style = "Tous"; gems = false }
        .onChange(of: meta.live?.pack.set) { _, _ in startingKit.removeAll() }
        .sheet(isPresented: $pickingKit) {
            if let feed = meta.currentPublicMeta, let ref = meta.live?.reference {
                StartingKitPicker(feed: feed, reference: ref, selection: $startingKit)
            }
        }
    }
    private func reload() async {
        guard meta.selection.channel == .live else { return }
        async let ranked: Void = meta.refresh(reference: store.reference)
        async let partners: Void = meta.refreshDuo(force: true)
        _ = await (ranked, partners)
    }

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
            TextField("Champion, composition…", text: $query)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button { query = ""; searching = false } label: { Image(systemName: "xmark.circle.fill") }
                .accessibilityLabel("Effacer la recherche")
        }.padding(12).background(.white.opacity(0.08), in: Capsule())
    }

    private var dashboard: some View {
        let patch = duo ? meta.doubleUp?.patch : meta.detectedPatch
        let date = duo ? meta.doubleUp?.date : meta.currentPublicMeta?.publishedAt
        let loading = duo ? meta.duoLoading : meta.refreshing
        let accent = duo ? duoTint : Color.mint
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Image("HexaLogo").resizable().frame(width: 38, height: 38)
                Text("HEXA").font(.title2.weight(.black)).tracking(3)
                Spacer()
                Button { searching.toggle(); if !searching { query = "" } } label: {
                    Image(systemName: "magnifyingglass").frame(width: 40, height: 44)
                }.accessibilityLabel("Rechercher")
                NavigationLink { SourcesView() } label: { Image(systemName: "globe").frame(width: 40, height: 44) }
                    .accessibilityLabel("Comparer les sources").accessibilityIdentifier("meta-current-sources")
                Button { Task { await reload() } } label: {
                    Group { if loading { ProgressView() } else { Image(systemName: "arrow.clockwise") } }
                        .frame(width: 40, height: 44)
                }.disabled(loading).accessibilityLabel("Actualiser").accessibilityIdentifier("meta-refresh-now")
                if meta.currentPublicMeta != nil || duo {
                    Menu {
                        Button("PBE") { meta.select(.pbe) }
                        Button("Archives") { meta.select(.archives) }
                    } label: { Image(systemName: "ellipsis.circle").frame(width: 40, height: 44) }
                    .accessibilityLabel("PBE et archives")
                }
            }.foregroundStyle(.white)
            if searching { searchBar }
            HStack(spacing: 5) {
                category("Classé", "trophy.fill", active: !duo && showingObservations, tint: .mint) {
                    duo = false; showingObservations = true
                }
                category("Double Up", "person.2.fill", active: duo, tint: duoTint) {
                    duo = true
                    Task { await meta.refreshDuo() }
                }.accessibilityIdentifier("meta-double-up")
                if meta.currentPublicMeta != nil || duo {
                    category("Guides", "book.fill", active: !duo && !showingObservations, tint: hexaGold) {
                        duo = false; showingObservations = false
                    }
                }
            }
            HStack(spacing: 7) {
                if !duo && meta.currentPublicMeta != nil {
                    Button("LIVE EUW") { meta.select(.live) }.foregroundStyle(accent)
                }
                Text("PATCH " + (patch ?? "—")).foregroundStyle(hexaGold)
                Spacer(minLength: 0)
                if let date {
                    Text((duo ? "TopMETA · " : "OP.GG · ") + date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                        .foregroundStyle(.secondary)
                }
            }.font(.caption.bold().monospacedDigit()).minimumScaleFactor(0.78)
        }
    }

    private func category(_ text: String, _ symbol: String, active: Bool, tint: Color,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Label(text, systemImage: symbol).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(active ? tint : Color.white.opacity(0.62))
                Capsule().fill(active ? tint : .white.opacity(0.1)).frame(height: 3)
            }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private var observations: some View {
        let snapshot = meta.radar
        let catalogue = meta.catalogue(for: snapshot)
        let compatible = !meta.awaitingOfficialCatalogue && snapshot.patch == meta.live?.pack.patch && snapshot.matches(store.reference)
        let published = meta.currentPublicMeta
        let readings = sort.readings(snapshot.readings.filter {
            $0.matches(query) && (provider == nil || $0.provider == provider)
        })
        let includesArchives = provider == nil
        return Group {
            if let localAudience {
                Picker("Population", selection: Binding(get: { meta.publicMetaAudience }, set: { audience in
                    Task { await changeAudience(audience) }
                })) {
                    Text("Global").tag(OPGGMetaSnapshot.Audience.global)
                    Text(localAudience.region.uppercased()).tag(localAudience)
                }.pickerStyle(.segmented).disabled(meta.refreshing)
            }
            if let published {
                liveComps(published)
                DisclosureGroup("Relevés multisources", isExpanded: $showPastReadings) {
                    if showPastReadings {
                        legacyReadings(snapshot, readings: readings, catalogue: catalogue, compatible: compatible, includesArchives: includesArchives)
                    }
                }
            } else {
                if meta.refreshing { ProgressView("Vérification de la méta OP.GG") }
                else if meta.publicMetaIsFromOlderBuild || meta.hasPendingLiveBuild {
                    Text(meta.publicMetaError ?? "Publication du nouveau patch EUW en cours.")
                        .font(.caption).foregroundStyle(.orange)
                } else {
                    Text(meta.publicMetaError ?? "En attente d’un relevé OP.GG vérifié.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if published == nil {
                if let previous = meta.latestArchivedPublicMeta {
                    archivedPublicComps(previous.snapshot, catalogue: previous.catalogue)
                }
                if compatible && !meta.hasPendingLiveBuild {
                    legacyReadings(snapshot, readings: readings, catalogue: catalogue, compatible: true, includesArchives: includesArchives)
                } else {
                    DisclosureGroup("Archives multisources · patch " + snapshot.patch, isExpanded: $showPastReadings) {
                        if showPastReadings {
                            legacyReadings(snapshot, readings: readings, catalogue: catalogue, compatible: false, includesArchives: includesArchives)
                        }
                    }
                }
            }
        }
    }

    private func changeAudience(_ audience: OPGGMetaSnapshot.Audience) async {
        meta.selectPublicMetaAudience(audience)
        await meta.autoRefresh()
    }

    private func archivedPublicComps(_ feed: OPGGMetaSnapshot, catalogue: PatchSnapshot) -> some View {
        let rows = sort.guides(feed.pack.data.filter { comp in
            query.isEmpty || comp.title(catalogue.reference).localizedStandardContains(query)
        }) { comp in
            guard let stats = comp.stats else { return -.infinity }
            return sort.score(average: stats.avg_placement, top4: stats.top_4_percent, top1: stats.top_1_percent)
        }
        return DisclosureGroup {
            ForEach(rows) { comp in
                NavigationLink { MetaDetail(comp: comp, snapshot: PatchSnapshot(pack: feed.pack, reference: catalogue.reference, provider: "OP.GG")) } label: {
                    archiveCard(comp, snapshot: PatchSnapshot(pack: feed.pack, reference: catalogue.reference, provider: "OP.GG"))
                }.buttonStyle(.plain)
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Label("Dernières compos OP.GG · patch \(feed.pack.patch ?? "archivé")", systemImage: "archivebox")
                Text("Relevé antérieur au build EUW · " + feed.publishedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityIdentifier("meta-previous-opgg")
    }

    private func liveComps(_ feed: OPGGMetaSnapshot) -> some View {
        let snapshot = PatchSnapshot(pack: feed.pack, reference: meta.live?.reference, provider: "OP.GG")
        let eligible = feed.pack.data.filter { comp in
            (!easierComps || (comp.publishedPlan?.difficulty ?? 3) <= 2 && comp.publishedPlan?.requirements.isEmpty == true) &&
            (query.isEmpty || searchable(comp).localizedStandardContains(query))
        }
        let matches = eligible.map { KitMatch(comp: $0, shared: $0.kitMatches(startingKit)) }
        let ranked = matches.sorted { left, right in
            if left.shared.count != right.shared.count { return left.shared.count > right.shared.count }
            let a = score(left.comp), b = score(right.comp)
            return a == b ? left.comp.id < right.comp.id : a > b
        }
        return Group {
            if let error = meta.publicMetaError {
                Label(error, systemImage: "clock.arrow.circlepath").font(.caption).foregroundStyle(.orange)
            } else if Date.now.timeIntervalSince(feed.publishedAt) > 86_400 {
                Label("Dernier relevé publié il y a plus de 24 h", systemImage: "clock").font(.caption).foregroundStyle(.orange)
            }
            if let pinned = feed.pack.data.first(where: { $0.id == store.state.pinnedID }) {
                NavigationLink { MetaDetail(comp: pinned, snapshot: snapshot) } label: {
                    Label("Reprendre " + pinned.title(snapshot.reference), systemImage: "pin.fill").font(.subheadline.bold())
                }
            }
            if !startingKit.isEmpty {
                HStack {
                    KitIcons(ids: startingKit, reference: snapshot.reference)
                    Spacer()
                    Button("Effacer") { startingKit.removeAll() }.font(.caption.bold())
                }
                Text("D’abord les compos qui reprennent le plus de tes champions et objets, puis le tri choisi.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button { pickingKit = true } label: {
                    Label(startingKit.isEmpty ? "Mon départ" : "Départ · \(startingKit.count)", systemImage: "square.grid.2x2.fill")
                        .font(.subheadline.bold()).padding(.horizontal, 12).frame(height: 40)
                        .background(.mint, in: Capsule()).foregroundStyle(hexaNavy)
                }.accessibilityIdentifier("meta-kit")
                Spacer(minLength: 0)
                Menu {
                    Picker("Trier", selection: $sort) {
                        ForEach([MetaSort.top4, .top1, .average], id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: { Label(sort.rawValue, systemImage: "arrow.up.arrow.down").font(.subheadline.bold()) }
                Button { easierComps.toggle() } label: {
                    Image(systemName: easierComps ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.title2).frame(width: 40, height: 40)
                }.accessibilityLabel("Compos faciles ou moyennes sans prérequis signalé")
            }
            if easierComps { Text("Facile ou moyenne · sans prérequis signalé").font(.caption).foregroundStyle(.mint) }
            if let first = ranked.first {
                NavigationLink { MetaDetail(comp: first.comp, snapshot: snapshot) } label: {
                    RankedLineup(comp: first.comp, reference: snapshot.reference, rank: 1, match: startingKit.isEmpty ? nil : "\(first.shared.count)/\(startingKit.count) en commun")
                }.buttonStyle(.plain).accessibilityIdentifier("meta-opgg-" + first.comp.comp_id)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(ranked.count) compositions · " + feed.scope).font(.caption.bold())
                Text("Vérification auto · 30 s dans l’app" + (meta.publicMetaCheckedAt.map { " · " + $0.formatted(date: .omitted, time: .standard) } ?? ""))
                    .font(.caption2).foregroundStyle(.secondary)
            }.accessibilityIdentifier("meta-refresh-status")
            ForEach(Array(ranked.enumerated().dropFirst()), id: \.element.comp.id) { index, row in
                NavigationLink { MetaDetail(comp: row.comp, snapshot: snapshot) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        if !startingKit.isEmpty {
                            HStack {
                                Text("\(row.shared.count)/\(startingKit.count) en commun").font(.caption.bold()).foregroundStyle(.mint)
                                KitIcons(ids: row.shared, reference: snapshot.reference)
                            }
                        }
                        RankedLineup(comp: row.comp, reference: snapshot.reference, rank: index + 1)
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("meta-opgg-" + row.comp.comp_id)
            }
            if ranked.isEmpty { ContentUnavailableView("Aucune compo pour ces filtres", systemImage: "magnifyingglass") }
        }
    }

    private func score(_ comp: MetaComp) -> Double {
        guard let stats = comp.stats else { return -.infinity }
        return sort.score(average: stats.avg_placement, top4: stats.top_4_percent, top1: stats.top_1_percent)
    }

    private func legacyReadings(_ snapshot: MetaRadarSnapshot, readings: [MetaObservation],
                                catalogue: PatchSnapshot?, compatible: Bool, includesArchives: Bool) -> some View {
        Group {
            HStack {
                Picker("Source", selection: $provider) {
                    Text("Toutes les sources").tag(nil as MetaObservation.Provider?)
                    ForEach(MetaObservation.Provider.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }.labelsHidden().accessibilityIdentifier("meta-observation-source")
                Spacer()
                Picker("Trier", selection: $sort) {
                    ForEach(MetaSort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().accessibilityIdentifier("meta-observation-sort")
            }
            let bundled = meta.currentPartnerRadar == nil
            Label(bundled ? "Relevé vérifié à la publication d’Hexa" : "Relevé du flux partenaire",
                  systemImage: bundled ? "archivebox" : "arrow.triangle.2.circlepath")
                .font(.subheadline.bold()).foregroundStyle(bundled ? hexaGold : .mint)
            Text(snapshot.label + " · " + readings.count.formatted() + " fiches").font(.caption).foregroundStyle(.secondary)
            if !compatible {
                Text("Relevé d’un patch antérieur").font(.caption.bold()).foregroundStyle(.orange)
            }
            Text(bundled ? "Les chiffres de chaque source gardent leur date et leurs filtres. Pour les dernières publications, ouvre Comparer les sources." :
                 "Les rangs et les échantillons varient selon la source.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(readings) { entry in
                observationRow(entry, radar: snapshot, catalogue: catalogue)
            }
            if snapshot.nextCursor != nil {
                if let error = meta.radarPageError {
                    Button("Réessayer la page suivante") { Task { await meta.loadNextRadarPage() } }.buttonStyle(.bordered)
                    Text(error).font(.caption).foregroundStyle(.secondary)
                } else {
                    ProgressView("Chargement de nouvelles compositions")
                        .frame(maxWidth: .infinity).padding()
                        .task(id: snapshot.nextCursor) { await meta.loadNextRadarPage() }
                }
            }
            if provider == nil, let native = meta.pack?.data, !native.isEmpty {
                Text("Guides chiffrés · " + meta.sourceName).font(.title3.bold())
                ForEach(filtered.filter { $0.stats != nil && $0.publishedPlan == nil }) { comp in
                    NavigationLink { MetaDetail(comp: comp) } label: { MetaCard(comp: comp) }.buttonStyle(.plain)
                }
            }
            if includesArchives {
                Button {
                    showOriginalReadings.toggle()
                } label: {
                    Label("Relevé historique · 10 novembre 2026", systemImage: showOriginalReadings ? "chevron.up" : "archivebox")
                }.buttonStyle(.bordered).accessibilityIdentifier("meta-historical-readings")
                if showOriginalReadings {
                    let original = MetaRadarSnapshot.bundled
                    let originalCatalogue = meta.catalogue(for: original)
                    ForEach(sort.readings(original.readings.filter { $0.matches(query) })) { entry in
                        observationRow(entry, radar: original, catalogue: originalCatalogue)
                    }
                }
                ForEach(meta.archives) { archive in
                    let matching = archivedComps(archive)
                    if !matching.isEmpty {
                        Section {
                            ForEach(matching) { comp in archiveRow(comp, snapshot: archive) }
                        } header: {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("Patch " + (archive.pack.patch ?? "archivé"), systemImage: "archivebox")
                                    .font(.title3.bold())
                                Text(archive.sourceName + " · Archives · " + matching.count.formatted() + " fiches")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else if readings.isEmpty, snapshot.nextCursor == nil {
                ContentUnavailableView("Aucun relevé pour ce filtre", systemImage: "magnifyingglass")
            }
        }
    }

    private func observationRow(_ entry: MetaObservation, radar: MetaRadarSnapshot, catalogue: PatchSnapshot?) -> some View {
        let guide = meta.nativeGuide(for: entry, in: radar, catalogue: catalogue)
        return NavigationLink {
            if let guide {
                MetaDetail(comp: guide, snapshot: catalogue, reading: entry)
            } else {
                ObservationCoreView(entry: entry, reference: catalogue?.reference, patch: radar.patch)
            }
        } label: {
            MetaObservationCard(entry: entry, reference: catalogue?.reference, guide: guide)
        }.buttonStyle(.plain).accessibilityIdentifier("observation-" + entry.id)
    }

    private func archivedComps(_ snapshot: PatchSnapshot) -> [MetaComp] {
        sort.guides(snapshot.pack.data.filter {
            query.isEmpty || ($0.title(snapshot.reference) + " " + $0.style + " " + snapshot.sourceName).localizedStandardContains(query)
        }) { comp in
            guard let stats = comp.stats else { return -.infinity }
            return sort.score(average: stats.avg_placement, top4: stats.top_4_percent, top1: stats.top_1_percent)
        }
    }

    private func archiveRow(_ comp: MetaComp, snapshot: PatchSnapshot) -> some View {
        NavigationLink {
            MetaDetail(comp: comp, snapshot: snapshot)
        } label: {
            archiveCard(comp, snapshot: snapshot)
        }.buttonStyle(.plain).accessibilityIdentifier("home-archive-" + snapshot.id + "-" + comp.id)
    }

    private func archiveCard(_ comp: MetaComp, snapshot: PatchSnapshot) -> some View {
        Panel {
            HStack {
                Text(comp.title(snapshot.reference)).font(.headline)
                Spacer()
                Badge(text: "TIER " + comp.tier, color: hexaGold)
            }
            Text(snapshot.sourceName + " · Patch " + (snapshot.pack.patch ?? "archivé"))
                .font(.caption).foregroundStyle(.secondary)
            if let reference = snapshot.reference {
                MetaRoster(keys: comp.units.map(\.name), reference: reference)
            }
            if let stats = comp.stats { StatsStrip(stats: stats) }
        }
    }

    @ViewBuilder private var archiveShortcut: some View {
        if query.isEmpty, let latest = meta.archives.first(where: { !$0.pack.data.isEmpty }) {
            Button {
                meta.select(.archives, archiveID: latest.id)
            } label: {
                Label("\(latest.pack.data.count) guides avec stats · Patch \(latest.pack.patch ?? "archivé")",
                      systemImage: "archivebox").font(.subheadline.bold())
            }.buttonStyle(.bordered)
        }
    }

    private var guideShelf: some View {
        Group {
            Text(meta.selection.channel == .archives ? "Guides archivés" : meta.selection.channel == .pbe ? "Compositions PBE" : "Guides du patch").font(.title2.bold())
            if meta.selection.channel == .archives {
                Text(meta.sourceName + " · " + String((meta.pack?.retrievedAt ?? "").prefix(10)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if meta.selection.channel == .pbe {
                Text(meta.comps.isEmpty ? "Plateaux à tester sur cette révision. Les cartes indiquent les paliers et la taille du noyau." :
                    "Relevés de " + meta.sourceName + " et noyaux théoriques Hexa pour cette révision.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !meta.comps.isEmpty || !meta.editorialComps.isEmpty {
                HStack {
                    if styles.count > 1 {
                        Picker("Style", selection: $style) { ForEach(styles, id: \.self) { Text($0).tag($0) } }
                    }
                    if !meta.comps.isEmpty || meta.selection.channel == .live {
                        Picker("Trier", selection: $sort) {
                            ForEach([MetaSort.top4, .top1, .average], id: \.self) { Text($0.rawValue).tag($0) }
                            if sort == .discovery { Text(MetaSort.discovery.rawValue).tag(MetaSort.discovery) }
                        }
                    }
                    Spacer()
                    Button { favorites.toggle() } label: { Image(systemName: favorites ? "star.fill" : "star") }
                        .accessibilityLabel(favorites ? "Afficher toutes les compos" : "Afficher les favoris")
                }
                ForEach(filtered) { comp in
                    NavigationLink {
                        if comp.publishedPlan != nil, let published = meta.currentPublicMeta {
                            MetaDetail(comp: comp, snapshot: PatchSnapshot(pack: published.pack, reference: meta.live?.reference, provider: "OP.GG"))
                        } else {
                            MetaDetail(comp: comp)
                        }
                    } label: { MetaCard(comp: comp) }
                        .buttonStyle(.plain).accessibilityIdentifier("meta-card-" + comp.comp_id)
                }
                if filtered.isEmpty { ContentUnavailableView("Aucune composition", systemImage: "magnifyingglass", description: Text("Change la recherche ou les filtres.")) }
                if !meta.comps.isEmpty {
                    Toggle("Pépites de la méta", isOn: $gems)
                    if gems { Text("Fréquence ≤ 3 %, moyenne < 4,50 et au moins 500 parties.").font(.caption).foregroundStyle(.secondary) }
                }
            }
            if meta.selection.channel == .live, !favorites, !gems { archiveShortcut }
            if let message = meta.message, meta.selection.channel == .live {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
struct MetaCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var meta: MetaStore
    let comp: MetaComp
    var body: some View {
        Panel {
            HStack(alignment: .top) {
                if comp.publishedPlan != nil {
                    if let key = comp.publishedPlan?.primaryUnit, let entry = meta.reference?.champion(key: key) {
                        EntryIcon(entry: entry, size: 48)
                    }
                    Text(comp.tier).font(.headline.bold()).foregroundStyle(hexaGold)
                } else if comp.authored != nil {
                    Image(systemName: "hexagon").font(.title2).foregroundStyle(.mint).frame(width: 35, height: 40)
                } else {
                    Text(comp.tier).font(.title.bold()).foregroundStyle(hexaGold).frame(width: 35, height: 40)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(comp.title(store.reference)).font(.title3.bold()).foregroundStyle(.white)
                    Text(comp.style).font(.caption).foregroundStyle(hexaGold)
                }
                Spacer()
                Image(systemName: store.state.favorites.contains(comp.id) ? "star.fill" : "chevron.right").foregroundStyle(hexaGold)
            }
            MetaRoster(keys: comp.units.map(\.name), reference: store.reference)
            if let stats = comp.stats {
                StatsStrip(stats: stats, sampleLabel: comp.publishedPlan == nil ? "Parties" : "Plateaux")
                if let plan = comp.publishedPlan { PublishedPlanSummary(plan: plan) }
            } else if meta.selection.channel == .pbe {
                HStack {
                    DashboardMetric(title: "Unités", value: comp.units.count.formatted(), accent: .mint)
                    if let tiers = comp.authored?.traitThresholds, !tiers.isEmpty {
                        DashboardMetric(title: "Paliers du trait", value: tiers.map(String.init).joined(separator: " / "))
                    }
                }
            } else if meta.selection.channel == .live, meta.radar.matches(store.reference),
                      let reading = meta.radar.readings.first(where: { $0.relatedGuide == comp.comp_id }) {
                MetaObservationMetrics(entry: reading)
                Text("Archétype observé · " + reading.provider.rawValue).font(.caption2).foregroundStyle(.secondary)
            } else {
                Label("Guide Hexa · plateaux et objets", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.caption).foregroundStyle(.mint)
            }
        }
    }
}
struct MetaRoster: View {
    let keys: [String]
    let reference: ReferenceData?
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 37), spacing: 5, alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(keys, id: \.self) { key in
                let entry = reference?.champion(key: key) ?? ReferenceEntry.boardEntity(key)
                EntryIcon(entry: entry, size: 36)
                    .accessibilityHidden(false)
                    .accessibilityLabel(entry.name)
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(keys.map { reference?.champion(key: $0)?.name ?? ReferenceEntry.boardEntity($0).name }.joined(separator: ", "))
            .accessibilityIdentifier("meta-roster")
    }
}

struct UnitStrip: View {
    @GuideReference private var guideReference: ReferenceData?
    let units: [MetaUnit]
    var reference: ReferenceData? = nil
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(units) { unit in
                    let entry = (reference ?? guideReference)?.champion(key: unit.name) ?? ReferenceEntry.boardEntity(unit.name)
                    Group {
                        VStack(spacing: 4) {
                            EntryIcon(entry: entry, size: 46)
                            Text(entry.name).font(.system(size: 10)).lineLimit(2).frame(width: 53)
                            if let stars = unit.star_level { Text(String(repeating: "★", count: min(3,max(1,Int(stars))))).font(.system(size: 8)).foregroundStyle(hexaGold) }
                        }.accessibilityLabel(entry.name)
                    }
                }
            }
        }
    }
}
struct StatsStrip: View {
    let stats: MetaStats
    var sampleLabel = "Parties"
    var body: some View {
        HStack {
            metric("Place moy.", String(format: "%.2f",stats.avg_placement))
            Spacer(); metric("Top 4", String(format: "%.1f %%",stats.top_4_percent * 100))
            Spacer(); metric("Top 1", String(format: "%.1f %%",stats.top_1_percent * 100))
            Spacer(); metric(sampleLabel, stats.nb_games.formatted())
        }
    }
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(value).font(.subheadline.bold()).foregroundStyle(.white); Text(label).font(.system(size: 10)).foregroundStyle(.secondary) }
    }
}
private struct PublishedPlanSummary: View {
    let plan: PublishedMetaPlan
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let difficulty = plan.difficulty, let title = [1: "Facile", 2: "Moyenne", 3: "Difficile"][difficulty] {
                Label("Difficulté OP.GG · " + title, systemImage: "gauge.with.dots.needle.50percent")
                    .foregroundStyle(difficulty == 3 ? Color.orange : .secondary)
            }
            ForEach(plan.requirements, id: \.self) { requirement in
                Label(requirement, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
            }
            if plan.smallSample {
                Label("Petit échantillon selon OP.GG", systemImage: "chart.bar.xaxis").foregroundStyle(.orange)
            }
        }.font(.caption)
    }
}
struct ObservationCoreView: View {
    let entry: MetaObservation
    let reference: ReferenceData?
    let patch: String
    @State private var selected: SelectedGuideUnit?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(entry.title).font(.title.bold())
                Text("\(entry.provider.rawValue) · Patch \(patch)").font(.subheadline.bold()).foregroundStyle(entry.provider.color)
                Text(entry.scope ?? entry.provider.context).font(.caption).foregroundStyle(.secondary)
                MetaObservationMetrics(entry: entry)
                if let reference {
                    Panel {
                        Label("Noyau de la composition", systemImage: "hexagon").font(.headline)
                        TacticalBoard(comp: nil, board: entry.coreBoard(reference: reference)) {
                            selected = SelectedGuideUnit(id: $0)
                        }
                        Text("Champions du relevé · placement indicatif Hexa").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Le Codex du patch \(patch) est indisponible.").font(.caption).foregroundStyle(.secondary)
                }
                Text("Le plateau complet et l’équipement restent à renseigner pour ce relevé.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Link("Consulter le relevé d’origine", destination: entry.source).buttonStyle(.bordered)
            }.padding()
        }
        .environment(\.guideReference, reference)
        .background(hexaNavy).navigationTitle("Composition").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { selection in
            if let champion = reference?.champion(key: selection.id) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        EntryIcon(entry: champion, size: 70)
                        Text(champion.name).font(.title.bold())
                        Text("Set \(champion.set) · \(champion.cost) PO").font(.caption).foregroundStyle(.secondary)
                        Text(champion.description)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
                }.presentationDetents([.medium, .large])
            }
        }
    }
}

struct MetaDetail: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var meta: MetaStore
    @EnvironmentObject private var tracker: TrackerStore
    let comp: MetaComp
    var snapshot: PatchSnapshot? = nil
    var reading: MetaObservation? = nil
    @State private var stage = Stage.opening
    private var reference: ReferenceData? { snapshot?.reference ?? store.reference }
    private var provider: String { comp.publishedPlan != nil ? "OP.GG" : snapshot?.sourceName ?? meta.sourceName }
    private var positions: [MetaPosition] { comp.suggestedPublicBoard(reference: reference)?.positions ?? comp.finalBoard.positions }
    private var context: String {
        if snapshot == nil, meta.selection.channel == .pbe {
            return "PBE · " + (meta.experimental?.version ?? "—") + " · " + (comp.stats == nil ? "Plateau à tester" : provider)
        }
        let pack = snapshot?.pack ?? meta.pack
        return "Set \(pack?.set ?? "—") · Patch \(pack?.patch ?? "—") · \(comp.authored == nil ? provider : "Plan éditorial Hexa")"
    }
    private var similar: [MetaComp] {
        let units = Set(comp.units.map(\.name))
        return (snapshot?.pack.data ?? meta.comps).filter { $0.id != comp.id }.map { candidate in
            let other = Set(candidate.units.map(\.name))
            let overlap = Double(units.intersection(other).count) / Double(max(1, units.union(other).count))
            return (candidate, overlap)
        }.filter { $0.1 >= 0.5 }.sorted { $0.1 > $1.1 }.prefix(3).map { $0.0 }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text(comp.style.uppercased()).font(.caption.bold()).foregroundStyle(.mint)
                        Spacer()
                        Text("TIER " + comp.tier).font(.caption.bold()).foregroundStyle(hexaGold)
                    }
                    Text(reading?.title ?? comp.title(reference)).font(.largeTitle.bold())
                    Text(context).font(.caption).foregroundStyle(.secondary)
                }.padding(16).frame(maxWidth: .infinity, minHeight: 130, alignment: .bottomLeading)
                 .background(LineupArtwork(comp: comp, reference: reference)).clipShape(RoundedRectangle(cornerRadius: 20))
                actions
                VisualCompositionGuide(comp: comp, stage: $stage, showFinal: snapshot != nil && comp.publishedPlan == nil)
                if let reading {
                    Text(reading.provider.rawValue).font(.subheadline.bold()).foregroundStyle(reading.provider.color)
                    Text(reading.scope ?? reading.provider.context).font(.caption).foregroundStyle(.secondary)
                    MetaObservationMetrics(entry: reading)
                    Text(comp.authored == nil ? "Statistiques de l’archétype · plateau fourni par \(provider)." :
                         "Statistiques de l’archétype · plateau et objets conseillés par Hexa.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if let stats = comp.stats {
                    StatsStrip(stats: stats, sampleLabel: comp.publishedPlan == nil ? "Parties" : "Plateaux")
                    if comp.publishedPlan != nil {
                        Text("Ces résultats portent sur des plateaux recensés. Ton départ, tes objets et la concurrence changent tes chances de les atteindre.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let plan = comp.publishedPlan { publicPlan(plan) }
                personalResults
                if let plan = comp.authored {
                    Panel {
                        Label("Quand jouer ce plan", systemImage: "map").font(.headline)
                        Text(plan.conditions)
                        Text("Placement").font(.headline)
                        Text(plan.positioning)
                        Text("Plan de secours").font(.headline)
                        Text(plan.pivot)
                    }.font(.subheadline)
                } else if comp.publishedPlan == nil {
                    CompositionEvidence(comp: comp)
                }
                if comp.authored == nil, !similar.isEmpty {
                    Panel {
                        Label("Plans proches sur ce patch", systemImage: "arrow.triangle.branch").font(.headline)
                        Text("Au moins la moitié des champions sont communs sur l’ensemble des deux plateaux. Vérifie les porteurs avant de transférer tes objets.").font(.caption)
                        ForEach(similar) { option in
                            NavigationLink { MetaDetail(comp: option, snapshot: snapshot) } label: {
                                Text(option.title(reference) + " · " + option.style)
                            }
                        }
                    }
                }
                EquipmentRoster(comp: comp)
                if !positions.isEmpty && (snapshot == nil || positions.allSatisfy({ store.boardChampion("champion:" + $0.unit_api_name) != nil })) {
                    Panel {
                        Label("Mon atelier", systemImage: "hexagon").font(.headline)
                        Button("Copier le plateau final dans mon atelier") { store.copyBoard(positions) }.buttonStyle(.bordered)
                    }
                }
                if let augments = comp.augments, !augments.isEmpty {
                    Panel {
                        Text("Optimisations fréquentes").font(.headline)
                        ForEach(augments, id: \.self) { key in
                            if let augment = reference?.entries.first(where: { $0.id == "augment:" + key }) {
                                Text(augment.name).font(.subheadline.bold()); Text(augment.description).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Panel {
                    Text("Source et contexte").font(.headline)
                    if let stats = comp.stats, comp.publishedPlan != nil {
                        Text("OP.GG · \(stats.nb_games.formatted()) plateaux · \(comp.rank ?? "—")").font(.caption).foregroundStyle(.secondary)
                        if let date = snapshot?.pack.retrievedAt.flatMap(OPGGTracker.timestampDate) {
                            Text("Relevé publié le " + date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } else if let stats = comp.stats {
                        Text("\(provider) · \(comp.region ?? "WORLD") · \(comp.rank ?? "PLATINUM+") · \(stats.nb_games.formatted()) parties").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Positions et parcours proposés par Hexa.").font(.caption).foregroundStyle(.secondary)
                    }
                    if comp.stats != nil, comp.publishedPlan == nil { Text("Build des statistiques · \(comp.display_patch ?? "—")").font(.caption).foregroundStyle(.secondary) }
                    if let reading {
                        Link("Consulter le relevé \(reading.provider.rawValue)", destination: reading.source)
                    } else if provider == "Blitz" {
                        Link("Consulter la fiche originale Blitz", destination: comp.url)
                    } else if let url = comp.sourceURL, url.scheme == "https" {
                        Link("Consulter la source originale", destination: url)
                    }
                }
            }.padding()
        }.environment(\.guideReference, reference).background(hexaNavy).navigationTitle("Composition").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private var personalResults: some View {
        let pack = snapshot?.pack ?? meta.pack
        if let carry = comp.publishedPlan?.primaryUnit ?? comp.carry_units?.first,
           let name = reference?.champion(key: carry)?.name,
           let patch = pack?.patch, let set = pack?.set,
           let profile = tracker.profile {
            let matches = Array(profile.matches.filter { match in
                match.queue == 1100 && match.set.map(String.init) == set &&
                match.patch == patch && match.units.contains { $0.key == carry && $0.completeItems.count >= 2 }
            }.prefix(10))
            if !matches.isEmpty {
                Panel {
                    Label("Tes parties avec " + name, systemImage: "person.crop.circle").font(.headline)
                    Text("Classé · Patch \(patch) · \(name) avec au moins 2 objets en fin de partie")
                        .font(.caption).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(matches) { match in
                                NavigationLink { TrackedMatchView(match: match) } label: {
                                    Badge(text: "Top \(match.placement)", color: match.placement <= 4 ? .mint : .orange)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Text("La sélection se base sur le carry équipé en fin de partie.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func publicPlan(_ plan: PublishedMetaPlan) -> some View {
        let carry = plan.primaryUnit.flatMap { reference?.champion(key: $0)?.name }
        let tank = plan.frontline.flatMap { reference?.champion(key: $0)?.name }
        let reroll = comp.strategy?.type?.hasPrefix("roll_") == true
        return Panel {
            Label("Quand jouer cette compo", systemImage: "map").font(.headline)
            PublishedPlanSummary(plan: plan)
            if let level = plan.targetLevel {
                Text(reroll ? "Relance au niveau \(level) si tu as déjà plusieurs copies du carry et peu de concurrence." :
                    "Monte au niveau \(level) si tes PV et ton économie te laissent assez d’or pour améliorer le carry et la première ligne.")
            }
            if let carry { Text("Carry prioritaire · " + carry) }
            if let tank { Text("Tank prioritaire · " + tank) }
            Text(reroll ? "Si les copies manquent, garde tes unités deux étoiles et transfère les objets sur un autre carry compatible." :
                 "Si tes PV chutent, stabilise ton plateau au niveau actuel avec tes meilleures unités deux étoiles.")
                .foregroundStyle(.secondary)
        }.font(.subheadline)
    }
    private var actions: some View {
        HStack {
            Button { store.pinMeta(comp, reference: reference) } label: {
                Label(store.state.pinnedID == comp.id ? "Épinglée" : "Suivre dans Partie", systemImage: "pin.fill").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent)
            Button { store.favorite(comp.id) } label: {
                Image(systemName: store.state.favorites.contains(comp.id) ? "star.fill" : "star")
            }.buttonStyle(.bordered).accessibilityLabel("Ajouter ou retirer des favoris")
        }
    }
}


struct CompositionEvidence: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    var body: some View {
        Panel {
            Label("Préparer ce plan", systemImage: "map").font(.headline)
            if let priorities = comp.carousel_priority, !priorities.isEmpty {
                Text("Composants prioritaires selon la source").font(.subheadline.bold())
                ItemIcons(keys: Array(priorities.prefix(3)))
            }
            if let conditions = comp.play_conditions, !conditions.isEmpty {
                Text("Conditions associées aux meilleurs résultats").font(.subheadline.bold())
                ForEach(Array(conditions.prefix(5).enumerated()), id: \.offset) { _, condition in
                    if let label = conditionLabel(condition) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(label).font(.subheadline)
                            if let with = condition.avg_placement, let without = condition.avg_placement_without {
                                Text("Moyenne avec \(with, format: .number.precision(.fractionLength(2))) · sans \(without, format: .number.precision(.fractionLength(2)))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Text("Association statistique sur l’échantillon du fournisseur. Une unité améliorée peut aussi refléter une partie déjà favorable.").font(.caption2).foregroundStyle(.secondary)
            }
            if let traits = comp.traits, !traits.isEmpty {
                let names = traits.prefix(8).compactMap { trait in
                    reference?.entries.first { $0.id == "trait:" + trait.trait_api_name }?.name
                }
                if !names.isEmpty {
                    Text("Traits fréquemment observés").font(.subheadline.bold())
                    Text(names.joined(separator: " · ")).font(.caption)
                }
            }
            Text("Positionnement").font(.subheadline.bold())
            Text("Place les unités défensives face aux premières menaces. Sépare les porteurs lorsque les dégâts de zone punissent un regroupement. Utilise le plateau final du guide pour repérer les unités à protéger.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func conditionLabel(_ condition: MetaCondition) -> String? {
        let kind = condition.type == "unit" ? "champion" : condition.type
        guard let entry = reference?.entries.first(where: { $0.id == kind + ":" + condition.name }) else { return nil }
        if let stars = condition.unit_star_level { return entry.name + " · " + String(stars) + " ★" }
        if let count = condition.trait_min_count { return entry.name + " · palier " + String(count) }
        return entry.name
    }
}

extension MetaComp {
    var kitIDs: Set<String> {
        Set(units.flatMap { unit in ["champion:" + unit.name] + (unit.items ?? []).map { "item:" + $0 } })
    }

    func kitMatches(_ selection: Set<String>) -> Set<String> {
        selection.isEmpty ? [] : selection.intersection(kitIDs)
    }
}

private struct KitMatch {
    let comp: MetaComp
    let shared: Set<String>
}

private struct KitIcons: View {
    let ids: Set<String>
    let reference: ReferenceData?
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(ids.sorted(), id: \.self) { id in
                    if let entry = reference?.entries.first(where: { $0.id == id }) {
                        EntryIcon(entry: entry, size: 27).accessibilityHidden(false).accessibilityLabel(entry.name)
                    }
                }
            }
        }
    }
}

private struct StartingKitPicker: View {
    let feed: OPGGMetaSnapshot
    let reference: ReferenceData
    @Binding var selection: Set<String>
    @State private var kind = "champion"
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss
    private var choices: [ReferenceEntry] {
        let ids = Set(feed.pack.data.flatMap(\.kitIDs))
        return reference.entries.filter {
            $0.kind == kind && ids.contains($0.id) && (query.isEmpty || $0.name.localizedStandardContains(query))
        }.sorted { ($0.cost, $0.name) < ($1.cost, $1.name) }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Type", selection: $kind) {
                    Text("Champions").tag("champion")
                    Text("Objets terminés").tag("item")
                }.pickerStyle(.segmented)
                if !selection.isEmpty {
                    HStack {
                        KitIcons(ids: selection, reference: reference)
                        Button("Effacer") { selection.removeAll() }
                    }
                }
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 12) {
                        ForEach(choices) { entry in
                            Button {
                                if selection.contains(entry.id) { selection.remove(entry.id) }
                                else { selection.insert(entry.id) }
                            } label: {
                                VStack(spacing: 6) {
                                    EntryIcon(entry: entry, size: 52)
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(selection.contains(entry.id) ? Color.mint : Color.clear, lineWidth: 3))
                                        .overlay(alignment: .topTrailing) {
                                            if selection.contains(entry.id) {
                                                Image(systemName: "checkmark.circle.fill").foregroundStyle(hexaNavy, .mint).offset(x: 4, y: -4)
                                            }
                                        }
                                    Text(entry.name).font(.caption2.bold()).lineLimit(2, reservesSpace: true)
                                }.padding(.top, 5)
                            }.buttonStyle(.plain).accessibilityIdentifier("kit-" + entry.id)
                                .accessibilityAddTraits(selection.contains(entry.id) ? .isSelected : [])
                        }
                    }
                }
                Button { dismiss() } label: {
                    Text("Voir les compositions").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
                }.buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(hexaNavy)
                    .accessibilityIdentifier("kit-apply")
            }.padding(.horizontal).background(hexaNavy).navigationTitle("Mon départ")
                .navigationBarTitleDisplayMode(.inline).searchable(text: $query, prompt: "Rechercher")
                .onChange(of: kind) { _, _ in query = "" }
        }
    }
}

struct LineupArtwork: View {
    let comp: MetaComp
    let reference: ReferenceData?
    private var portrait: ReferenceEntry? {
        (comp.publishedPlan?.primaryUnit ?? comp.carry_units?.first).flatMap { reference?.champion(key: $0) }
    }
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [hexaNavy, Color.teal.opacity(0.55)], startPoint: .bottomLeading, endPoint: .topTrailing)
                if let url = portrait?.splashURL ?? portrait?.imageURL {
                    AsyncImage(url: URL(string: url)) { image in
                        image.resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
                    } placeholder: { Color.clear }
                }
                LinearGradient(colors: [hexaNavy.opacity(0.94), hexaNavy.opacity(0.1)], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, hexaNavy.opacity(0.94)], startPoint: .top, endPoint: .bottom)
            }.frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }.accessibilityHidden(true)
    }
}

struct RankedLineup: View {
    let comp: MetaComp
    let reference: ReferenceData?
    let rank: Int
    var match: String? = nil
    private var accent: Color { comp.isDuo ? duoTint : .mint }
    private var carry: MetaUnit? { comp.units.first { $0.name == comp.publishedPlan?.primaryUnit } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LineupArtwork(comp: comp, reference: reference)
                LinearGradient(colors: [accent.opacity(0.20), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(String(format: "%02d", rank)).font(.system(size: rank == 1 ? 36 : 20, weight: .black, design: .rounded)).italic()
                        Text(match ?? comp.style.uppercased()).font(.caption.bold()).tracking(1).foregroundStyle(accent)
                        Spacer()
                        if comp.tier != "—" {
                            Text(comp.tier).font(.headline.weight(.black)).foregroundStyle(hexaNavy)
                                .frame(width: 34, height: 36).background(hexaGold, in: Hexagon())
                                .accessibilityLabel("Tier " + comp.tier)
                        }
                    }
                    if rank == 1 { Spacer(minLength: 25) }
                    Text(comp.title(reference)).font(rank == 1 ? .title.bold() : .title3.bold())
                        .shadow(color: .black, radius: 5).multilineTextAlignment(.leading)
                    HStack(spacing: 5) {
                        if let carry {
                            if let entry = reference?.champion(key: carry.name) {
                                EntryIcon(entry: entry, size: 29)
                                Text(entry.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            ForEach(Array((carry.items ?? []).prefix(3).enumerated()), id: \.offset) { _, key in
                                if let item = reference?.entries.first(where: { $0.id == "item:" + key }) {
                                    EntryIcon(entry: item, size: 25).accessibilityHidden(false).accessibilityLabel(item.name)
                                }
                            }
                        }
                        Spacer(minLength: 3)
                        Image(systemName: "arrow.right.circle.fill").font(.title2).foregroundStyle(accent)
                    }
                }.padding(.horizontal, 15).padding(.vertical, 12)
            }.fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                GeometryReader { geo in
                    let size = min(43, max(1, (geo.size.width + 3) / CGFloat(max(1, comp.units.count)) - 3))
                    HStack(spacing: 3) {
                        ForEach(comp.units) { unit in
                            let entry = reference?.champion(key: unit.name) ?? ReferenceEntry.boardEntity(unit.name)
                            EntryIcon(entry: entry, size: size)
                                .overlay(alignment: .bottom) {
                                    if unit.star_level == 3 {
                                        Text("★★★").font(.system(size: 8)).foregroundStyle(hexaGold)
                                            .background(.black.opacity(0.8), in: Capsule())
                                    }
                                }.accessibilityHidden(false).accessibilityLabel(entry.name)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }.frame(height: 43)
                if let stats = comp.stats { LineupMetrics(stats: stats, duo: comp.isDuo) }
                if let plan = comp.publishedPlan {
                    if comp.isDuo {
                        if plan.smallSample { Label("Moins de 100 plateaux", systemImage: "chart.bar").font(.caption).foregroundStyle(.orange) }
                    } else { PublishedPlanSummary(plan: plan) }
                }
            }.padding(.horizontal, 14).padding(.vertical, 12)
        }
        .foregroundStyle(.white)
        .background(Color(red: 0.062, green: 0.087, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(accent.opacity(rank == 1 ? 0.5 : 0.12)))
    }
}

struct LineupMetrics: View {
    let stats: MetaStats
    let duo: Bool
    var body: some View {
        HStack(spacing: 6) {
            metric("Top 4", stats.top_4_percent.formatted(.percent.precision(.fractionLength(1))), duo ? duoTint : .mint)
            Spacer(minLength: 0)
            metric(duo ? "Victoire" : "Top 1", stats.top_1_percent.formatted(.percent.precision(.fractionLength(1))), hexaGold)
            Spacer(minLength: 0)
            metric("Moyenne", stats.avg_placement.formatted(.number.precision(.fractionLength(2))), .white)
            Spacer(minLength: 0)
            metric("Plateaux", stats.nb_games.formatted(), .white)
        }
    }
    private func metric(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.66)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}
