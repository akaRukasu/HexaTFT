import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct GuidesView: View {
    @EnvironmentObject private var store: Store
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var importing = false
    private var filtered: [Guide] {
        store.guides.filter {
            (!favoritesOnly || store.state.favorites.contains($0.id)) &&
            (query.isEmpty || ($0.name + " " + $0.style + " " + $0.tags.joined(separator: " ")).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack { Badge(text: "COMPAGNON PC → IPHONE"); Spacer() }
                Text("Un plan.\nPlusieurs chemins.").font(.largeTitle.bold())
                if let catalogue = store.catalogue {
                    Panel {
                        Label(catalogue.isDemo ? "Plans pédagogiques" : "Catalogue importé", systemImage: "info.circle")
                            .font(.headline).foregroundStyle(.mint)
                        Text(catalogue.isDemo ? "Ces exemples expliquent des styles de jeu. Ils ne représentent pas les compos méta du patch actuel." : "Source : \(catalogue.source)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("\(catalogue.patch) · Mis à jour le \(catalogue.updatedAt)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle("Mes favoris", isOn: $favoritesOnly)
                ForEach(filtered) { guide in
                    NavigationLink { GuideDetail(guide: guide) } label: {
                        Panel {
                            HStack {
                                Badge(text: guide.style)
                                Spacer()
                                Image(systemName: store.state.favorites.contains(guide.id) ? "star.fill" : "chevron.right")
                            }
                            Text(guide.name).font(.title2.bold()).foregroundStyle(.primary)
                            Text(guide.summary).font(.subheadline).foregroundStyle(.secondary)
                            Text("\(guide.difficulty) · 6 étapes").font(.caption).foregroundStyle(.mint)
                        }
                    }.buttonStyle(.plain)
                }
                if filtered.isEmpty { ContentUnavailableView.search(text: query) }
            }.padding()
        }
        .navigationTitle("Hexa").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Un plan, un style…")
        .toolbar { Button { importing = true } label: { Image(systemName: "square.and.arrow.down") }.accessibilityLabel("Importer un catalogue JSON") }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result { case .success(let url): store.importCatalogue(url); case .failure(let error): store.error = error.localizedDescription }
        }
    }
}

struct GuideDetail: View {
    @EnvironmentObject private var store: Store
    let guide: Guide
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Badge(text: guide.style)
                Text(guide.name).font(.largeTitle.bold())
                Text(guide.summary).foregroundStyle(.secondary)
                Button { store.pin(guide) } label: {
                    Label(store.pinned?.id == guide.id ? "Plan épinglé dans Partie" : "Épingler dans Partie", systemImage: "pin.fill")
                        .frame(maxWidth: .infinity).padding(8)
                }.buttonStyle(.borderedProminent)
                Panel {
                    Text("Objets : principes").font(.headline)
                    ForEach(guide.itemNotes, id: \.self) { Text("• " + $0).font(.subheadline) }
                }
                Panel {
                    Text("Placement : principes").font(.headline)
                    ForEach(guide.positioning, id: \.self) { Text("• " + $0).font(.subheadline) }
                }
                ForEach(guide.phases) { PhasePanel(phase: $0) }
            }.padding()
        }
        .navigationTitle("Fiche de jeu").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { store.favorite(guide.id) } label: { Image(systemName: store.state.favorites.contains(guide.id) ? "star.fill" : "star") }
                .accessibilityLabel("Ajouter ou retirer des favoris")
        }
    }
}

