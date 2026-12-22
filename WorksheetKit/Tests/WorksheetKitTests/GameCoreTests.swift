import XCTest
@testable import WorksheetKit

final class GameCoreTests: XCTestCase {
    func testJapaneseAcceptsBothSpellingsAndGivesNextKey() {
        let fish = TypingTarget(word: "さかな", language: "ja")
        XCTAssertEqual(fish.step(""), .next("s"))
        XCTAssertEqual(fish.step("sa"), .next("k"))
        XCTAssertEqual(fish.step("sakana"), .complete)
        XCTAssertEqual(fish.step("sx"), .wrong)
        let butterfly = TypingTarget(word: "ちょう", language: "ja")
        XCTAssertEqual(butterfly.step("chou"), .complete)
        XCTAssertEqual(butterfly.step("tyou"), .complete)
        XCTAssertEqual(butterfly.layout, .qwerty)
    }

    func testKoreanUsesDubeolsikKeystrokes() {
        let target = TypingTarget(word: "나비", language: "ko")
        XCTAssertEqual(target.layout, .dubeolsik)
        XCTAssertEqual(target.step(""), .next("ㄴ"))
        XCTAssertEqual(target.step("ㄴㅏㅂㅣ"), .complete)
        XCTAssertEqual(target.step("ㅂ"), .wrong)
    }

    func testLatinIsCaseInsensitiveAndUsesLocalLayout() {
        let dog = TypingTarget(word: "Hund", language: "de")
        XCTAssertEqual(dog.layout, .qwertz)
        XCTAssertEqual(dog.step("hu"), .next("n"))
        XCTAssertEqual(dog.step("HUND"), .complete)
        XCTAssertEqual(TypingTarget(word: "chat", language: "fr").layout, .azerty)
    }

    func testEveryWorldWordIsPlayableInEveryPracticeLanguage() throws {
        let world = try World.bundled()
        for lang in World.languages where lang != "zh" {
            for card in world.cards {
                let word = card.term(lang, "")
                XCTAssertFalse(word.isEmpty, "\(card.id) \(lang)")
                XCTAssertNotEqual(TypingTarget(word: word, language: lang).step(""), .wrong, "\(card.id) \(lang) \(word)")
            }
        }
    }

    func testStarsFollowScreen04Rules() {
        XCTAssertEqual(GameProgress.stars(typed: 0, misses: 0, seconds: 10), 0)
        XCTAssertEqual(GameProgress.stars(typed: 80, misses: 20, seconds: 60), 1, "80% accuracy: finished only")
        XCTAssertEqual(GameProgress.stars(typed: 90, misses: 10, seconds: 600), 2, "90% but slow")
        XCTAssertEqual(GameProgress.stars(typed: 40, misses: 0, seconds: 60), 3, "40 per minute and accurate")
        XCTAssertEqual(GameProgress.stars(typed: 40, misses: 10, seconds: 30), 1, "fast but inaccurate is not 3 stars")
    }

    func testFoodOnlyPaysFullForNewStarsAndFeedingEvolves() {
        var p = GameProgress()
        XCTAssertEqual(p.finish(stage: "island0.stage0", cards: ["a", "b"], typed: 80, misses: 20, seconds: 60, day: "2026-12-22").food, 10)
        XCTAssertEqual(p.finish(stage: "island0.stage0", cards: ["a"], typed: 80, misses: 20, seconds: 60, day: "2026-12-22").food, 2,
                       "replaying with the same result only pays the small replay amount")
        let best = p.finish(stage: "island0.stage0", cards: ["a"], typed: 40, misses: 0, seconds: 60, day: "2026-12-22")
        XCTAssertEqual(best.stars, 3)
        XCTAssertEqual(best.food, 20)
        XCTAssertEqual(p.food, 32)
        XCTAssertEqual(p.foodToNextEvolution, 120)
        XCTAssertFalse(p.feed(33))
        XCTAssertTrue(p.feed(32))
        XCTAssertEqual(p.foodToNextEvolution, 88)
        XCTAssertEqual(p.evolution, 0)
        p.food = 88
        XCTAssertTrue(p.feed(88))
        XCTAssertEqual(p.evolution, 1)
        XCTAssertEqual(p.practiceSeconds["2026-12-22"], 180)
        XCTAssertEqual(p.collected, ["a", "b"])
    }

