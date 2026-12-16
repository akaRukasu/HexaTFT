import XCTest

final class HexaTFTUITests: XCTestCase {
    @MainActor func testBrowsePinAndSources() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons["Archives"].waitForExistence(timeout: 15))
        app.buttons["Archives"].tap()
        snapshot("01-meta")
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "meta-card-")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        XCTAssertTrue(app.buttons["Suivre dans Partie"].waitForExistence(timeout: 10))
        snapshot("02-composition")
        app.buttons["Suivre dans Partie"].tap()
        app.tabBars.buttons["Partie"].tap()
        XCTAssertTrue(app.staticTexts["Guide visuel"].waitForExistence(timeout: 8))
        snapshot("03-partie")
        app.tabBars.buttons["Plus"].tap()
        let sources = app.buttons["Sources"]
        XCTAssertTrue(sources.waitForExistence(timeout: 8))
        sources.tap()
        let directory = app.navigationBars["Toutes les sources"]
        XCTAssertTrue(directory.waitForExistence(timeout: 8))
        let metaTFT = app.descendants(matching: .any).matching(identifier: "provider-metatft").firstMatch
        XCTAssertTrue(metaTFT.waitForExistence(timeout: 8))
        metaTFT.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 15))
        snapshot("05-source-MetaTFT")
        app.navigationBars["MetaTFT"].buttons.firstMatch.tap()
        let blitz = app.descendants(matching: .any).matching(identifier: "provider-blitz").firstMatch
        XCTAssertTrue(blitz.waitForExistence(timeout: 8))
        blitz.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "source-original-Blitz").firstMatch.waitForExistence(timeout: 8))
    }
    @MainActor func testCodexOpensFromLibrary() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        app.tabBars.buttons["Plus"].tap()
        let codex = app.buttons["Codex"]
        XCTAssertTrue(codex.waitForExistence(timeout: 8))
        codex.tap()
        XCTAssertTrue(app.navigationBars["Codex"].waitForExistence(timeout: 8))
        snapshot("04-codex")
    }
    @MainActor func testVisualStagesAndChampionRecipes() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        app.buttons["Archives"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "meta-card-")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertEqual(card.identifier, "meta-card-c_3ueqmaaq")
        card.tap()
        let mode = app.segmentedControls["guide-mode"]
        for _ in 0..<4 where !mode.isHittable { app.swipeUp() }
        XCTAssertTrue(mode.waitForExistence(timeout: 8))
        mode.buttons["Niveaux"].tap()
        app.buttons["guide-level-6"].tap()
        let unit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "board-unit-")).firstMatch
        XCTAssertTrue(unit.waitForExistence(timeout: 8))
        snapshot("06-guide-niveau-6")
        mode.buttons["Final"].tap()
        let champion = app.buttons["board-unit-DA_18_Ahri"]
        XCTAssertTrue(champion.waitForExistence(timeout: 8))
        for _ in 0..<3 where !champion.isHittable { app.swipeUp() }
        champion.tap()
        XCTAssertTrue(app.staticTexts["equipment-champion-title"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Le trio de référence"].exists)
        for _ in 0..<3 where !app.staticTexts["Fabriquer cet objet"].firstMatch.isHittable { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Fabriquer cet objet"].firstMatch.exists)
        snapshot("07-objets-recettes")
        app.buttons["Fermer"].tap()
        for _ in 0..<5 where !mode.isHittable { app.swipeDown() }
        mode.buttons["Stades"].tap()
        let stage = app.buttons["guide-stage-3-2"]
        stage.tap()
        XCTAssertTrue(app.staticTexts["Milieu de partie"].exists)
        snapshot("08-guide-milieu")
    }
    @MainActor func testUltimatePBEAndTrackerNavigation() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        app.buttons["PBE"].tap()
        let pbeCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "meta-card-pbe-")).firstMatch
        XCTAssertTrue(pbeCard.waitForExistence(timeout: 8))
        snapshot("09-pbe")
        pbeCard.tap()
        XCTAssertTrue(app.segmentedControls["guide-mode"].waitForExistence(timeout: 8))
        snapshot("21-pbe-guide")
        app.tabBars.buttons["Plus"].tap()
        app.buttons["library-patches"].tap()
        XCTAssertTrue(app.navigationBars["Patches"].exists)
        XCTAssertTrue(app.staticTexts["Laboratoire PBE"].exists)
        snapshot("10-patches")
        app.tabBars.buttons["Tracker"].tap()
        app.buttons["tracker-edit-account"].tap()
        let id = app.textFields["Pseudo#TAG"]
        XCTAssertTrue(id.waitForExistence(timeout: 8))
        XCTAssertFalse(app.textFields["Adresse HTTPS"].exists)
        XCTAssertFalse(app.secureTextFields.firstMatch.exists)
        snapshot("11-tracker")
        if app.buttons["Effacer le Riot ID"].exists { app.buttons["Effacer le Riot ID"].tap() }
        id.tap()
        id.typeText("Tactikk#EUW")
        XCTAssertEqual(id.value as? String, "Tactikk#EUW")
        let save = app.buttons["tracker-save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(id.waitForNonExistence(timeout: 45))
        let profileTabs = app.segmentedControls["tracker-profile-tabs"]
        XCTAssertTrue(profileTabs.waitForExistence(timeout: 8))
        XCTAssertTrue(profileTabs.buttons["Vue d’ensemble"].isSelected)
        profileTabs.buttons["Tactics.Tools"].tap()
        let publicProfile = app.webViews.firstMatch
        XCTAssertTrue(publicProfile.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Tactikk#EUW"].exists ||
                      app.descendants(matching: .any).matching(identifier: "tracker-identity").firstMatch.exists)
        XCTAssertTrue(profileTabs.buttons["Tactics.Tools"].isSelected)
        snapshot("15-tracker-profil")
        app.tabBars.buttons["Méta"].tap()
        app.navigationBars["Composition"].buttons.firstMatch.tap()
        app.buttons["Archives"].tap()
        app.tabBars.buttons["Tracker"].tap()
        XCTAssertTrue(profileTabs.buttons["Tactics.Tools"].isSelected, "Changer de contexte Méta doit conserver la page Tracker choisie.")
        profileTabs.buttons["Vue d’ensemble"].tap()
        app.buttons["Options du compte"].tap()
        XCTAssertTrue(app.buttons["Modifier le profil"].waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        app.tabBars.buttons["Tracker"].tap()
        XCTAssertTrue(profileTabs.waitForExistence(timeout: 8))
        XCTAssertTrue(profileTabs.buttons["Vue d’ensemble"].isSelected)
    }
    @MainActor func testLiveGuideShowsPlayableBoardAndItemPlan() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        app.buttons["LIVE EUW"].tap()
        app.segmentedControls["meta-library"].buttons["Guides"].tap()
        let card = app.buttons["meta-card-hexa-ahri-zyra"]
        for _ in 0..<12 {
            if card.isHittable { break }
            app.swipeUp()
        }
        guard card.isHittable else {
            XCTFail("Le guide Ahri · Zyra est introuvable dans le catalogue LIVE.")
            return
        }
        snapshot("12-live-guides")
        card.tap()
        let mode = app.segmentedControls["guide-mode"]
        for _ in 0..<4 where !mode.isHittable { app.swipeUp() }
        XCTAssertTrue(mode.waitForExistence(timeout: 8))
        mode.buttons["Final"].tap()
        let ahri = app.buttons["board-unit-DA_18_Ahri"]
        for _ in 0..<4 where !ahri.isHittable { app.swipeUp() }
        XCTAssertTrue(ahri.isHittable)
        snapshot("13-live-plateau")
        ahri.tap()
        XCTAssertTrue(app.staticTexts["Le trio de référence"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Fabrique d’abord Shojin")).firstMatch.exists)
        snapshot("14-live-objets")
    }
    @MainActor func testCurrentMetaShowsPublishedRosterAndConditions() throws {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        let json = """
        ["$","$L2",null,{"data":{
            "status":"ready","generation":{"set":18,"patch":"18.6"},
            "metadata":{"currentPatch":"18.6","updatedAt":"\(Date.now.ISO8601Format())","sliceApplied":true},
            "filters":{"region":"global","tier":"PLATINUM+","window":72},
            "comps":[{"id":"morgana","name":"Vanguard Morgana","difficulty":3,"strategyLevel":8,
                      "stats":{"avgPlacement":3.85,"winRate":0.25,"top4Rate":0.60,"count":41163,"pickRate":0.018},
                      "units":[{"key":"DA_18_Morgana","role":"carry","items":[{"key":"DA_VoidStaff"}]},
                               {"key":"DA_Sentinel18","role":"tank","items":[{"key":"DA_WarmogsArmor"}]},
                               {"key":"DA_18_Alune"},{"key":"DA_Taric18"},{"key":"DA_18_Diana"},
                               {"key":"DA_18_Cassiopeia"},{"key":"DA_18_Elise"},{"key":"DA_18_ElderDragon"}],
                      "requirementBadges":[{"name":"Emblème test"}]}]
        }}]
        """
        let payload = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let line = "1:" + String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n"
        let chunk = String(decoding: try JSONSerialization.data(withJSONObject: [1, line]), as: UTF8.self)
        app.launchEnvironment["HEXA_OPGG_META_FIXTURE"] = "<script>self.__next_f.push(\(chunk))</script>"
        app.launch()
        app.buttons["LIVE EUW"].tap()
        let refresh = app.buttons["meta-refresh-now"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["meta-current-sources"].exists)
        let card = app.buttons["meta-opgg-morgana"]
        for _ in 0..<6 {
            if card.isHittable { break }
            app.swipeUp()
        }
        guard card.isHittable else {
            XCTFail("Le relevé OP.GG est absent de l’accueil.")
            return
        }
        snapshot("27-meta-opgg")
        card.tap()
        XCTAssertTrue(app.navigationBars["Composition"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Quand jouer cette compo"].exists)
        XCTAssertTrue(app.staticTexts["Emblème test"].exists)
        snapshot("28-meta-conditions")
        let mode = app.segmentedControls["guide-mode"]
        for _ in 0..<4 where !mode.isHittable { app.swipeUp() }
        XCTAssertTrue(mode.waitForExistence(timeout: 8))
        XCTAssertTrue(mode.buttons["Stades"].isSelected)
        XCTAssertEqual(app.staticTexts["guide-stage-level"].label, "Stade 2-1 · niveau 4")
        XCTAssertTrue(app.buttons["board-unit-DA_Karma18"].exists)
        XCTAssertFalse(app.buttons["board-unit-DA_18_Morgana"].exists)
        snapshot("30-opgg-ouverture")
        app.buttons["guide-stage-3-2"].tap()
        XCTAssertEqual(app.staticTexts["guide-stage-level"].label, "Stade 3-2 · niveau 6")
        snapshot("31-opgg-milieu")
        app.buttons["guide-stage-4-1"].tap()
        XCTAssertEqual(app.staticTexts["guide-stage-level"].label, "Stade 4-1 · niveau 8")
        let unit = app.buttons["board-unit-DA_18_Morgana"]
        for _ in 0..<4 where !unit.isHittable { app.swipeUp() }
        XCTAssertTrue(unit.isHittable)
        snapshot("32-opgg-transition")
        unit.tap()
        XCTAssertTrue(app.staticTexts["equipment-champion-title"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "equipment-recipe-item:DA_VoidStaff").firstMatch.exists)
        app.buttons["Fermer"].tap()
        for _ in 0..<4 where !mode.isHittable { app.swipeDown() }
        mode.buttons["Niveaux"].tap()
        XCTAssertTrue(app.buttons["guide-level-4"].exists)
        mode.buttons["Final"].tap()
        XCTAssertTrue(app.buttons["board-unit-DA_18_ElderDragon"].exists)
        let pin = app.buttons["Suivre dans Partie"]
        for _ in 0..<6 where !pin.isHittable { app.swipeUp() }
        XCTAssertTrue(pin.isHittable)
        pin.tap()
        app.tabBars.buttons["Partie"].tap()
        XCTAssertTrue(app.staticTexts["guide-stage-level"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["guide-stage-level"].label, "Stade 2-1 · niveau 4")
        let freeze = app.buttons["session-freeze-guide"]
        reveal(freeze,in:app,up:false); freeze.tap()
        XCTAssertTrue(app.staticTexts["Guide figé pour cette session"].exists)
        app.buttons["guide-stage-3-2"].tap()
        XCTAssertEqual(app.staticTexts["guide-stage-level"].label, "Stade 3-2 · niveau 6")
        snapshot("33-opgg-partie")
        app.tabBars.buttons["Méta"].tap()
        app.navigationBars["Composition"].buttons.firstMatch.tap()
        let sources = app.buttons["meta-current-sources"]
        for _ in 0..<5 where !sources.isHittable { app.swipeDown() }
        guard sources.isHittable else {
            XCTFail("L’accès aux pages actuelles est introuvable.")
            return
        }
        sources.tap()
        XCTAssertTrue(app.navigationBars["Toutes les sources"].waitForExistence(timeout: 8))
        snapshot("29-meta-sources")
        let tactics = app.descendants(matching: .any).matching(identifier: "provider-tactics").firstMatch
        XCTAssertTrue(tactics.waitForExistence(timeout: 8))
        tactics.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Recharger la page"].exists)
    }
    @MainActor func testDoubleUpCanCompareAndPlayDedicatedBoards() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_LAUNCH_PUBLICATION"] = "1"
        app.launch()
        let duo = app.buttons["meta-double-up"]
        XCTAssertTrue(duo.waitForExistence(timeout: 12))
        duo.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "duo-lineup-")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["meta-kit"].exists)
        snapshot("52-duo")
        card.tap()
        XCTAssertTrue(app.buttons["duo-compare"].waitForExistence(timeout: 8))
        app.buttons["duo-compare"].tap()
        let partner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "partner-")).firstMatch
        XCTAssertTrue(partner.waitForExistence(timeout: 8))
        partner.tap()
        XCTAssertTrue(app.descendants(matching: .any)["duo-comparison"].waitForExistence(timeout: 8))
        snapshot("53-duo-comparaison")
        app.buttons["duo-pin"].tap()
        app.tabBars.buttons["Partie"].tap()
        XCTAssertTrue(app.staticTexts["guide-stage-level"].waitForExistence(timeout: 10))
        app.buttons["guide-stage-3-2"].tap()
        XCTAssertTrue(app.staticTexts["guide-stage-level"].label.contains("3-2"))
        XCTAssertTrue(app.buttons["next-board"].exists)
        snapshot("54-tactique-duo")
        app.segmentedControls["guide-mode"].buttons["Final"].tap()
        XCTAssertGreaterThan(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "board-unit-")).count, 3)
        let carrier = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "equipment-unit-")).firstMatch
        reveal(carrier, in: app)
        carrier.tap()
        XCTAssertTrue(app.staticTexts["equipment-champion-title"].waitForExistence(timeout: 8))
        let replacement = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "swap-item-")).firstMatch
        XCTAssertTrue(replacement.waitForExistence(timeout: 8))
        snapshot("55-plan-b")
        replacement.tap()
        XCTAssertTrue(app.navigationBars["Objet de secours"].waitForExistence(timeout: 8))
    }
    @MainActor func testSet19CompanionStartsWithPublishedPlansAndShowsCarryEquipment() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_LAUNCH_PUBLICATION"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["PATCH 19.2"].waitForExistence(timeout: 12))
        snapshot("49-accueil")
        app.buttons["meta-kit"].tap()
        let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "kit-champion:")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.tap()
        snapshot("50-depart")
        app.buttons["kit-apply"].tap()
        XCTAssertTrue(app.buttons["Effacer"].waitForExistence(timeout: 8))
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "meta-opgg-")).firstMatch
        reveal(card, in: app)
        card.tap()
        let last = app.buttons["guide-stage-6-1"]
        reveal(last, in: app)
        last.tap()
        XCTAssertTrue(app.staticTexts["guide-stage-level"].label.contains("6-1"))
        XCTAssertEqual(app.staticTexts["guide-board-title"].label, "Plateau cible")
        let units = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "board-unit-"))
        XCTAssertGreaterThan(units.count, 3)
        snapshot("47-guide-plateau-6-1")
        let opening = app.buttons["guide-stage-2-1"]
        opening.tap()
        XCTAssertTrue(app.staticTexts["guide-stage-level"].label.contains("2-1"))
        snapshot("48-guide-ouverture")
        let pin = app.buttons["Suivre dans Partie"]
        reveal(pin, in: app, up: false)
        pin.tap()
        app.tabBars.buttons["Partie"].tap()
        XCTAssertTrue(app.buttons["session-freeze-guide"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["guide-stage-level"].label.contains("2-1"))
        snapshot("46-compagnon-set19")
        for stage in ["2-5", "3-2", "4-1", "5-1", "6-1", "2-1"] {
            app.buttons["guide-stage-" + stage].tap()
            XCTAssertTrue(app.staticTexts["guide-stage-level"].label.contains(stage))
            XCTAssertGreaterThan(units.count, 0)
        }
        let found = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "found-")).firstMatch
        reveal(found, in: app)
        found.tap()
        XCTAssertTrue(found.isSelected)
        snapshot("51-partie-suivi")
    }

    @MainActor func testMetaNewPatchImportsStatsWhileReferenceBuildIsUnavailable() throws {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_EUW_BUILD_FIXTURE"] = "16.23.1"
        let champion: [String: Any] = ["key": "DA_18_Morgana", "name": "Morgana", "cost": 4,
            "combatStats": ["range": 1], "items": [["key": "DA_WarmogsArmor"]], "role": "carry"]
        let payload: [String: Any] = ["status": "ready", "generation": ["set": 18, "patch": "18.7"],
            "metadata": ["currentPatch": "18.7", "updatedAt": Date.now.ISO8601Format(), "sliceApplied": true],
            "filters": ["region": "global", "tier": "PLATINUM+", "window": 72],
            "champions": [champion], "items": [["key": "DA_WarmogsArmor", "name": "Armure de Warmog"]],
            "comps": [["id": "patch-rollover", "name": "Morgana 18.7", "units": [champion], "strategyLevel": 8,
                "stats": ["avgPlacement": 4.1, "winRate": 0.1, "top4Rate": 0.55, "count": 1234, "pickRate": 0.02]]]]
        let tree: [Any] = ["$", "$L2", NSNull(), ["data": payload]]
        let line = "1:" + String(decoding: try JSONSerialization.data(withJSONObject: tree), as: UTF8.self) + "\n"
        let chunk = String(decoding: try JSONSerialization.data(withJSONObject: [1, line]), as: UTF8.self)
        app.launchEnvironment["HEXA_OPGG_META_FIXTURE"] = "<script>self.__next_f.push(\(chunk))</script>"
        app.launch()
        XCTAssertTrue(app.staticTexts["PATCH 18.7"].waitForExistence(timeout: 15))
        let card = app.buttons["meta-opgg-patch-rollover"]
        reveal(card, in: app)
        snapshot("45-meta-nouveau-patch")
        card.tap()
        XCTAssertTrue(app.navigationBars["Composition"].waitForExistence(timeout: 8))
    }
    @MainActor func testTrackerNativeOverviewOpensAnOPGGMatch() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_TRACKER_UI_FIXTURE"] = """
        {"region":"euw1","riotID":"Fixture#EUW","selected":"opgg:fixture#euw:euw1","points":{},
         "profiles":[{"id":"opgg:fixture#euw","region":"euw1","riotID":"Fixture#EUW","source":"OP.GG","observedAt":1794271042,
         "ranks":[{"queue":"RANKED_TFT","tier":"SILVER","division":"II","lp":22,"games":14,"top4Count":6}],
         "matches":[{"id":"EUW1_fixture","timestamp":1794271042,"patch":"18.6","set":18,"queue":1100,"placement":2,
         "level":8,"units":[{"key":"DA_18_Hecarim","stars":2,"items":["DA_WarmogsArmor"]}],"traits":[],"augments":[],"lobby":[],"source":"OP.GG"}]}]}
        """
        app.launch()
        app.tabBars.buttons["Tracker"].tap()
        XCTAssertTrue(app.staticTexts["Argent II"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["22 LP"].exists)
        XCTAssertTrue(app.segmentedControls["tracker-native-tabs"].exists)
        snapshot("25-tracker-vue-ensemble")
        let match = app.buttons["tracker-recent-EUW1_fixture"]
        for _ in 0..<5 where !match.isHittable { app.swipeUp() }
        XCTAssertTrue(match.isHittable)
        match.tap()
        XCTAssertTrue(app.navigationBars["Partie terminée"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "OP.GG")).firstMatch.exists)
        snapshot("26-tracker-partie")
    }
    @MainActor func testTrackerConnectsTheRequestedPublicAccountAndRefreshesNativeData() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_TRACKER_UI_FIXTURE"] = #"{"profiles":[],"points":{},"region":"euw1","riotID":""}"#
        app.launchEnvironment["HEXA_OPGG_TRACKER_FIXTURE"] = "<html><title>OP.GG</title></html>"
        app.launch()
        app.tabBars.buttons["Tracker"].tap()
        app.buttons["tracker-edit-account"].tap()
        let field = app.textFields["Pseudo#TAG"]
        XCTAssertTrue(field.waitForExistence(timeout:8))
        field.tap(); field.typeText("akarukasu#1703")
        app.buttons["tracker-save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout:45),app.debugDescription)
        XCTAssertTrue(app.segmentedControls["tracker-native-tabs"].waitForExistence(timeout:8),app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS[c] %@","akarukasu#1703")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["tracker-sync-result"].label.contains("Tactics.Tools"))
        snapshot("43-tracker-tactics-secours")
        let refresh = app.buttons["tracker-refresh-now"]
        XCTAssertTrue(refresh.waitForExistence(timeout:8)); refresh.tap()
        let info = app.staticTexts["tracker-sync-result"]
        let complete = XCTNSPredicateExpectation(predicate:NSPredicate(format:"label CONTAINS[c] 'Vérification terminée' OR label CONTAINS[c] 'nouvelle'"),object:info)
        XCTAssertEqual(XCTWaiter.wait(for:[complete],timeout:45),.completed)
        XCTAssertTrue(info.label.contains("Tactics.Tools"))
        snapshot("41-tracker-actualisation")
    }
    @MainActor func testTrackerReadsFrenchOPGGWithoutUsingTheFallback() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launchEnvironment["HEXA_TRACKER_UI_FIXTURE"] = #"{"profiles":[],"points":{},"region":"euw1","riotID":""}"#
        app.launchEnvironment["HEXA_TACTICS_TRACKER_FIXTURE"] = "<html><title>Secours désactivé pour ce test</title></html>"
        app.launch()
        app.tabBars.buttons["Tracker"].tap()
        app.buttons["tracker-edit-account"].tap()
        let field = app.textFields["Pseudo#TAG"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("akarukasu#1703")
        app.buttons["tracker-save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 45), app.debugDescription)
        let info = app.staticTexts["tracker-sync-result"]
        XCTAssertTrue(info.waitForExistence(timeout: 8))
        XCTAssertTrue(info.label.contains("OP.GG"))
        // A verified set-start profile can have zero ranked matches.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Vérifié le")).firstMatch.exists)
        XCTAssertTrue(app.segmentedControls["tracker-native-tabs"].exists)
        snapshot("44-tracker-opgg-francais")
    }
    @MainActor func testTrackerConnectionErrorKeepsTheFormAndPreviousAccount() throws {
        let app = try analystApp()
        let tree: [Any] = ["$","$L2",NSNull(),["data":["profile":NSNull(),"selectedSet":18,"status":"not_found"]]]
        let line = "1:" + String(decoding:try JSONSerialization.data(withJSONObject:tree),as:UTF8.self) + "\n"
        let chunk = String(decoding:try JSONSerialization.data(withJSONObject:[1,line]),as:UTF8.self)
        app.launchEnvironment["HEXA_OPGG_TRACKER_FIXTURE"] = "<script>self.__next_f.push(\(chunk))</script>"
        app.launchEnvironment["HEXA_TACTICS_TRACKER_FIXTURE"] = "<html><title>Indisponible</title></html>"
        app.launch(); app.tabBars.buttons["Tracker"].tap()
        app.buttons["tracker-edit-account"].tap()
        let field = app.textFields["Pseudo#TAG"]
        XCTAssertTrue(field.waitForExistence(timeout:8))
        app.buttons["Effacer le Riot ID"].tap()
        field.tap(); field.typeText("Unknown#EUW")
        app.buttons["tracker-save"].tap()
        XCTAssertTrue(app.staticTexts["tracker-connection-error"].waitForExistence(timeout:10))
        XCTAssertTrue(field.exists); XCTAssertTrue(app.buttons["tracker-save"].isEnabled)
        snapshot("42-tracker-erreur-reessayable")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(app.staticTexts["Fixture#EUW"].waitForExistence(timeout:8))
    }
    @MainActor func testRadarPatchDetailsAndEsport() {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        app.launch()
        app.buttons["LIVE EUW"].tap()
        XCTAssertTrue(app.staticTexts["Relevé vérifié à la publication d’Hexa"].exists)
        let newest = app.buttons["observation-nov13-tactics-roncier"]
        XCTAssertTrue(newest.exists)
        let historical = app.buttons["meta-historical-readings"]
        for _ in 0..<8 where !historical.isHittable { app.swipeUp() }
        XCTAssertTrue(historical.isHittable)
        historical.tap()
        let old = app.buttons["observation-metastats-raptor"]
        for _ in 0..<3 where !old.isHittable { app.swipeUp() }
        XCTAssertTrue(old.isHittable)
        XCTAssertTrue(old.label.contains("8 unités") ||
                      old.staticTexts["Plateau conseillé par Hexa · 8 unités"].exists)
        snapshot("16-home-radar")
        old.tap()
        XCTAssertTrue(app.navigationBars["Composition"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Top 4")).firstMatch.exists)
        let mode = app.segmentedControls["guide-mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 8))
        XCTAssertTrue(mode.buttons["Final"].isSelected)
        snapshot("17-multi-sources")
        let raptor = app.buttons["board-unit-DA_CrimsonRaptor18"]
        for _ in 0..<4 where !raptor.isHittable { app.swipeUp() }
        XCTAssertTrue(raptor.isHittable)
        snapshot("23-radar-plateau")
        raptor.tap()
        XCTAssertTrue(app.staticTexts["Le trio de référence"].waitForExistence(timeout: 8))
        let recipe = app.staticTexts["Fabriquer cet objet"].firstMatch
        for _ in 0..<3 where !recipe.isHittable { app.swipeUp() }
        XCTAssertTrue(recipe.exists)
        snapshot("24-radar-objets")
        app.buttons["Fermer"].tap()
        app.tabBars.buttons["Plus"].tap()
        app.buttons["library-patches"].tap()
        let notes = app.buttons["Notes du patch 18.6"]
        for _ in 0..<3 where !notes.isHittable { app.swipeUp() }
        XCTAssertTrue(notes.exists)
        notes.tap()
        XCTAssertTrue(app.navigationBars["Patch 18.6"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "patch-category").firstMatch.exists)
        snapshot("18-release-notes")
        app.navigationBars["Patch 18.6"].buttons.firstMatch.tap()
        app.navigationBars["Patches"].buttons.firstMatch.tap()
        app.tabBars.buttons["Plus"].tap()
        app.buttons["Esport"].tap()
        let tabs = app.segmentedControls["esport-tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        snapshot("19-esport")
        tabs.buttons["Calendrier"].tap()
        let phases = app.staticTexts["Le parcours du mondial"]
        for _ in 0..<3 where !phases.isHittable { app.swipeUp() }
        XCTAssertTrue(phases.exists)
        XCTAssertTrue(app.staticTexts["13 h chaque jour · heure de Paris"].exists)
        snapshot("20-esport-calendrier")
        for _ in 0..<4 where !tabs.isHittable { app.swipeDown() }
        tabs.buttons["Joueurs"].tap()
        let players = app.segmentedControls["esport-player-sections"]
        XCTAssertTrue(players.waitForExistence(timeout: 8))
        players.buttons["Clubs FR"].tap()
        XCTAssertTrue(app.staticTexts["Gentle Mates"].waitForExistence(timeout: 8))
        snapshot("22-esport-clubs")
    }
    @MainActor func testAnalystFindingsTrainingCohortsAndDialogue() throws {
        let app = try analystApp()
        app.launch()
        app.tabBars.buttons["Analyse"].tap()
        let sections = app.segmentedControls["analyst-sections"]
        XCTAssertTrue(sections.waitForExistence(timeout:10))
        let finding = app.buttons["finding-stability"]
        reveal(finding,in:app)
        snapshot("34-analyse-bilan")
        finding.tap()
        XCTAssertTrue(app.staticTexts["Fait observé"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts["Piste à examiner"].exists)
        snapshot("35-analyse-preuves")
        let goal = app.buttons["analyst-start-goal"]
        reveal(goal,in:app); goal.tap()
        XCTAssertTrue(app.buttons["Objectif enregistré"].exists)
        app.navigationBars["Les preuves"].buttons.firstMatch.tap()
        reveal(sections,in:app,up:false)
        sections.buttons["Porteurs"].tap()
        let morgana = app.buttons["analysis-carry-DA_18_Morgana"]
        reveal(morgana,in:app); morgana.tap()
        XCTAssertTrue(app.staticTexts["1 étoile"].waitForExistence(timeout:8))
        snapshot("36-analyse-porteurs")
        app.navigationBars["Les étoiles et les résultats"].buttons.firstMatch.tap()
        reveal(sections,in:app,up:false)
        sections.buttons["Parcours"].tap()
        let activeGoal = app.descendants(matching:.any).matching(identifier:"analyst-active-goal").firstMatch
        reveal(activeGoal,in:app)
        XCTAssertTrue(app.staticTexts["0/10 nouvelles parties reçues"].exists)
        snapshot("37-analyse-parcours")
        reveal(sections,in:app,up:false)
        sections.buttons["Dialogue"].tap()
        let question = app.buttons["Que montrent mes objets ?"]
        reveal(question,in:app); question.tap()
        let answer = app.descendants(matching:.any).matching(identifier:"analyst-answer").firstMatch
        reveal(answer,in:app)
        XCTAssertTrue(answer.exists)
        snapshot("38-analyse-dialogue")
    }
    @MainActor func testAnalystMatchEquipmentAndPersonalNote() throws {
        let app = try analystApp()
        app.launch(); app.tabBars.buttons["Analyse"].tap()
        let row = app.buttons["analysis-match-analysis-1"]
        reveal(row,in:app); row.tap()
        XCTAssertTrue(app.navigationBars["Analyse du match"].waitForExistence(timeout:8))
        let equipment = app.staticTexts["1 ★ · 3 objets complets"]
        reveal(equipment,in:app)
        snapshot("39-analyse-equipement")
        let note = app.descendants(matching:.any).matching(identifier:"analyst-match-note").firstMatch
        reveal(note,in:app); note.tap(); note.typeText("Transition a revoir")
        app.buttons["Enregistrer ma note"].tap()
        XCTAssertEqual(note.value as? String,"Transition a revoir")
    }
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        for _ in 0..<12 {
            if element.isHittable { break }
            if up { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(element.isHittable, "Élément introuvable : \(element.identifier)")
    }
    @MainActor private func analystApp() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HEXA_META_OFFLINE_TEST"] = "1"
        let items: [[String:Any]] = [("DA_VoidStaff","Bâton du vide"),("DA_JeweledGauntlet","Gantelet précieux"),("DA_HextechGunblade","Pistolame Hextech")].map { ["key":$0.0,"name":$0.1,"category":"core"] }
        var matches: [[String:Any]] = []
        let itemKeys = items.compactMap { $0["key"] as? String }
        for index in 1...3 {
            let carry: [String:Any] = ["key":"DA_18_Morgana","name":"Morgana","stars":index == 2 ? 2 : 1,"items":itemKeys,"equipment":items,"cost":4,"range":1]
            let frontline: [String:Any] = ["key":"DA_18_Cassiopeia","name":"Cassiopeia","stars":2,"items":[String](),"equipment":[[String:Any]](),"cost":3,"range":1]
            var match: [String:Any] = ["id":"analysis-\(index)","patch":"18.6","set":18,"queue":1100,"level":8,"source":"OP.GG","augmentsKnown":false]
            match["timestamp"] = Date.now.timeIntervalSince1970 - Double(index*3600)
            match["placement"] = index == 2 ? 2 : 8
            match["goldLeft"] = index == 2 ? 5 : 41
            match["units"] = [carry,frontline]
            match["traits"] = [String](); match["augments"] = [String](); match["lobby"] = [String]()
            matches.append(match)
        }
        let profile: [String:Any] = ["id":"opgg:fixture#euw","riotID":"Fixture#EUW","region":"euw1","source":"OP.GG","observedAt":Date.now.timeIntervalSince1970,"currentSet":18,"matches":matches,
                                   "ranks":[["queue":"RANKED_TFT","tier":"SILVER","division":"II","lp":22,"games":14,"top4Count":6]],
                                   "seasons":[["id":"TFTSet17","number":"17","ranks":[["queue":"RANKED_TFT","tier":"GOLD","division":"III","lp":45,"games":76,"top4Count":39]]]]]
        let state: [String:Any] = ["region":"euw1","riotID":"Fixture#EUW","selected":"opgg:fixture#euw:euw1","points":[:],"profiles":[profile]]
        app.launchEnvironment["HEXA_TRACKER_UI_FIXTURE"] = String(decoding:try JSONSerialization.data(withJSONObject:state),as:UTF8.self)
        return app
    }
    @MainActor private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