struct PhasePanel: View {
    let phase: Phase
    var body: some View {
        Panel {
            HStack { Badge(text: phase.stage.rawValue); Text(phase.stage.title).font(.headline) }
            Text(phase.objective).font(.title3.weight(.semibold))
            Label(phase.level, systemImage: "arrow.up.right").font(.subheadline)
            Label(phase.economy, systemImage: "circle.circle").font(.subheadline).foregroundStyle(.yellow)
            Divider()
            ForEach(phase.options, id: \.self) { Text("• " + $0).font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

struct CompanionView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var meta: MetaStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var stayAwake = false
    @State private var active = false
    @State private var frozen: MetaComp?
    @State private var frozenReference: ReferenceData?
    private var composition: MetaComp? {
        if let frozen { return frozen }
        if let id = store.state.pinnedID, id.hasPrefix("duo:") {
            return meta.doubleUp?.comps.first { $0.id == id }
        }
        return (meta.comps + meta.editorialComps).first { $0.id == store.state.pinnedID }
    }
    private func updateIdleTimer() { UIApplication.shared.isIdleTimerDisabled = active && stayAwake && scenePhase == .active }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if composition == nil { PatchPicker() }
                if let composition {
                    let ref = frozenReference ?? (composition.isDuo ? meta.doubleUp?.reference : meta.reference)
                    HStack(spacing: 10) {
                        if let key = composition.publishedPlan?.primaryUnit ?? composition.carry_units?.first,
                           let entry = ref?.champion(key: key) {
                            EntryIcon(entry: entry, size: 50).clipShape(Hexagon())
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(composition.isDuo ? "DOUBLE UP  /  TOPMETA" : "MON PLATEAU")
                                .font(.caption2.bold()).tracking(1.5).foregroundStyle(composition.isDuo ? duoTint : .mint)
                            Text(composition.title(ref)).font(.headline).fixedSize(horizontal: false, vertical: true)
                            if frozen != nil { Text("Guide figé pour cette session").font(.caption).foregroundStyle(hexaGold) }
                        }
                        Spacer(minLength: 0)
                        Button {
                            if frozen == nil { frozen = composition; frozenReference = ref }
                            else { frozen = nil; frozenReference = nil }
                        } label: {
                            Image(systemName: frozen == nil ? "lock.open" : "lock.fill").frame(width: 44, height: 44)
                                .background(hexaGold.opacity(0.10), in: Circle())
                        }.accessibilityLabel(frozen == nil ? "Figer le guide" : "Actualiser le guide")
                            .accessibilityIdentifier("session-freeze-guide")
                    }
                    VisualCompositionGuide(comp: composition, stage: Binding(get: { store.state.stage }, set: { store.setStage($0) }), playing: true)
                        .environment(\.guideReference, ref)
                        .id(composition.id)
                    SessionPracticeCard()
                    EquipmentRoster(comp: composition)
                        .environment(\.guideReference, ref)
                    if composition.isDuo {
                        if let feed = meta.doubleUp, let current = feed.comps.first(where: { $0.id == composition.id }) {
                            NavigationLink("Comparer avec mon binôme") { DuoDetail(comp: current, feed: feed) }.buttonStyle(.bordered)
                        }
                    } else {
                        NavigationLink(composition.stats == nil ? "Guide complet" : "Guide complet et statistiques") { MetaDetail(comp: composition) }.buttonStyle(.bordered)
                    }
                    Toggle("Garder l’écran allumé ici", isOn: $stayAwake)
                    PatchPicker()
                } else if let pinned = store.state.pinnedID,
                          let archived = meta.archives.first(where: { $0.pack.data.contains(where: { $0.id == pinned }) ||
                              ($0.pack.patch == "18.6" && LiveGuideCatalogue.guides.contains(where: { $0.id == pinned })) }) {
                    Panel {
                        Label(store.state.pinnedName ?? "Composition épinglée", systemImage: "pin.fill").font(.headline)
                        Text("Ce guide est disponible dans le patch \(archived.pack.patch ?? "archivé").").font(.subheadline)
                        Button("Ouvrir le patch du guide") { meta.select(.archives, archiveID: archived.id) }
                    }
                } else if let guide = store.pinned {
                    Text(guide.name).font(.largeTitle.bold())
                    Text("Choisis l’étape à consulter. Le contenu est celui du guide, sans analyse de ta partie.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 85))], spacing: 10) {
                        ForEach(Stage.allCases) { stage in
                            Button { store.setStage(stage) } label: {
                                Text(stage.rawValue).font(.title3.monospacedDigit().bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
                            }.buttonStyle(.bordered).tint(stage == store.state.stage ? .mint : .gray)
                                .accessibilityAddTraits(stage == store.state.stage ? .isSelected : [])
                        }
                    }
                    if let phase = guide.phase(at: store.state.stage) { PhasePanel(phase: phase) }
                    NavigationLink("Voir le guide complet") { GuideDetail(guide: guide) }.buttonStyle(.bordered)
                    Toggle("Garder l’écran allumé ici", isOn: $stayAwake)
                    Text("L’étape sélectionnée et le plan épinglé sont sauvegardés sur cet iPhone.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    SessionPracticeCard()
                    Text("Choisir mon plan de partie").font(.title2.bold())
                    if meta.selection.channel == .live, let feed = meta.currentPublicMeta {
                        Text("Patch " + (feed.pack.patch ?? "—") + " · " + feed.scope).font(.caption).foregroundStyle(.secondary)
                        let candidates = feed.pack.data.sorted { ($0.stats?.top_4_percent ?? 0) > ($1.stats?.top_4_percent ?? 0) }
                        ForEach(candidates) { comp in
                            Panel {
                                Text(comp.title(meta.reference)).font(.headline)
                                MetaRoster(keys: comp.units.map(\.name), reference: meta.reference)
                                if let stats = comp.stats {
                                    Text("Top 4 dans " + stats.top_4_percent.formatted(.percent.precision(.fractionLength(1))) +
                                        " · " + stats.nb_games.formatted() + " plateaux").font(.caption)
                                }
                                Button("Suivre cette composition") { store.pinMeta(comp, reference: meta.reference) }.buttonStyle(.bordered)
                            }
                        }
                    } else {
                        ContentUnavailableView("Aucun plan sélectionné", systemImage: "pin",
                            description: Text("Ouvre un guide dans Méta et touche Suivre dans Partie."))
                    }
                }
            }.padding()
        }.background(hexaNavy).navigationTitle("Partie").navigationBarTitleDisplayMode(.inline)
        .toolbar(composition == nil ? .visible : .hidden, for: .navigationBar)
        .onAppear { active = true; updateIdleTimer() }
        .onDisappear { active = false; updateIdleTimer() }
        .onChange(of: stayAwake) { _, _ in updateIdleTimer() }
        .onChange(of: scenePhase) { _, _ in updateIdleTimer() }
        .onChange(of: store.state.pinnedID) { _, _ in frozen = nil; frozenReference = nil }
    }
}