    func testStreakCountsConsecutiveDaysAndSurvivesUntilBedtime() {
        var p = GameProgress()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 9))!
        XCTAssertEqual(p.streak(today: today, calendar: cal), 0)
        p.practiceSeconds = ["2026-12-20": 60, "2026-12-21": 30]
        XCTAssertEqual(p.streak(today: today, calendar: cal), 2, "no practice yet today keeps yesterday's streak")
        p.practiceSeconds["2026-12-22"] = 10
        XCTAssertEqual(p.streak(today: today, calendar: cal), 3)
        p.practiceSeconds["2026-12-21"] = nil
        XCTAssertEqual(p.streak(today: today, calendar: cal), 1)
    }

    func testAccentsWithoutAKeyAreTypedPlainAndRealAccentsStillCount() {
        let lemon = TypingTarget(word: "limón", language: "es")
        XCTAssertEqual(lemon.step("limon"), .complete)
        XCTAssertEqual(lemon.step("limón"), .complete, "a Spanish keyboard that types ó is accepted")
        XCTAssertEqual(TypingTarget(word: "éléphant", language: "fr").step("elephant"), .complete)
        XCTAssertEqual(TypingTarget(word: "Fuß", language: "de").step("fuss"), .complete)
        XCTAssertEqual(TypingTarget(word: "Küken", language: "de").step("ku"), .wrong, "QWERTZ has an ü key, so ü is required")
        XCTAssertEqual(Island.of("ㅆ", layout: .dubeolsik), .top, "Shift+ㅅ is taught with ㅅ")
    }

    func testMilestonesAndClearedStagesAndOldSavesDecode() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!
        var p = GameProgress()
        XCTAssertNil(p.milestone(today: today))
        p.practiceSeconds = Dictionary(uniqueKeysWithValues: (17...23).map { ("2026-12-\($0)", 60) })
        XCTAssertEqual(p.milestone(today: today), .streak(7))
        p.milestonesShown = ["streak7"]
        XCTAssertNil(p.milestone(today: today), "a milestone is celebrated once")
        p.fed = 120
        XCTAssertEqual(p.milestone(today: today), .evolved(1))
        p.stars = ["a": 1, "b": 0, "c": 3, "d": 2]
        XCTAssertEqual(p.clearedStages, 3)
        let old = #"{"version":1,"interfaceLanguage":"ja","practiceLanguage":"en","stars":{},"food":0,"fed":0,"collected":[],"keyStats":{},"practiceSeconds":{}}"#
        let decoded = try JSONDecoder().decode(GameProgress.self, from: Data(old.utf8))
        XCTAssertNil(decoded.reviewAsked)
        XCTAssertNil(decoded.milestonesShown)
    }

    func testCanonicalKeysAndRawDrills() {
        XCTAssertEqual(String(TypingTarget(word: "ちょう", language: "ja").canonicalKeys), "chou")
        XCTAssertEqual(TypingTarget(word: "나비", language: "ko").canonicalKeys, Array("ㄴㅏㅂㅣ"))
        let drill = TypingTarget(word: "asdf", language: "ja", raw: true)
        XCTAssertEqual(drill.step("as"), .next("d"))
        XCTAssertEqual(drill.step("asdf"), .complete)
    }

    func testKeyStatsAndSaveRoundTrip() throws {
        var p = GameProgress()
        p.record(key: "f", correct: true)
        p.record(key: "f", correct: false)
        XCTAssertEqual(p.keyStats["f"]?.accuracy, 0.5)
        let back = try JSONDecoder().decode(GameProgress.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
    }

    func testIslandsFollowKeyboardRegionsInEveryPracticeLanguage() throws {
        let world = try World.bundled()
        for lang in World.languages where lang != "zh" {
            let layout = KeyboardLayout.forLanguage(lang)
            var placed = Set<String>()
            for island in Island.allCases {
                for entry in island.words(world: world, language: lang) {
                    let target = TypingTarget(word: entry.word, language: lang, raw: entry.id.hasPrefix("drill."))
                    let keys = target.canonicalKeys
                    XCTAssertFalse(keys.isEmpty, "\(lang) \(entry.word)")
                    XCTAssertTrue(keys.allSatisfy { island.allows($0, layout) }, "\(lang) \(island) \(entry.word) uses a later key")
                    XCTAssertTrue(placed.insert(entry.id).inserted || entry.id.hasPrefix("drill."), "\(lang) \(entry.id) twice")
                }
            }
            XCTAssertGreaterThanOrEqual(Island.home.stages(world: world, language: lang).count, 2,
                                        "\(lang): the home-row island needs several stages (design 03 shows 1-3)")
            for island in Island.allCases {
                XCTAssertGreaterThanOrEqual(island.stages(world: world, language: lang).count, 1,
                                            "\(lang): \(island) must not be empty (12-23 numbers/symbols were)")
            }
            let words = placed.filter { !$0.hasPrefix("drill.") && !$0.hasPrefix("home.") }.count
            XCTAssertGreaterThanOrEqual(words, 80, "\(lang): only \(words) of 108 words reachable on the map")
        }
    }

    func testStagesUnlockInOrderAcrossIslands() throws {
        let world = try World.bundled()
        let homeStages = Island.home.stages(world: world, language: "en").count
        XCTAssertGreaterThanOrEqual(homeStages, 2)
        var p = GameProgress()
        XCTAssertTrue(Island.home.isOpen(stage: 0, progress: p, stagesInPrevious: 0))
        XCTAssertFalse(Island.home.isOpen(stage: 1, progress: p, stagesInPrevious: 0))
        p.stars[Island.home.stageID(0)] = 1
        XCTAssertTrue(Island.home.isOpen(stage: 1, progress: p, stagesInPrevious: 0))
        XCTAssertFalse(Island.top.isOpen(stage: 0, progress: p, stagesInPrevious: homeStages))
        p.stars[Island.home.stageID(homeStages - 1)] = 2
        XCTAssertTrue(Island.top.isOpen(stage: 0, progress: p, stagesInPrevious: homeStages))
    }
}
