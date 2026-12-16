import SwiftUI

extension ReferenceData {
    func champion(key: String) -> ReferenceEntry? {
        entries.first { $0.id == "champion:" + key }
    }
}

private struct GuideReferenceKey: EnvironmentKey {
    static let defaultValue: ReferenceData? = nil
}

extension EnvironmentValues {
    var guideReference: ReferenceData? {
        get { self[GuideReferenceKey.self] }
        set { self[GuideReferenceKey.self] = newValue }
    }
}

@propertyWrapper struct GuideReference: DynamicProperty {
    @Environment(\.guideReference) private var selected
    @EnvironmentObject private var store: Store

    @MainActor var wrappedValue: ReferenceData? { selected ?? store.reference }
}

struct SelectedGuideUnit: Identifiable { let id: String }
struct VisualCompositionGuide: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    @Binding var stage: Stage
    let playing: Bool
    @State private var collected = Set<String>()
    @State private var mode: String
    @State private var level = "6"
    @State private var option = 0
    @State private var selected: SelectedGuideUnit?
    @State private var progression: OPGGProgression?

    init(comp: MetaComp, stage: Binding<Stage>, showFinal: Bool = false, playing: Bool = false) {
        self.playing = playing
        self.comp = comp
        _stage = stage
        _mode = State(initialValue: showFinal ? "Final" : "Stades")
    }

    private var levels: [String] {
        if let progression { return progression.levels.keys.sorted().map(String.init) }
        return (comp.variations?.levels?.keys.map { $0 } ?? []).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }
    private var activeLevel: String { levels.contains(level) ? level : levels.first ?? level }
    private var isTraitDraft: Bool { comp.authored?.traitThresholds != nil }
    private var boards: [GuideBoard] {
        switch mode {
        case "Final": return [comp.suggestedPublicBoard(reference: reference) ?? comp.finalBoard]
        case "Niveaux":
            if let progression, let level = Int(activeLevel), let board = progression.levels[level] { return [board] }
            let variants = comp.guideBoards(level: activeLevel)
            return variants.isEmpty ? [comp.suggestedPublicBoard(reference: reference) ?? comp.finalBoard] : variants
        default:
            if let step = progression?.steps[stage] { return [step.board] }
            if comp.publishedPlan != nil { return [comp.suggestedPublicBoard(reference: reference) ?? comp.finalBoard] }
            return comp.guideBoards(stage: stage)
        }
    }
    private var board: GuideBoard? { boards.indices.contains(option) ? boards[option] : boards.first }
    private var previous: GuideBoard? {
        guard mode == "Stades", let index = Stage.allCases.firstIndex(of: stage), index > 0 else { return nil }
        let previousStage = Stage.allCases[index - 1]
        if let progression { return progression.steps[previousStage]?.board }
        if comp.publishedPlan != nil { return nil }
        return comp.guideBoards(stage: previousStage).first
    }
    private var progressionKey: String {
        let units = comp.units.map { $0.name + ":" + ($0.items ?? []).joined(separator: ",") }.joined(separator: "|")
        return [comp.id, comp.display_patch ?? "", comp.strategy?.type ?? "", reference?.version ?? "", reference?.retrievedAt ?? "",
                comp.publishedPlan?.primaryUnit ?? "", comp.publishedPlan?.frontline ?? "",
                String(comp.publishedPlan?.targetLevel ?? 0), units].joined(separator: "/")
    }
    private var transfers: [String: String] {
        guard let board else { return [:] }
        var targets = board.itemTargets
        if mode == "Stades", let previous {
            for (holder, target) in previous.itemTargets where board.keys.contains(target) { targets[holder] = target }
        }
        return targets
    }
    var body: some View {
        VStack(alignment: .leading, spacing: playing ? 9 : 14) {
            HStack {
                Label("Guide visuel", systemImage: "hexagon.fill").font(playing ? .subheadline.bold() : .title2.bold())
                Spacer()
                Text(comp.style).font(.caption.bold()).foregroundStyle(hexaGold)
            }
            Picker("Parcours du plateau", selection: $mode) {
                ForEach(["Stades", "Niveaux", "Final"], id: \.self) {
                    Text(isTraitDraft && $0 == "Niveaux" ? "Noyaux" : $0).tag($0)
                }
            }.pickerStyle(.segmented).accessibilityIdentifier("guide-mode")
            if comp.publishedPlan != nil, mode != "Final", !playing {
                Text(comp.isDuo ? "Étapes Hexa · plateau final Double Up de TopMETA" : "Étapes et placements proposés par Hexa · équipe finale OP.GG").font(.caption).foregroundStyle(.secondary)
            }
            if mode == "Stades" { VisualTimeline(stage: $stage) }
            if mode == "Niveaux" {
                if levels.isEmpty { Text("Niveaux indisponibles · équipe finale").font(.caption).foregroundStyle(hexaGold) }
                else { levelPicker }
            }
            if let board {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(mode == "Final" || board.isFinal ? "Plateau cible" :
                                 mode == "Niveaux" ? (isTraitDraft ? "Noyau de " + activeLevel + " unités" : "Niveau " + activeLevel) : stage.title)
                                .font(.title3.bold())
                                .accessibilityIdentifier("guide-board-title")
                            if mode == "Stades", let step = progression?.steps[stage] {
                                Text("Stade \(stage.rawValue) · niveau \(step.level)").font(.subheadline.bold()).foregroundStyle(hexaGold)
                                    .accessibilityIdentifier("guide-stage-level")
                            }
                            let champions = board.units.filter { reference?.champion(key: $0.name) != nil }.count
                            let summons = board.units.count - champions
                            Text("\(champions) champions" + (summons > 0 ? " · \(summons) invocations" : "") + " · touche un portrait").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if boards.count > 1 {
                            Picker("Variante", selection: $option) {
                                ForEach(boards.indices, id: \.self) { Text("Option \($0+1)").tag($0) }
                            }.pickerStyle(.menu).accessibilityIdentifier("guide-variant")
                        }
                    }
                    if mode == "Stades", comp.publishedPlan != nil, progression?.steps[stage] == nil, stage != .end {
                        Text("Étape indisponible pour ce catalogue. Voici l’équipe finale publiée.").font(.caption).foregroundStyle(hexaGold)
                    }
                    if board.positions.isEmpty {
                        Label("Placement non fourni pour ce plateau", systemImage: "info.circle").font(.subheadline)
                        UnitStrip(units: board.units)
                    } else {
                        TacticalBoard(comp: comp, board: board, newUnits: board.keys.subtracting(previous?.keys ?? board.keys)) { selected = SelectedGuideUnit(id: $0) }
                    }
                    if playing && mode == "Stades" {
                        let next = Stage.allCases.drop(while: { $0 != stage }).dropFirst().first
                        if let next, let target = progression?.steps[next] {
                            let additions = target.board.units.filter { !board.keys.contains($0.name) }
                            Button { stage = next } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("À préparer · \(next.rawValue)").font(.subheadline.bold())
                                        Text("Niveau \(target.level)").font(.caption)
                                    }
                                    Spacer()
                                    ForEach(Array(additions.prefix(4))) { unit in
                                        if let entry = reference?.champion(key: unit.name) {
                                            EntryIcon(entry: entry, size: 30).accessibilityHidden(false).accessibilityLabel(entry.name)
                                        }
                                    }
                                    Image(systemName: "chevron.right")
                                }.padding(10).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
                            }.buttonStyle(.plain).foregroundStyle(comp.isDuo ? duoTint : .mint)
                                .accessibilityIdentifier("next-board")
                        }
                    }
                    if playing {
                        SessionChecklist(board: board, comp: comp, collected: $collected)
                    }
                    if comp.publishedPlan != nil { UnlockConditions(comp: comp, board: board) }
                    HStack(spacing: 12) {
                        Label("Nouveau", systemImage: "plus.circle.fill").foregroundStyle(.mint)
                        if !isTraitDraft { Label("Objet cible", systemImage: "circle.dashed").foregroundStyle(hexaGold) }
                    }.font(.system(size: 10))
                    if !isTraitDraft {
                        Text(comp.isDuo ? "Équipement Double Up de TopMETA · transferts proposés par Hexa." : comp.publishedPlan != nil ? "Objets cibles OP.GG. Les pointillés indiquent un objectif ou un transfert proposé par Hexa." :
                            comp.authored == nil ? "Icônes pleines pour les objets observés, pointillés pour les objets visés ou à transférer." : "Équipement conseillé. Les pointillés indiquent les objets à transférer au porteur final.").font(.caption2).foregroundStyle(.secondary)
                    }
                    if playing, let plan = comp.publishedPlan {
                        SessionLoadouts(comp: comp, plan: plan) { selected = SelectedGuideUnit(id: $0) }
                    } else if let key = comp.publishedPlan?.primaryUnit,
                       let carry = reference?.champion(key: key),
                       let unit = comp.units.first(where: { $0.name == key }) {
                        Button { selected = SelectedGuideUnit(id: key) } label: {
                            HStack(spacing: 10) {
                                EntryIcon(entry: carry, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Porteur cible").font(.caption).foregroundStyle(.secondary)
                                    Text(carry.name).font(.headline)
                                }
                                Spacer()
                                ForEach(Array((unit.items ?? []).prefix(3).enumerated()), id: \.offset) { _, item in
                                    if let entry = reference?.entries.first(where: { $0.id == "item:" + item }) {
                                        EntryIcon(entry: entry, size: 25)
                                    }
                                }
                                Image(systemName: "chevron.right").font(.caption)
                            }.padding(10).background(hexaGold.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).accessibilityLabel("Objets de " + carry.name)
                    }
                    Text(board.sourceLabel).font(.caption2).foregroundStyle(.secondary)
                    if let sample = board.sample { Text("\(sample.formatted()) plateaux / parties dans cet exemple").font(.caption2).foregroundStyle(.secondary) }
                }
                .padding(12)
                .background(RadialGradient(colors: [(comp.isDuo ? duoTint : Color.mint).opacity(0.15), .white.opacity(0.025)],
                                           center: .top, startRadius: 0, endRadius: 385), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder((comp.isDuo ? duoTint : Color.mint).opacity(0.26)))
                if let previous, mode == "Stades", previous.keys != board.keys {
                    BoardComparison(previous: previous, current: board)
                }
                if !transfers.isEmpty {
                    Panel {
                        Label("Objets à préparer et transférer", systemImage: "arrow.right.arrow.left").font(.headline)
                        ForEach(transfers.keys.sorted(), id: \.self) { holder in
                            if let target = transfers[holder] {
                                TransferPortraits(from: holder, to: target)
                                Text(board.keys.contains(target) ? "Transfère quand le nouveau porteur est prêt." : "À garder sur le porteur temporaire en attendant le champion cible.")
                                    .font(.caption).foregroundStyle(hexaGold)
                                ItemIcons(keys: comp.units.first { $0.name == target }?.items ?? [], size: 30)
                            }
                        }
                        Text("Transferts proposés par Hexa. Garde une copie de remplacement et sécurise le champion cible avant de vendre le porteur temporaire.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.accessibilityIdentifier("guide-stage-transfers")
                }
                if mode == "Stades" {
                    Panel {
                        Label("Le plan à cette étape", systemImage: "flag.checkered").font(.headline)
                        Text(progression?.advice(at: stage, comp: comp, reference: reference) ?? comp.economy(at: stage)).font(.subheadline).foregroundStyle(.secondary)
                        Text(comp.publishedPlan != nil ? "Repères Hexa · suis le stade correspondant à ta partie" :
                            comp.authored == nil ? "Repères généraux du style · plateaux observés par la source" : "Plan de jeu et plateau proposés par Hexa").font(.caption2).foregroundStyle(.secondary)
                        HStack {
                            Button { advance(-1) } label: { Label("Précédente", systemImage: "chevron.left") }.disabled(stage == Stage.allCases.first).accessibilityIdentifier("guide-previous")
                            Spacer()
                            Button { advance(1) } label: { Label("Suivante", systemImage: "chevron.right") }.disabled(stage == Stage.allCases.last).accessibilityIdentifier("guide-next")
                        }.buttonStyle(.bordered)
                    }
                    if !isTraitDraft { GuidePlaybook(comp: comp, stage: stage, board: board) }
                }
            } else {
                UnitStrip(units: comp.units)
                Text("Équipe finale · variante indisponible").font(.caption).foregroundStyle(.secondary)
            }
        }
        .onChange(of: stage) { _, _ in option = 0 }
        .onChange(of: level) { _, _ in option = 0 }
        .onChange(of: mode) { _, _ in option = 0 }
        .onChange(of: progressionKey, initial: true) { _, _ in
            progression = OPGGProgression(comp: comp, reference: reference)
        }
        .sheet(item: $selected) { selection in
            if let board { NavigationStack { ChampionEquipmentView(comp: comp, unitKey: selection.id, board: board) } }
        }
    }
    private var levelPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(levels, id: \.self) { value in
                    Button(isTraitDraft ? value + " unités" : "Niv. " + value) { level = value }
                        .buttonStyle(.bordered).tint(activeLevel == value ? hexaGold : .gray).accessibilityIdentifier("guide-level-" + value)
                }
            }
        }
    }
    private func advance(_ offset: Int) {
        guard let index = Stage.allCases.firstIndex(of: stage), Stage.allCases.indices.contains(index + offset) else { return }
        stage = Stage.allCases[index + offset]
    }
}
struct VisualTimeline: View {
    @Binding var stage: Stage
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Stage.allCases, id: \.self) { value in
                    stageButton(value)
                }
            }
        }
    }
    private func stageButton(_ value: Stage) -> some View {
        let chosen = stage == value
        let tint: Color = chosen ? hexaNavy : Color.white.opacity(0.8)
        return Button(action: { stage = value }) {
            Text(value.rawValue).font(.subheadline).bold().monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(chosen ? Color.mint : Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .foregroundColor(tint)
        .accessibilityIdentifier("guide-stage-" + value.rawValue)
        .accessibilityLabel(Text("Stade " + value.rawValue + ", " + value.title))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct TacticalBoard: View {
    let comp: MetaComp?
    let board: GuideBoard
    var newUnits: Set<String> = []
    let select: (String) -> Void
    var body: some View {
        VStack(spacing: 6) {
            Label("ADVERSAIRE", systemImage: "arrow.up").font(.system(size: 9, weight: .bold)).tracking(2).foregroundStyle(.secondary)
            GeometryReader { geometry in
                let width = min(45, max(1, (geometry.size.width - 22) / 7.5))
                VStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 3) {
                            ForEach(0..<7, id: \.self) { col in
                                let position = board.positions.first { $0.board_position == row * 7 + col }
                                TacticalCell(comp: comp, board: board, unitKey: position?.unit_api_name, width: width, isNew: position.map { newUnits.contains($0.unit_api_name) } ?? false, select: select)
                            }
                        }.offset(x: row.isMultiple(of: 2) ? 0 : width / 2)
                    }
                }
                .frame(width: width * 7.5 + 18, alignment: .leading)
                .frame(maxWidth: .infinity)
            }.frame(height: 305)

        }
    }
}
struct TacticalCell: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp?
    let board: GuideBoard
    let unitKey: String?
    let width: CGFloat
    let isNew: Bool
    let select: (String) -> Void
    private var entry: ReferenceEntry? { unitKey.map { reference?.champion(key: $0) ?? ReferenceEntry.boardEntity($0) } }
    var body: some View {
        VStack(spacing: 3) {
            if let key = unitKey, let entry {
                Button { select(key) } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            EntryIcon(entry: entry, size: width).frame(height: width * 0.99).clipShape(Hexagon())
                            Hexagon().stroke((comp?.carry_units ?? []).contains(key) ? hexaGold : .white.opacity(0.3), lineWidth: 1.5)
                            if isNew { Image(systemName: "plus.circle.fill").font(.system(size: 11)).foregroundStyle(.mint).background(hexaNavy, in: Circle()).offset(x: 2, y: -2) }
                        }.frame(height: width * 0.99)
                        Text(entry.name).font(.system(size: 8, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        if let comp { MicroItems(loadout: comp.loadout(for: key, on: board), width: width) }
                    }.frame(width: width)
                }.buttonStyle(.plain).accessibilityIdentifier("board-unit-" + key)
                    .accessibilityLabel("\(entry.name), \(comp == nil ? "voir le champion" : "voir les objets")")
            } else {
                Hexagon().fill(.black.opacity(0.22)).overlay(Hexagon().stroke(.white.opacity(0.16))).frame(width: width, height: width * 0.99)
                Color.clear.frame(width: width, height: 25)
            }
        }.frame(width: width, height: 74, alignment: .top)
    }
}
struct MicroItems: View {
    @GuideReference private var reference: ReferenceData?
    let loadout: ChampionLoadout
    let width: CGFloat
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<3, id: \.self) { index in
                if loadout.items.indices.contains(index), let item = reference?.entries.first(where: { $0.id == "item:" + loadout.items[index] }) {
                    EntryIcon(entry: item, size: (width - 2) / 3)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(hexaGold.opacity(loadout.isProjected ? 0.8 : 0), style: StrokeStyle(lineWidth: 1, dash: [2, 1])))
                } else { RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.055)).frame(width: (width - 2)/3, height: (width - 2)/3) }
            }
        }.frame(height: (width - 2)/3)
    }
}
struct BoardComparison: View {
    let previous: GuideBoard
    let current: GuideBoard
    var body: some View {
        Panel {
            Label("Ce qui change sur le plateau", systemImage: "arrow.triangle.swap").font(.headline)
            let added = current.units.filter { !previous.keys.contains($0.name) }
            let removed = previous.units.filter { !current.keys.contains($0.name) }
            if !added.isEmpty { Text("+ Entrent dans cet exemple").font(.caption.bold()).foregroundStyle(.mint); UnitStrip(units: added) }
            if !removed.isEmpty { Text("− Sortent de cet exemple").font(.caption.bold()).foregroundStyle(.orange); UnitStrip(units: removed) }
            Text(previous.isSuggestedProgression || current.isSuggestedProgression ?
                 "Transition proposée par Hexa. Remplace les unités quand tu as trouvé et amélioré les nouveaux porteurs." :
                 "Comparaison de deux exemples de plateaux, pour visualiser les différences.").font(.caption2).foregroundStyle(.secondary)
        }
    }
}
struct EquipmentRoster: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    @State private var selected: SelectedGuideUnit?
    private var units: [MetaUnit] { comp.units.filter { !($0.items ?? []).isEmpty }.sorted { (comp.carry_units ?? []).contains($0.name) && !(comp.carry_units ?? []).contains($1.name) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Équiper chaque champion", systemImage: "shield.lefthalf.filled").font(.title2.bold())
            Text("Touche un portrait pour voir ses remplaçants, ses objets de secours et ses recettes.").font(.subheadline).foregroundStyle(.secondary)
            ForEach(units) { unit in
                Button { selected = SelectedGuideUnit(id: unit.name) } label: {
                    Panel {
                        HStack(spacing: 12) {
                            if let entry = reference?.champion(key: unit.name) { EntryIcon(entry: entry, size: 58) }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(reference?.champion(key: unit.name)?.name ?? unit.name).font(.headline)
                                Text((comp.carry_units ?? []).contains(unit.name) ? "Carry · équipement cible" : "Porteur · équipement cible").font(.caption).foregroundStyle(hexaGold)
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(hexaGold)
                        }
                        ItemIcons(keys: unit.items ?? [], size: 38)
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("equipment-unit-" + unit.name)
            }
            let others = comp.units.filter { ($0.items ?? []).isEmpty }
            if !others.isEmpty {
                Text("Autres champions à remplacer").font(.subheadline.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68))]) {
                    ForEach(others) { unit in
                        if let entry = reference?.champion(key: unit.name) {
                            Button { selected = SelectedGuideUnit(id: unit.name) } label: {
                                VStack {
                                    EntryIcon(entry: entry, size: 44)
                                    Text(entry.name).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                                }
                            }.accessibilityIdentifier("equipment-unit-" + unit.name)
                        }
                    }
                }
            }
        }.sheet(item: $selected) { selection in NavigationStack { ChampionEquipmentView(comp: comp, unitKey: selection.id, board: comp.finalBoard) } }
    }
}
struct ItemIcons: View {
    @GuideReference private var reference: ReferenceData?
    let keys: [String]
    var size: CGFloat = 36
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                if let item = reference?.entries.first(where: { $0.id == "item:" + key }) {
                    VStack(spacing: 5) { EntryIcon(entry: item, size: size); Text(item.name).font(.system(size: 10)).multilineTextAlignment(.center).lineLimit(3) }.frame(maxWidth: .infinity)
                }
            }
        }
    }
}
struct ChampionEquipmentView: View {
    @GuideReference private var reference: ReferenceData?
    @Environment(\.dismiss) private var dismiss
    let comp: MetaComp
    let unitKey: String
    let board: GuideBoard
    @State private var alternate: Int?
    private var champion: ReferenceEntry { reference?.champion(key: unitKey) ?? ReferenceEntry.boardEntity(unitKey) }
    private var plan: ChampionLoadout { comp.loadout(for: unitKey, on: board) }
    private var alternatives: [MetaUnitStats.Trio] { comp.alternativeTrios(for: plan.target, excluding: plan.items) }
    private var items: [String] { if let alternate, alternatives.indices.contains(alternate) { return alternatives[alternate].item_api_names }; return plan.items }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    EntryIcon(entry: champion, size: 74)
                    VStack(alignment: .leading, spacing: 7) { Text(champion.name).font(.title.bold()).accessibilityIdentifier("equipment-champion-title"); Text(champion.kind == "champion" ? "\(champion.cost) PO · Set \(champion.set)" : "Invocation").font(.caption).foregroundStyle(.secondary) }
                }
                if plan.isProjected {
                    Label(plan.target == unitKey ? "Équipement cible du plateau final" : "Porteur temporaire d’objets", systemImage: "circle.dashed").font(.headline).foregroundStyle(hexaGold)
                    if plan.target != unitKey { TransferPortraits(from: unitKey, to: plan.target) }
                    Text(comp.authored == nil ? "Ces objets sont un objectif du guide." : "Fabrique-les sur ce porteur puis transfère-les au champion cible.").font(.caption).foregroundStyle(.secondary)
                } else if plan.hasItems { Badge(text: comp.authored == nil ? "TRIO OBSERVÉ" : "OBJETS CONSEILLÉS", color: hexaGold) }
                SwapOptions(comp: comp, unitKey: unitKey, board: board)
                if items.isEmpty {
                    Text("Aucun équipement n’est fourni pour ce porteur à cette étape. Les autres porteurs du plateau final sont détaillés dans la fiche de composition.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ItemIcons(keys: items, size: 48)
                    Text(alternate == nil ? "Le trio de référence" : comp.authored == nil ? "Alternative observée" : "Trio de secours").font(.headline)
                    if let advice = comp.authored?.itemPlans[plan.target] {
                        Text(advice).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("La source présente ces objets comme un ensemble, sans ordre de fabrication.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(Array(items.enumerated()), id: \.offset) { index, key in
                        if let item = reference?.entries.first(where: { $0.id == "item:" + key }) { EquipmentRecipeCard(item: item, slot: index + 1) }
                    }
                }
                if !alternatives.isEmpty { alternativesSection }
                if !champion.effectText.isEmpty { Panel { Text("La compétence de \(champion.name)").font(.headline); Text(champion.effectText).font(.subheadline).foregroundStyle(.secondary) } }
                transfersSection
            }.padding()
        }.background(hexaNavy).navigationTitle("Objets du champion").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
    }
    private var alternativesSection: some View {
        Panel {
            Label(comp.authored == nil ? "Autres trios observés" : "Remplacements selon tes composants", systemImage: "arrow.triangle.swap").font(.headline)
            Button("Revenir au trio de référence") { alternate = nil }.buttonStyle(.bordered).disabled(alternate == nil)
            ForEach(Array(alternatives.enumerated()), id: \.offset) { index, trio in
                Button { alternate = index } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { Text("Alternative \(index+1)").font(.subheadline.bold()); Spacer(); if alternate == index { Image(systemName: "checkmark.circle.fill") } }
                        ItemIcons(keys: trio.item_api_names, size: 32)
                        HStack {
                            if let count = trio.nb_boards { Text("\(count.formatted()) plateaux") }
                            if let average = trio.avg_placement { Text("Moyenne \(String(format: "%.2f",average))") }
                        }.font(.caption).foregroundStyle(.secondary)
                    }.padding(10).background(alternate == index ? hexaGold.opacity(0.12) : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).accessibilityIdentifier("equipment-alternative-\(index)")
            }
            if comp.authored == nil { Text("Les trios proviennent d’échantillons différents.").font(.caption2).foregroundStyle(.secondary) }
        }
    }
    private var transfersSection: some View {
        let holders = (comp.carry_item_holders ?? []).filter { $0.end_game_carry_api_name == unitKey }
        return Group {
            if !holders.isEmpty {
                Panel {
                    Label("Avant ce carry : porteurs temporaires", systemImage: "arrow.right.arrow.left").font(.headline)
                    ForEach(Array(holders.enumerated()), id: \.offset) { _, holder in
                        ForEach(Array(holder.stats.prefix(3).enumerated()), id: \.offset) { _, candidate in TransferPortraits(from: candidate.early_game_carry_api_name, to: unitKey) }
                    }
                    Text(comp.authored == nil ? "Associations de porteurs observées par la source." : "Porteurs proposés par Hexa. Sécurise le remplaçant avant de transférer les objets.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
struct EquipmentRecipeCard: View {
    let item: ReferenceEntry
    var slot: Int? = nil
    var body: some View {
        Panel {
            HStack(spacing: 12) {
                EntryIcon(entry: item, size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    if let slot { Text("EMPLACEMENT \(slot)").font(.caption2.bold()).foregroundStyle(hexaGold) }
                    Text(item.name).font(.headline)
                    if let category = item.itemCategory { Text(category).font(.caption).foregroundStyle(.secondary) }
                }
            }
            Text(item.effectText.isEmpty ? "La source ne fournit pas d’effet détaillé." : item.effectText).font(.subheadline)
            RecipeRow(item: item)
        }.accessibilityIdentifier("equipment-recipe-" + item.id)
    }
}
struct RecipeRow: View {
    @GuideReference private var reference: ReferenceData?
    let item: ReferenceEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Fabriquer cet objet").font(.caption.bold()).foregroundStyle(hexaGold)
            if let components = item.components, !components.isEmpty {
                HStack(alignment: .center, spacing: 8) {
                    ForEach(Array(components.enumerated()), id: \.offset) { index, key in
                        if index > 0 { Text("+").foregroundStyle(hexaGold) }
                        if let component = reference?.entries.first(where: { $0.id == "item:" + key }) {
                            NavigationLink { ItemDetailView(item: component) } label: {
                                VStack(spacing: 4) { EntryIcon(entry: component, size: 32); Text(component.name).font(.system(size: 10)).multilineTextAlignment(.center) }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain)
                        }
                    }
                    Image(systemName: "arrow.right").foregroundStyle(hexaGold)
                    EntryIcon(entry: item, size: 36)
                }.padding(12).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
            } else { Text("Pas de recette de combinaison fournie pour cet objet.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
struct ItemDetailView: View {
    let item: ReferenceEntry
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 18) { EquipmentRecipeCard(item: item) }.padding() }
            .background(hexaNavy).navigationTitle("Équipement").navigationBarTitleDisplayMode(.inline)
    }
}
struct TransferPortraits: View {
    @GuideReference private var reference: ReferenceData?
    let from: String
    let to: String
    var body: some View {
        HStack(spacing: 14) {
            portrait(from); Image(systemName: "arrow.right").foregroundStyle(hexaGold); portrait(to)
        }.frame(maxWidth: .infinity)
    }
    private func portrait(_ key: String) -> some View {
        let entry = reference?.champion(key: key) ?? ReferenceEntry.boardEntity(key)
        return VStack(spacing: 5) { EntryIcon(entry: entry, size: 44); Text(entry.name).font(.caption).multilineTextAlignment(.center) }.frame(maxWidth: .infinity)
    }
}

private struct SessionChecklist: View {
    @GuideReference private var reference: ReferenceData?
    let board: GuideBoard
    let comp: MetaComp
    @Binding var collected: Set<String>
    var body: some View {
        let missing = board.units.filter { !collected.contains($0.name) }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Mon plateau", systemImage: "checkmark.circle").font(.headline)
                Spacer()
                Text("\(board.units.count - missing.count)/\(board.units.count)").monospacedDigit().foregroundStyle(.mint)
                if !collected.isEmpty {
                    Button { collected.removeAll() } label: { Image(systemName: "arrow.counterclockwise") }
                        .accessibilityLabel("Réinitialiser les champions trouvés")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 6)], spacing: 8) {
                ForEach(board.units) { unit in
                    let found = collected.contains(unit.name)
                    let entry = reference?.champion(key: unit.name) ?? ReferenceEntry.boardEntity(unit.name)
                    Button {
                        if found { collected.remove(unit.name) } else { collected.insert(unit.name) }
                    } label: {
                        VStack(spacing: 4) {
                            EntryIcon(entry: entry, size: 38)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: found ? "checkmark.circle.fill" : "plus.circle.fill")
                                        .foregroundStyle(found ? Color.mint : Color.white).background(hexaNavy, in: Circle())
                                }
                            Text(entry.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }.padding(.vertical, 5).frame(maxWidth: .infinity)
                            .background(found ? Color.mint.opacity(0.14) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain).accessibilityIdentifier("found-" + unit.name)
                        .accessibilityAddTraits(found ? .isSelected : [])
                }
            }
            if missing.isEmpty {
                Label("Équipe réunie · vérifie les objets et le placement", systemImage: "checkmark.seal.fill").foregroundStyle(.mint)
            } else {
                let key = missing.first(where: { $0.name == comp.publishedPlan?.primaryUnit })?.name ??
                    missing.first(where: { $0.name == comp.publishedPlan?.frontline })?.name ?? missing[0].name
                if let entry = reference?.champion(key: key) {
                    Text("À chercher · " + entry.name + " · \(entry.cost) PO").foregroundStyle(hexaGold)
                }
            }
        }.font(.subheadline.bold()).accessibilityElement(children: .contain)
    }
}

private struct UnlockConditions: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    let board: GuideBoard
    private var targets: [ReferenceEntry] {
        comp.units.compactMap { unit in
            guard let entry = reference?.champion(key: unit.name), entry.unlock?.isEmpty == false,
                  board.keys.contains(unit.name) || comp.publishedPlan?.primaryUnit == unit.name ||
                  board.itemTargets.values.contains(unit.name) else { return nil }
            return entry
        }
    }
    var body: some View {
        ForEach(targets) { entry in
            HStack(alignment: .top, spacing: 10) {
                EntryIcon(entry: entry, size: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Label("Débloquer " + entry.name, systemImage: "lock.open.fill").font(.subheadline.bold()).foregroundStyle(hexaGold)
                    Text((entry.unlock ?? []).joined(separator: "\n")).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(hexaGold.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

private struct SessionLoadouts: View {
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    let plan: PublishedMetaPlan
    let select: (String) -> Void
    var body: some View {
        ForEach([plan.primaryUnit, plan.frontline].compactMap { $0 }, id: \.self) { key in
            if let entry = reference?.champion(key: key), let unit = comp.units.first(where: { $0.name == key }) {
                Button { select(key) } label: {
                    HStack(spacing: 8) {
                        EntryIcon(entry: entry, size: 38)
                        VStack(alignment: .leading) {
                            Text(key == plan.primaryUnit ? "Carry cible" : "Tank cible").font(.caption).foregroundStyle(.secondary)
                            Text(entry.name).font(.headline)
                        }
                        Spacer()
                        ForEach(Array((unit.items ?? []).prefix(3).enumerated()), id: \.offset) { _, item in
                            if let icon = reference?.entries.first(where: { $0.id == "item:" + item }) {
                                EntryIcon(entry: icon, size: 26).accessibilityHidden(false).accessibilityLabel(icon.name)
                            }
                        }
                        Image(systemName: "chevron.right").font(.caption)
                    }.padding(8).background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
        }
    }
}

private struct SwapOptions: View {
    @EnvironmentObject private var meta: MetaStore
    @GuideReference private var reference: ReferenceData?
    let comp: MetaComp
    let unitKey: String
    let board: GuideBoard
    @State private var recipe: ReferenceEntry?

    private var peers: [MetaComp] {
        if comp.isDuo, let feed = meta.doubleUp, feed.reference.retrievedAt == reference?.retrievedAt {
            return feed.comps
        }
        if !comp.isDuo, comp.publishedPlan != nil, let feed = meta.currentPublicMeta,
           meta.live?.reference?.retrievedAt == reference?.retrievedAt,
           feed.pack.data.contains(where: { $0.id == comp.id }) { return feed.pack.data }
        return []
    }
    var body: some View {
        if let reference {
            let swaps = GuideAlternatives(comp: comp, key: unitKey, board: board, reference: reference, peers: peers)
            if !swaps.champions.isEmpty || !swaps.items.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Plan B", systemImage: "arrow.triangle.swap").font(.title3.bold()).foregroundStyle(.mint)
                    if !swaps.champions.isEmpty {
                        Text("Remplaçants possibles").font(.subheadline.bold())
                        ForEach(swaps.champions) { choice in
                            row(choice, price: true)
                        }
                    }
                    if !swaps.items.isEmpty {
                        Text("Objets de secours").font(.subheadline.bold())
                        ForEach(swaps.items) { choice in
                            Button { recipe = choice.entry } label: {
                                HStack { row(choice, price: false); Spacer(); Image(systemName: "chevron.right") }
                            }.buttonStyle(.plain).accessibilityIdentifier("swap-item-" + choice.id)
                        }
                    }
                    Text("Suggestions Hexa. Vérifie les paliers de traits et garde les emblèmes indispensables. Les autres compos indiquées utilisent cet objet sur le même champion.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(14).background(.mint.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                    .sheet(item: $recipe) { item in
                        NavigationStack {
                            ScrollView { EquipmentRecipeCard(item: item).padding() }
                                .navigationTitle("Objet de secours").navigationBarTitleDisplayMode(.inline)
                                .toolbar { Button("Fermer") { recipe = nil } }
                        }.environment(\.guideReference, reference)
                    }
            }
        }
    }

    private func row(_ choice: GuideAlternatives.Choice, price: Bool) -> some View {
        HStack(spacing: 10) {
            EntryIcon(entry: choice.entry, size: 37)
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.entry.name + (price ? " · \(choice.entry.cost) PO" : "")).font(.subheadline.bold())
                Text(choice.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
