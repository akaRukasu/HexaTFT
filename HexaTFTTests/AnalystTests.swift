import XCTest
@testable import HexaTFT

final class AnalystTests: XCTestCase {
    @MainActor func testIndexedCatalogueRollsToOfficialSetOnUnchangedClientBuild() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let tables = ["champions": [["key":"DA_Renekton19","name":"Renekton"]],
                      "items": [["key":"DA_InfinityEdge","name":"Lame d’infini"]]]
        let value: [String: Any] = ["status":"ready","generation":["set":19,"patch":"19.1"],
            "metadata":["currentPatch":"19.1","updatedAt":Date.now.ISO8601Format(),"sliceApplied":true],
            "filters":["tier":"ALL","region":"global","window":72],
            "comps":[["id":"tour","name":"Renekton","units":[["champion":0,"items":[0],"role":"carry"]],
                "stats":["avgPlacement":3.8,"top4Rate":0.65,"winRate":0.1,"count":123,"pickRate":0.01]]]]
        let page = try XCTUnwrap(OPGGMetaSnapshot.Page(html(["tables": tables, "value": value])))
        let meta = MetaStore(directory: dir, refreshServices: .init(latestOfficialPatch: { "19.1" },
            liveEUW: { "16.22.1" }, reference: { _ in throw DataIssue.invalid("Indisponible") }, publicMeta: { _ in page }))
        await meta.autoRefresh()
        let feed = try XCTUnwrap(meta.currentPublicMeta)
        XCTAssertEqual(feed.pack.set, "19")
        XCTAssertEqual(feed.pack.patch, "19.1")
        XCTAssertTrue(feed.scope.contains("Tous rangs"))
        XCTAssertEqual(feed.pack.data.first?.units.first?.items, ["DA_InfinityEdge"])
        XCTAssertEqual(feed.pack.data.first?.publishedPlan?.primaryUnit, "DA_Renekton19")
        XCTAssertEqual(MetaStore(directory: dir).currentPublicMeta?.pack.patch, "19.1")
    }

    @MainActor func testOfficialBaseAcceptsPublishedHotfixAndRetainsItWhenSourceLags() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var page = try rolloverPage(patch: "19.1", set: 19)
        let meta = MetaStore(directory: dir, refreshServices: .init(latestOfficialPatch: { "19.1" },
            liveEUW: { "16.23.1" }, reference: { _ in throw DataIssue.invalid("absent") }, publicMeta: { _ in page }))
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.currentPublicMeta?.pack.patch, "19.1")
        page = try rolloverPage(patch: "19.1b", set: 19)
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.currentPublicMeta?.pack.patch, "19.1b")
        page = try rolloverPage(patch: "19.1", set: 19)
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.detectedPatch, "19.1b")
        XCTAssertEqual(meta.currentPublicMeta?.pack.patch, "19.1b")
        XCTAssertFalse(OPGGMetaSnapshot.matchesOfficial("19.10b", "19.1"))
    }

    @MainActor func testInstalledCacheFollowsLivePublicationAcrossClientBuildsAndDelayedNotes() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var build = "16.24.1"
        var page = try rolloverPage(patch: "19.1c", set: 19)
        let services = MetaStore.RefreshServices(latestOfficialPatch: { "19.1" }, liveEUW: { build },
            reference: { _ in throw DataIssue.invalid("Indisponible") }, publicMeta: { _ in page })
        let previous = MetaStore(directory: dir, refreshServices: services)
        await previous.refresh(reference: nil)
        XCTAssertEqual(previous.currentPublicMeta?.pack.patch, "19.1c")
        let updated = MetaStore(directory: dir, refreshServices: services)
        build = "16.24.2"
        let url = try XCTUnwrap(Bundle.main.url(forResource: "launch-meta", withExtension: "json"))
        let seed = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: url))
        page = try XCTUnwrap(OPGGMetaSnapshot.Page(try XCTUnwrap(seed["page"])))
        await updated.autoRefresh(returningToApp: true)
        XCTAssertEqual(updated.currentPublicMeta?.pack.patch, "19.2")
        XCTAssertEqual(updated.currentPublicMeta?.pack.data.count, 43)
        XCTAssertEqual(updated.currentPublicMeta?.build, "16.24")
        let ref = try XCTUnwrap(updated.live?.reference)
        let comps = try XCTUnwrap(updated.currentPublicMeta?.pack.data)
        var withItems = 0
        var withReplacements = 0
        for comp in comps {
            let route = try XCTUnwrap(OPGGProgression(comp: comp, reference: ref))
            XCTAssertEqual(route.steps.count, Stage.allCases.count)
            let key = try XCTUnwrap(comp.publishedPlan?.primaryUnit ?? comp.units.first?.name)
            let choices = GuideAlternatives(comp: comp, key: key, board: comp.finalBoard, reference: ref, peers: comps)
            if !choices.items.isEmpty { withItems += 1 }
            if !choices.champions.isEmpty { withReplacements += 1 }
            let equipped = Set((comp.units.first { $0.name == key }?.items ?? []).map { "item:" + $0 })
            XCTAssertTrue(choices.items.allSatisfy { !equipped.contains($0.id) })
            XCTAssertTrue(choices.champions.allSatisfy { !comp.finalBoard.keys.contains(String($0.id.dropFirst(9))) })
        }
        XCTAssertGreaterThan(withItems, 0)
        XCTAssertGreaterThan(withReplacements, 0)
        print("HEXA OP.GG · alternatives sur \(withItems) porteurs et \(withReplacements) remplaçants possibles pour \(comps.count) compositions")
        page = try rolloverPage(patch: "19.3", set: 19)
        await updated.refresh(reference: nil)
        XCTAssertEqual(updated.detectedPatch, "19.3")
        page = try rolloverPage(patch: "19.1c", set: 19)
        await updated.refresh(reference: nil)
        XCTAssertEqual(MetaStore(directory: dir).currentPublicMeta?.pack.patch, "19.3")
    }

    @MainActor func testNativeLiveOPGGPageContainsUsableGuides() async throws {
        let page: OPGGMetaSnapshot.Page
        do {
            page = try await OPGGMetaSnapshot.load(audience: .global, locale: "fr")
        } catch let error as URLError where error.code == .timedOut {
            page = try await OPGGMetaSnapshot.load(audience: .global, locale: "en")
        }
        if page.isAnalyzing { throw XCTSkip("OP.GG prépare le prochain patch") }
        let euw = try await DragonFeed.liveEUW()
        let branch = euw.split(separator: ".").prefix(2).joined(separator: ".")
        let patch = try XCTUnwrap(page.publishedPatch)
        let reference = try XCTUnwrap(page.validatedRoster(branch: branch, patch: patch))
        let feed = try XCTUnwrap(page.snapshot(reference: reference, branch: branch, patch: patch))
        XCTAssertFalse(feed.pack.data.isEmpty)
        for comp in feed.pack.data {
            let route = try XCTUnwrap(OPGGProgression(comp: comp, reference: reference))
            XCTAssertEqual(route.steps.count, Stage.allCases.count)
        }
        print("HEXA OP.GG · EUW \(euw) · \(patch) · \(feed.pack.data.count) compositions · \(feed.publishedAt)")
    }

    func testNativeLiveDoubleUpHasDedicatedBoards() async throws {
        let feed: DuoFeed
        do { feed = try await DuoFeed.fetch() }
        catch is URLError { throw XCTSkip("TopMETA inaccessible depuis le simulateur") }
        XCTAssertFalse(feed.comps.isEmpty)
        XCTAssertTrue(feed.comps.allSatisfy { $0.isDuo && $0.display_patch == feed.patch })
        print("HEXA Double Up · \(feed.patch) · \(feed.comps.count) compositions · \(feed.date)")
    }

    @MainActor func testDuoRefreshMovesToNewPatchRejectsOlderPagesAndRestoresCache() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try XCTUnwrap(Bundle.main.url(forResource: "double-up", withExtension: "json"))
        let html = try JSONDecoder().decode(String.self, from: Data(contentsOf: url))
        let original = try XCTUnwrap(DuoFeed(html: html))
        var publication = original
        let store = MetaStore(directory: dir, refreshServices: .init(doubleUp: { publication }))
        await store.refreshDuo()
        XCTAssertEqual(store.doubleUp?.patch, "19.2")
        publication = try XCTUnwrap(DuoFeed(html: html.replacingOccurrences(of: #"\"19.2\""#, with: #"\"19.3\""#)))
        await store.refreshDuo(force: true)
        XCTAssertEqual(store.doubleUp?.patch, "19.3")
        publication = original
        await store.refreshDuo(force: true)
        XCTAssertEqual(store.doubleUp?.patch, "19.3")
        XCTAssertEqual(MetaStore(directory: dir).doubleUp?.patch, "19.3")
        XCTAssertNil(DuoFeed(html: html.replacingOccurrences(of: #"\"19.2\""#, with: #"\"20.1\""#)))
    }

    @MainActor func testAutomaticRefreshWaitsForPublicationAndUpgradesAfterSetChange() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var published = try rolloverPage(patch: "19.2", set: 19)
        var official = "19.2"
        var client = "16.24.1"
        let services = MetaStore.RefreshServices(latestOfficialPatch: { official }, liveEUW: { client },
            reference: { _ in throw DataIssue.invalid("En attente") }, publicMeta: { _ in published })
        let first = MetaStore(directory: dir, refreshServices: services)
        await first.autoRefresh()
        XCTAssertEqual(first.currentPublicMeta?.pack.patch, "19.2")
        official = "20.1"
        client = "17.3.1"
        let waiting = MetaStore(directory: dir, refreshServices: services)
        await waiting.autoRefresh(returningToApp: true)
        XCTAssertEqual(waiting.detectedPatch, "20.1")
        XCTAssertNil(waiting.currentPublicMeta)
        XCTAssertEqual(waiting.latestArchivedPublicMeta?.snapshot.pack.patch, "19.2")
        published = try rolloverPage(patch: "20.1", set: 20)
        let updated = MetaStore(directory: dir, refreshServices: services)
        await updated.autoRefresh(returningToApp: true)
        XCTAssertEqual(updated.currentPublicMeta?.pack.patch, "20.1")
        XCTAssertEqual(updated.currentPublicMeta?.pack.set, "20")
        XCTAssertNotNil(updated.live?.reference?.champion(key: "TFT20_Carry"))
        XCTAssertNil(updated.live?.reference?.champion(key: "TFT19_Carry"))
        published = try rolloverPage(patch: "19.2", set: 19)
        await updated.refresh(reference: nil)
        XCTAssertEqual(updated.currentPublicMeta?.pack.patch, "20.1")
    }

    func testDuoFeedUsesOnlyDoubleUpBoardsAndRejectsOtherQueues() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "double-up", withExtension: "json"))
        let html = try JSONDecoder().decode(String.self, from: Data(contentsOf: url))
        let duo = try XCTUnwrap(DuoFeed(html: html))
        XCTAssertEqual(duo.patch, "19.2")
        XCTAssertEqual(duo.comps.count, 45)
        for comp in duo.comps {
            XCTAssertTrue(comp.isDuo)
            let route = try XCTUnwrap(OPGGProgression(comp: comp, reference: duo.reference))
            XCTAssertEqual(route.steps.count, Stage.allCases.count)
            XCTAssertEqual(route.steps[.end]?.board.positions.map(\.board_position), comp.units_positions?.map(\.board_position))
            XCTAssertTrue(comp.units.allSatisfy { duo.reference.champion(key: $0.name) != nil })
        }
        XCTAssertNil(DuoFeed(html: html.replacingOccurrences(of: #"\"queue\":1160"#, with: #"\"queue\":1100"#)))
    }

    func testStalePatchLabelRequiresMatchingActiveGeneration() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "launch-meta", withExtension: "json"))
        let seed = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: url))
        let source = try XCTUnwrap(seed["page"])
        let bad = source.replacingOccurrences(of: #"\"active\":{\"artifactVersion\":\"set19-v48\""#,
                                              with: #"\"active\":{\"artifactVersion\":\"set19-v47\""#)
        XCTAssertNotEqual(source, bad)
        let page = try XCTUnwrap(OPGGMetaSnapshot.Page(bad))
        XCTAssertNil(page.validatedRoster(branch: "16.24", patch: "19.2"))
    }

    func testReleasePublicationOpensWithRealCompleteCompositions() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "launch-meta", withExtension: "json"))
        let seed = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: url))
        let page = try XCTUnwrap(OPGGMetaSnapshot.Page(try XCTUnwrap(seed["page"])))
        let patch = try XCTUnwrap(seed["patch"]), build = try XCTUnwrap(seed["build"])
        let ref = try XCTUnwrap(page.reference(branch: build, patch: patch, officialPatch: patch))
        let feed = try XCTUnwrap(page.snapshot(reference: ref, branch: build, patch: patch))
        XCTAssertEqual(feed.pack.data.count, 43, "One source board repeats a champion and is excluded")
        for comp in feed.pack.data {
            let route = try XCTUnwrap(OPGGProgression(comp: comp, reference: ref), comp.comp_id)
            for stage in Stage.allCases {
                let step = try XCTUnwrap(route.steps[stage], comp.comp_id + " · " + stage.rawValue)
                XCTAssertFalse(step.board.units.isEmpty)
                XCTAssertEqual(Set(step.board.positions.map(\.unit_api_name)), step.board.keys)
                XCTAssertEqual(Set(step.board.positions.map(\.board_position)).count, step.board.units.count)
                XCTAssertTrue(step.board.positions.allSatisfy { (0..<28).contains($0.board_position) })
                XCTAssertTrue(step.board.units.allSatisfy { ref.champion(key: $0.name)?.set == "19" })
            }
            XCTAssertEqual(route.steps[.end]?.board.keys, Set(comp.units.map(\.name)))
        }
        XCTAssertTrue(feed.pack.data.allSatisfy { !$0.units.isEmpty })
        XCTAssertTrue(feed.pack.data.contains { $0.units.contains { ($0.items ?? []).count == 3 } })
    }

    private func rolloverPage(patch: String, set: Int = 18, itemKey: String = "DA_WarmogsArmor") throws -> OPGGMetaSnapshot.Page {
        let unit: [String: Any] = ["key": set == 18 ? "DA_18_Morgana" : "TFT\(set)_Carry", "name": "Morgana", "cost": 4,
            "combatStats": ["range": 1, "health": 1100], "role": "carry", "traits": [],
            "items": [["key": itemKey]]]
        let item: [String: Any] = ["key": "DA_WarmogsArmor", "name": "Armure de Warmog", "category": "core", "description": "PV bonus"]
        let payload: [String: Any] = ["status": "ready", "generation": ["set": set, "patch": patch],
            "metadata": ["currentPatch": patch, "updatedAt": Date.now.ISO8601Format(), "sliceApplied": true],
            "filters": ["region": "global", "tier": "PLATINUM+", "window": 72],
            "champions": [unit], "items": [item], "comps": [["id": "rollover", "name": "Morgana", "units": [unit],
                "strategyLevel": 8, "stats": ["avgPlacement": 4.1, "winRate": 0.1, "top4Rate": 0.55, "count": 1234, "pickRate": 0.02]]]]
        return try XCTUnwrap(OPGGMetaSnapshot.Page(html(payload)))
    }

    @MainActor func testPatchStatsRefreshSurvivesMissingCommunityDragonBuild() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let page = try rolloverPage(patch: "18.7")
        let services = MetaStore.RefreshServices(liveEUW: { "16.23.1" }, reference: { _ in
            throw DataIssue.invalid("404")
        }, publicMeta: { _ in page })
        let meta = MetaStore(directory: dir, refreshServices: services)
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.detectedPatch, "18.7")
        XCTAssertEqual(meta.live?.pack.patch, "18.7")
        XCTAssertEqual(meta.reference?.version, "16.23.opgg")
        XCTAssertEqual(meta.currentPublicMeta?.pack.data.count, 1)
        XCTAssertNil(meta.publicMetaError)
        XCTAssertFalse(meta.hasPendingLiveBuild)
        XCTAssertEqual(MetaStore(directory: dir).currentPublicMeta?.pack.patch, "18.7")
    }

    @MainActor func testNewBuildKeepsPreviousStatsAccessibleWithTheirOriginalPatch() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bundled = try XCTUnwrap(MetaStore(directory: dir).reference)
        let old = try XCTUnwrap(rolloverPage(patch: "18.6").snapshot(reference: bundled, branch: "16.22", patch: "18.6"))
        try JSONEncoder().encode(old).write(to: dir.appendingPathComponent("opgg-meta.json"))
        let page = try rolloverPage(patch: "18.6")
        let services = MetaStore.RefreshServices(liveEUW: { "16.23.1" }, reference: { _ in
            throw DataIssue.invalid("404")
        }, publicMeta: { _ in page })
        let meta = MetaStore(directory: dir, refreshServices: services)
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.detectedPatch, "18.7")
        XCTAssertNil(meta.currentPublicMeta)
        XCTAssertTrue(meta.hasPendingLiveBuild)
        XCTAssertEqual(meta.latestArchivedPublicMeta?.snapshot.pack.patch, "18.6")
        XCTAssertTrue(meta.latestArchivedPublicMeta?.snapshot.pack.data.isEmpty == false)
        XCTAssertNotNil(meta.publicMetaCheckedAt)
        XCTAssertTrue(meta.publicMetaError?.contains("OP.GG publie encore le patch 18.6") == true)
        XCTAssertNil(page.reference(branch: "16.23", patch: "18.7"))
    }

    @MainActor func testNewBuildCanImportLatestPreviousPatchStatsWithoutAnExistingStatsCache() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let page = try rolloverPage(patch: "18.6")
        let services = MetaStore.RefreshServices(liveEUW: { "16.23.1" }, reference: { _ in
            throw DataIssue.invalid("404")
        }, publicMeta: { _ in page })
        let meta = MetaStore(directory: dir, refreshServices: services)
        await meta.refresh(reference: nil)
        XCTAssertNil(meta.currentPublicMeta)
        XCTAssertEqual(meta.detectedPatch, "18.7")
        XCTAssertEqual(meta.latestArchivedPublicMeta?.snapshot.pack.data.count, 1)
        XCTAssertEqual(meta.latestArchivedPublicMeta?.snapshot.pack.patch, "18.6")
    }

    @MainActor func testFuturePatchOutsideBundledMapWaitsForMatchingPublicationThenUpdatesOnRefresh() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let bundled = try XCTUnwrap(MetaStore(directory: dir).reference)
        let reference = ReferenceData(version: "16.24.123", source: bundled.source,
                                      retrievedAt: Date.now.ISO8601Format(), entries: bundled.entries)
        var page = try rolloverPage(patch: "18.6")
        var checks = 0
        let services = MetaStore.RefreshServices(liveEUW: { checks += 1; return "16.24.1" },
            reference: { _ in reference }, publicMeta: { _ in page })
        let meta = MetaStore(directory: dir, refreshServices: services)
        await meta.refresh(reference: nil)
        XCTAssertNil(MetaStore.patchNumber(for: "16.24", set: "18"))
        XCTAssertNil(meta.detectedPatch)
        XCTAssertNil(meta.currentPublicMeta, "The previous patch must not be relabeled with the new client build")
        page = try rolloverPage(patch: "18.8")
        await meta.refresh(reference: nil)
        XCTAssertEqual(checks, 2, "Every manual refresh must check the current EUW build")
        XCTAssertEqual(meta.detectedPatch, "18.8")
        XCTAssertEqual(meta.currentPublicMeta?.build, "16.24")
        XCTAssertEqual(meta.currentPublicMeta?.pack.patch, "18.8")
        XCTAssertNil(meta.publicMetaError)
        XCTAssertEqual(MetaStore(directory: dir).currentPublicMeta?.pack.patch, "18.8")
    }

    @MainActor func testFutureSetRequiresMatchingRosterBeforeAcceptingPublishedStats() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let reference = ReferenceData(version: "17.1.123", source: "https://raw.communitydragon.org/17.1/",
            retrievedAt: Date.now.ISO8601Format(), entries: [
                ReferenceEntry(id: "champion:TFT19_Carry", name: "Carry", kind: "champion", set: "19", cost: 4, description: "", imageURL: ""),
                ReferenceEntry(id: "item:DA_WarmogsArmor", name: "Warmog", kind: "item", set: "19", cost: 0, description: "", imageURL: "")])
        var page = try rolloverPage(patch: "18.7")
        let services = MetaStore.RefreshServices(liveEUW: { "17.1.1" }, reference: { _ in reference }, publicMeta: { _ in page })
        let meta = MetaStore(directory: dir, refreshServices: services)
        await meta.refresh(reference: nil)
        XCTAssertNil(meta.currentPublicMeta)
        page = try rolloverPage(patch: "19.1", set: 19)
        await meta.refresh(reference: nil)
        XCTAssertEqual(meta.detectedPatch, "19.1")
        XCTAssertEqual(meta.currentPublicMeta?.pack.set, "19")
        XCTAssertEqual(meta.currentPublicMeta?.pack.data.first?.units.first?.name, "TFT19_Carry")
    }

    @MainActor func testUnknownBuildWithoutMatchingReferenceDoesNotReusePreviousPatchLabel() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let page = try rolloverPage(patch: "18.6")
        let meta = MetaStore(directory: dir, refreshServices: .init(liveEUW: { "16.24.1" }, reference: { _ in
            throw DataIssue.invalid("404")
        }, publicMeta: { _ in page }))
        await meta.refresh(reference: nil)
        XCTAssertNil(meta.detectedPatch)
        XCTAssertTrue(meta.hasPendingLiveBuild)
        XCTAssertNil(meta.currentPublicMeta)
        XCTAssertEqual(meta.latestArchivedPublicMeta?.snapshot.pack.patch, "18.6")
    }

    @MainActor func testManualRefreshRetriesUnavailableReferenceAndAcceptsNewStats() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var page = try rolloverPage(patch: "18.6")
        var referenceChecks = 0
        let meta = MetaStore(directory: dir, refreshServices: .init(liveEUW: { "16.23.1" }, reference: { _ in
            referenceChecks += 1
            throw DataIssue.invalid("404")
        }, publicMeta: { _ in page }))
        await meta.refresh(reference: nil)
        XCTAssertNil(meta.currentPublicMeta)
        page = try rolloverPage(patch: "18.7")
        await meta.refresh(reference: nil)
        XCTAssertEqual(referenceChecks, 2)
        XCTAssertEqual(meta.currentPublicMeta?.pack.patch, "18.7")
    }

    @MainActor func testPublishedCompWithUnknownItemIsRejectedInsteadOfLosingItsEquipment() throws {
        let reference = try XCTUnwrap(MetaStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)).reference)
        let page = try rolloverPage(patch: "18.6", itemKey: "TFT99_UnknownItem")
        XCTAssertNil(page.snapshot(reference: reference, branch: "16.22", patch: "18.6"))
    }

    func testTacticsFallbackImportsVerifiedRankAndMatchDetails() async throws {
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW", region: "euw1"))
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "tactics-profile", withExtension: "json"))
        let payload = try String(contentsOf: url, encoding: .utf8)
        let html = "<script type='application/json' id='__NEXT_DATA__'>\n" + payload + "\n</script>"
        let profile = try await TrackerProfileSources.fetch(identity, opgg: { _ in
            throw OPGGTracker.ReadError.unreadable("Europe Ouest")
        }, tactics: { try TacticsTracker.parse(html, identity: $0) })
        XCTAssertEqual(profile.id, identity.trackerID)
        XCTAssertEqual(profile.source, TacticsTracker.source)
        XCTAssertEqual(profile.ranks.first?.lp, 71)
        XCTAssertEqual(profile.currentSet, 18)
        XCTAssertEqual(profile.matches.map(\.placement), [5, 3])
        XCTAssertEqual(profile.matches.first?.patch, "18.6")
        XCTAssertEqual(profile.matches.first?.units.first?.completeItems.count, 3)
        XCTAssertNil(profile.matches.first?.goldLeft)
        let wrong = try XCTUnwrap(RiotIdentity("Other#EUW", region: "euw1"))
        XCTAssertThrowsError(try TacticsTracker.parse(html, identity: wrong))
    }

    @MainActor func testTrackerRemembersFailedFirstConnectionAndRetriesAfterRestart() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW", region: "euw1"))
        let first = TrackerStore(directory: dir, loader: { _ in throw DataIssue.invalid("Source indisponible") })
        do { try await first.connect(identity); XCTFail("La source devait échouer") } catch { }
        XCTAssertNil(first.identity)
        XCTAssertEqual(first.pendingIdentity, identity)

        let restarted = TrackerStore(directory: dir, loader: { identity in
            RiotProfile(id: identity.trackerID, riotID: identity.riotID, region: identity.region,
                        observedAt: 100, matches: [], ranks: [], source: TacticsTracker.source)
        })
        XCTAssertEqual(restarted.pendingIdentity, identity)
        await restarted.retryConnection()
        XCTAssertEqual(restarted.identity, identity)
        XCTAssertNil(restarted.pendingIdentity)
    }

    @MainActor func testFallbackRetainsExistingDetailedMatchWhenSourcesOverlap() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let tracker = TrackerStore(directory: dir)
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW", region: "euw1"))
        let sample = try XCTUnwrap(sample().first)
        var detailed = sample
        detailed.source = "OP.GG"
        detailed.goldLeft = 23
        var fallback = sample
        fallback.source = TacticsTracker.source
        fallback.goldLeft = nil
        try tracker.saveProfile(identity)
        var first = RiotProfile(id: identity.trackerID, riotID: identity.riotID, region: identity.region,
                                observedAt: 200, matches: [detailed], ranks: [], source: "OP.GG", currentSet: 18)
        try tracker.ingest(first, for: identity)
        first.source = TacticsTracker.source
        first.observedAt = 100
        first.matches = [fallback]
        try tracker.ingest(first, for: identity)
        XCTAssertEqual(tracker.profile?.source, TacticsTracker.source)
        XCTAssertEqual(tracker.profile?.matches.first?.source, "OP.GG")
        XCTAssertEqual(tracker.profile?.matches.first?.goldLeft, 23)
    }

    func testPublicAccountWithNativeNetworking() async throws {
        let identity = try XCTUnwrap(RiotIdentity("akarukasu#1703",region:"euw1"))
        let profile = try await OPGGTracker.fetchLocalized(identity, language: "fr")
        XCTAssertEqual(profile.riotID.lowercased(),identity.riotID.lowercased())
        let active = try XCTUnwrap(profile.currentSet)
        if profile.indexedGames == 0 {
            XCTAssertTrue(profile.matches.isEmpty)
        } else {
            XCTAssertFalse(profile.matches.isEmpty)
        }
        // The account has ranked history in set 18 even during a new season's placements.
        let archive = try await OPGGTracker.fetchArchive(identity, set: 18)
        XCTAssertFalse(archive.matches.isEmpty)
        XCTAssertTrue(archive.matches.allSatisfy { $0.set == 18 && $0.queue == 1100 })
        XCTAssertTrue(profile.matches.allSatisfy { $0.set == active })
    }

    func testOPGGFrenchTextFramePrecedingProfileUsesUTF8ByteLengths() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "opgg-french-flight", withExtension: "json"))
        let payload = try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
        var scripts: [String] = []
        for part in payload {
            let array = String(decoding: try JSONSerialization.data(withJSONObject: [1, part]), as: UTF8.self)
            scripts.append("<script nonce=\"fixture\">self.__next_f.push(\(array));\n</script>")
        }
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW", region: "euw1"))
        let profile = try OPGGTracker.parse(scripts.joined(), identity: identity)
        XCTAssertEqual(profile.source, "OP.GG")
        XCTAssertEqual(profile.ranks.first?.lp, 71)
        XCTAssertEqual(profile.matches.count, 2)
        XCTAssertEqual(profile.matches.first?.placement, 5)
        XCTAssertNotNil(profile.matches.first?.goldLeft)
        let items = profile.matches.first?.units.flatMap { $0.equipment ?? [] } ?? []
        XCTAssertTrue(items.contains { $0.effect?.contains("Active") == true })
    }
    @MainActor func testConnectLoadsBeforeSavingAndReconnectsTheSameIdentityImmediately() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW",region:"euw1"))
        let source = try sample()
        var calls = 0
        let tracker = TrackerStore(directory:dir,loader: { _ in
            calls += 1
            return RiotProfile(id:"fixture",riotID:identity.riotID,region:identity.region,observedAt:Date.now.timeIntervalSince1970,
                               matches:Array(source.prefix(calls)),ranks:[],source:"OP.GG",checkedAt:.now)
        })
        try await tracker.connect(identity)
        XCTAssertEqual(tracker.profile?.matches.count,1)
        try await tracker.connect(identity)
        XCTAssertEqual(calls,2)
        XCTAssertEqual(tracker.profile?.matches.count,2)
        XCTAssertFalse(tracker.busy)
        XCTAssertEqual(TrackerStore(directory:dir).profile?.riotID,identity.riotID)
    }
    @MainActor func testFailedConnectionKeepsThePreviousAccountAndItsData() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let old = try XCTUnwrap(RiotIdentity("Old#EUW",region:"euw1"))
        let next = try XCTUnwrap(RiotIdentity("New#EUW",region:"euw1"))
        let tracker = TrackerStore(directory:dir,loader: { _ in throw DataIssue.invalid("Source indisponible") })
        try tracker.saveProfile(old)
        try tracker.ingest(RiotProfile(id:"old",riotID:old.riotID,region:old.region,observedAt:100,matches:[],ranks:[]),for:old)
        do { try await tracker.connect(next); XCTFail("La source devait échouer") } catch { }
        XCTAssertEqual(tracker.identity,old)
        XCTAssertEqual(tracker.profile?.id,"old")
        XCTAssertEqual(TrackerStore(directory:dir).profile?.id,"old")
        XCTAssertFalse(tracker.busy)
    }
    @MainActor func testCancelledRefreshDoesNotPreventImmediateForegroundRetry() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW",region:"euw1"))
        var calls = 0
        let tracker = TrackerStore(directory:dir,loader: { _ in
            calls += 1
            if calls == 1 { try await Task.sleep(for:.seconds(60)) }
            return RiotProfile(id:"fixture",riotID:identity.riotID,region:identity.region,observedAt:100,matches:[],ranks:[],checkedAt:.now)
        })
        try tracker.saveProfile(identity)
        let first = Task { await tracker.refresh(force:true) }
        for _ in 0..<1000 { if calls > 0 { break }; await Task.yield() }
        XCTAssertEqual(calls,1)
        first.cancel(); await first.value
        XCTAssertFalse(tracker.busy)
        await tracker.autoRefresh(returningToApp:true)
        XCTAssertEqual(calls,2)
        XCTAssertNotNil(tracker.profile)
    }
    func testPublicProfileAcceptsReferencedFieldsPromisesAndSerializedDates() throws {
        let data: [String:Any] = ["profile":"$@2","selectedSet":18,"queueType":"RANKED_TFT"]
        let tree: [Any] = ["$","$L9",NSNull(),["data":data]]
        let profile: [String:Any] = ["gameName":"$3","tagLine":"1703","region":"EUW1","updatedAt":"$D2026-11-17T01:38:43.540Z","ranks":"$4"]
        let rank: [String:Any] = ["queueType":"RANKED_TFT","tier":"SILVER","division":"IV","points":71,"pointsType":"LP"]
        let values: [(String,Any)] = [("1",tree),("2",profile),("3","akaRukasu"),("4",[rank])]
        var line = ""
        for (key,value) in values {
            line += key + ":" + String(decoding:try JSONSerialization.data(withJSONObject:value,options:[.fragmentsAllowed]),as:UTF8.self) + "\n"
        }
        let chunk = String(decoding:try JSONSerialization.data(withJSONObject:[1,line]),as:UTF8.self)
        let identity = try XCTUnwrap(RiotIdentity("akarukasu#1703",region:"euw1"))
        let result = try OPGGTracker.parse("<script>self.__next_f.push(\(chunk))</script>",identity:identity)
        XCTAssertEqual(result.riotID,"akaRukasu#1703")
        XCTAssertEqual(result.ranks.first?.lp,71)
        XCTAssertEqual(result.observedAt,try XCTUnwrap(OPGGTracker.timestampDate("2026-11-17T01:38:43.540Z")).timeIntervalSince1970)
        XCTAssertThrowsError(try OPGGTracker.parse("<script>self.__next_f.push(\(chunk))</script>",identity:try XCTUnwrap(RiotIdentity("Other#1703",region:"euw1"))))
    }
    private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
    private func sample() throws -> [TrackedMatch] { try fixture("analysis-sample", as: [TrackedMatch].self) }
    private func html(_ payload: [String: Any]) throws -> String {
        let tree: [Any] = ["$", "$L2", NSNull(), ["data": payload]]
        let line = "1:" + String(decoding: try JSONSerialization.data(withJSONObject: tree), as: UTF8.self) + "\n"
        let chunk = String(decoding: try JSONSerialization.data(withJSONObject: [1,line]),as:UTF8.self)
        return "<script>self.__next_f.push(\(chunk))</script>"
    }
    func testAnonymizedCorpusSeparatesSetsModesAndDuplicateMatches() throws {
        let matches = try sample()
        let report = MatchAnalyst(matches: matches + matches, set: 18)
        XCTAssertEqual(report.matches.count,30)
        XCTAssertEqual(report.summary.average,148.0/30,accuracy:0.00001)
        XCTAssertEqual(report.summary.top4,13)
        XCTAssertEqual(report.summary.bottoms,11)
        let previous = MatchAnalyst(matches:matches,set:17)
        XCTAssertEqual(previous.summary.average,140.0/30,accuracy:0.00001)
        XCTAssertEqual(previous.summary.top4,14)
        let last = MatchAnalyst(matches:matches,set:18,limit:10)
        XCTAssertEqual(last.summary.average,5.7,accuracy:0.00001)
        XCTAssertEqual(last.summary.top4,3)
        var duo = try JSONSerialization.jsonObject(with: JSONEncoder().encode(matches.first!)) as! [String:Any]
        duo["queue"] = 1160; duo["id"] = "duo"
        let differentMode = try JSONDecoder().decode(TrackedMatch.self,from:JSONSerialization.data(withJSONObject:duo))
        XCTAssertEqual(MatchAnalyst(matches: matches + [differentMode], set:18).summary.count,30)
        XCTAssertNil(MatchSummary([differentMode,matches.first!]).average)
    }
    func testCarryCohortsExcludeComponentsAndUnknownItems() throws {
        let report = MatchAnalyst(matches:try sample(),set:18)
        let morgana = try XCTUnwrap(report.cohorts.first { $0.id == "DA_18_Morgana" })
        XCTAssertEqual(morgana.improved.count,4)
        XCTAssertEqual(morgana.twoStar.count,4)
        XCTAssertTrue(morgana.threeStar.isEmpty)
        XCTAssertEqual(AnalysisSummary(matches:morgana.improved).average,3.25,accuracy:0.00001)
        XCTAssertEqual(AnalysisSummary(matches:morgana.improved).top4,4)
        XCTAssertEqual(morgana.oneStar.count,4)
        XCTAssertEqual(AnalysisSummary(matches:morgana.oneStar).average,6,accuracy:0.00001)
        XCTAssertFalse(MatchItem(key:"DA_Component_RecurveBow",name:"Arc",category:"core").isComplete)
        XCTAssertFalse(MatchItem(key:"future-item",name:"?",category:nil).isComplete)
        XCTAssertTrue(MatchItem(key:"DA_VoidStaff",name:"Void",category:"core").isComplete)
        let old = TrackedMatch.Unit(key:"test",stars:2,items:["unknown-1","unknown-2"])
        XCTAssertEqual(old.completeItems.count,0)
        XCTAssertEqual(old.unknownEquipment,2)
    }
    func testSmallSamplesHaveHonestIntervalsAndTraceableFindings() throws {
        let report = MatchAnalyst(matches:try sample(),set:18)
        for finding in report.findings {
            XCTAssertFalse(finding.evidence.isEmpty)
            XCTAssertTrue(finding.evidence.allSatisfy { $0.set == 18 && $0.queue == 1100 && $0.placement > 4 })
            XCTAssertFalse(finding.limitation.isEmpty)
        }
        let winners = Array(report.matches.filter { $0.placement <= 4 }.prefix(4))
        let interval = AnalysisSummary(matches:winners).interval
        XCTAssertEqual(interval.lowerBound,0.5101,accuracy:0.001)
        XCTAssertEqual(interval.upperBound,1,accuracy:0.00001)
        XCTAssertEqual(AnalysisSummary(matches:[]).interval,0...1)
        let (answer,_) = AnalystStore.answer("Analyse en direct",report:report)
        XCTAssertTrue(answer.contains("parties terminées"))
        let (objects,ids) = AnalystStore.answer("Que montrent mes objets ?",report:report)
        XCTAssertTrue(objects.contains("Limite"))
        XCTAssertTrue(ids.allSatisfy { id in report.matches.contains { $0.id == id } })
    }
    func testPublicParserPreservesEquipmentSeasonsAndUnknownAugments() throws {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"opgg-evidence",withExtension:"json"))
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any])
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW",region:"euw1"))
        let profile = try OPGGTracker.parse(html(raw),identity:identity)
        XCTAssertEqual(profile.currentSet,18)
        XCTAssertTrue(profile.seasons?.contains { $0.number == "17" && $0.ranks.count == 2 } == true)
        XCTAssertEqual(profile.matches.first?.augmentsKnown,false)
        let equipped = profile.matches.flatMap(\.units).first { $0.completeItems.count > 0 }
        XCTAssertNotNil(equipped?.equipment?.first?.imageURL)
        XCTAssertNotNil(equipped?.cost)
        XCTAssertNotNil(equipped?.range)
        let archive = try OPGGTracker.parseArchive(html(raw),identity:identity,set:18)
        XCTAssertEqual(archive.matches.count,2)
        XCTAssertThrowsError(try OPGGTracker.parseArchive(html(raw),identity:identity,set:17))
        raw["queueType"] = "ALL"
        XCTAssertThrowsError(try OPGGTracker.parseArchive(html(raw),identity:identity,set:18))
        XCTAssertTrue(try XCTUnwrap(OPGGTracker.profileURL(identity,set:17)?.absoluteString).contains("queueType=RANKED_TFT"))
        var container = try XCTUnwrap(raw["matches"] as? [String:Any])
        var rawMatches = try XCTUnwrap(container["matches"] as? [[String:Any]])
        var units = try XCTUnwrap(rawMatches[0]["units"] as? [[String:Any]])
        units[0]["items"] = NSNull(); rawMatches[0]["units"] = units
        container["matches"] = rawMatches; raw["matches"] = container
        let incomplete = try OPGGTracker.parse(html(raw),identity:identity)
        XCTAssertNil(incomplete.matches.first?.units.first?.equipment)
    }
    @MainActor func testTrackerMergesNewMatchesDespiteOlderProfilePublicationAndArchivesPersist() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let store = TrackerStore(directory:dir)
        let identity = try XCTUnwrap(RiotIdentity("Fixture#EUW",region:"euw1"))
        try store.saveProfile(identity)
        let matches = try sample()
        let rank = RiotProfile.Rank(queue:"RANKED_TFT",tier:"GOLD",division:"III",lp:40,wins:nil,losses:nil)
        let first = RiotProfile(id:"fixture",riotID:identity.riotID,region:identity.region,observedAt:200,matches:[matches[1]],ranks:[rank])
        try store.ingest(first,for:identity)
        let older = RiotProfile(id:"fixture",riotID:identity.riotID,region:identity.region,observedAt:100,matches:[matches[0]],ranks:[])
        try store.ingest(older,for:identity)
        XCTAssertEqual(store.profile?.matches.count,2)
        XCTAssertEqual(store.profile?.ranks.first?.lp,40)
        let archive = SeasonArchive(set:17,matches:Array(matches.suffix(30)),checkedAt:.now,indexedGames:76,indexedTop4:39)
        try store.ingestArchive(archive)
        XCTAssertEqual(TrackerStore(directory:dir).matches(set:17).count,30)
        XCTAssertThrowsError(try store.ingestArchive(SeasonArchive(set:17,matches:[matches[0]],checkedAt:.now,indexedGames:nil,indexedTop4:nil)))
        try store.saveProfile(try XCTUnwrap(RiotIdentity("Other#EUW",region:"euw1")))
        XCTAssertTrue(store.archives.isEmpty)
    }
    @MainActor func testLocalGoalsNotesAndDialoguePersistAndStayScopedToAccountAndSet() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let store = AnalystStore(directory:dir)
        let matches = try sample(), account = "fixture:euw1"
        let report = MatchAnalyst(matches:matches,set:18)
        store.start(.stability,account:account,report:report)
        store.note("Mon contexte",match:matches[0].id,account:account)
        store.ask("Que montrent mes objets ?",account:account,report:report)
        let saved = AnalystStore(directory:dir)
        XCTAssertEqual(saved.state.goals[account]?.baseline.count,30)
        XCTAssertEqual(saved.state.notes[account+":"+matches[0].id],"Mon contexte")
        XCTAssertEqual(saved.state.conversations[saved.scope(account:account,report:report)]?.count,1)
        XCTAssertNil(saved.state.conversations[saved.scope(account:account,report:MatchAnalyst(matches:matches,set:17))])
        saved.start(.economy,account:"other",report:report)
        saved.erase(account:account)
        let erased = AnalystStore(directory:dir)
        XCTAssertNil(erased.state.goals[account]); XCTAssertTrue(erased.state.notes.isEmpty)
        XCTAssertTrue(erased.state.conversations.isEmpty); XCTAssertNotNil(erased.state.goals["other"])
    }
    func testLegacyTrackerCacheStillDecodesWithoutEquipmentOrSeasons() throws {
        let data = Data(#"{"profiles":[],"points":{},"region":"euw1","riotID":""}"#.utf8)
        let state = try JSONDecoder().decode(TrackerState.self,from:data)
        XCTAssertNil(state.archives)
        let unit = try JSONDecoder().decode(TrackedMatch.Unit.self,from:Data(#"{"key":"old","stars":2,"items":["one","two"]}"#.utf8))
        XCTAssertNil(unit.equipment); XCTAssertTrue(unit.completeItems.isEmpty)
    }
    func testTrainingFollowUpUsesFirstTenNewSoloMatchesInTheSameSet() throws {
        let matches = try sample()
        let set18 = matches.filter { $0.set == 18 }.sorted { $0.timestamp < $1.timestamp }
        let first = try XCTUnwrap(set18.first)
        let goal = TrainingGoal(topic:.stability,startedAt:first.date,set:18,baseline:[first])
        let result = goal.followUp(in:matches + matches)
        XCTAssertEqual(result.map(\.id),Array(set18.dropFirst().prefix(10)).map(\.id))
        XCTAssertEqual(result.count,10)
        XCTAssertTrue(result.allSatisfy { $0.set == 18 && $0.queue == 1100 })
    }
    @MainActor func testGuideDoesNotCallASecondCarryTheTank() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let meta = MetaStore(directory:dir)
        let guide = try XCTUnwrap(LiveGuideCatalogue.guides.first { $0.comp_id == "hexa-ahri-zyra" })
        let brief = GuideBrief(comp:guide,reference:meta.live?.reference,stage:.transition)
        XCTAssertEqual(brief.primary,"DA_18_Ahri")
        XCTAssertNotEqual(brief.tank,"DA_18_Zyra")
        XCTAssertEqual(brief.checkpoints.count,3)
        XCTAssertTrue(brief.checkpoints.joined().contains("4-2"))
    }
    @MainActor func testArchiveDefaultsToAUsableCatalogueEvenAfterAnEmptyBuildWasCached() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let empty = PatchSnapshot(pack:MetaPack(data:[],retrievedAt:Date.now.ISO8601Format(),set:"18",patch:"18.7"),reference:nil)
        try JSONEncoder().encode([empty]).write(to:dir.appendingPathComponent("patch-archives.json"))
        let meta = MetaStore(directory:dir)
        meta.select(.archives)
        XCTAssertFalse(try XCTUnwrap(meta.pack).data.isEmpty)
        meta.select(.archives,archiveID:empty.id)
        XCTAssertEqual(meta.archive?.id,empty.id)
    }
}
