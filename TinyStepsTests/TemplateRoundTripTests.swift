import Foundation
import XCTest
@testable import TinySteps

final class TemplateRoundTripTests: XCTestCase {
    private let edits = [
        ("zh-Hans", "只把蓝笔放回笔筒"),
        ("en", "Put just the blue pen back in the holder"),
        ("ja", "青いペンだけをペン立てに戻す")
    ]

    @MainActor
    private func participant(_ template: Plan, reminder: Int) throws -> StepsStore {
        let store = StepsStore(arguments: ["test", "-demo", "empty"])
        store.saveTemplate(template)
        var personal = template
        let first = try XCTUnwrap(personal.steps.indices.first)
        personal.steps[first].title = "Private note \(reminder)"
        store.saveRoutine(personal)
        let routine = try XCTUnwrap(store.data.routines.first)
        store.data.routines[0].reminder = reminder
        store.data.reminder = reminder + 30
        store.start(routine.plan, routine: routine.id)
        store.knock(try XCTUnwrap(store.data.current), reduce: true)
        XCTAssertEqual(store.data.current?.routineID, routine.id)
        XCTAssertEqual(store.data.current?.done.count, 1)
        store.alert = nil
        return store
    }

    private func ids(_ plan: Plan) throws -> Set<UUID> {
        let id = try XCTUnwrap(UUID(uuidString: plan.id))
        return Set(plan.steps.map(\.id) + [id])
    }

    private func checkCopy(_ plan: Plan, of source: Plan, seen: inout Set<UUID>) throws {
        try plan.validate()
        XCTAssertEqual(plan.title, source.title)
        XCTAssertEqual(plan.category, source.category)
        XCTAssertEqual(plan.steps.map(\.title), source.steps.map(\.title), source.title)
        XCTAssertEqual(plan.steps.map(\.minutes), source.steps.map(\.minutes), source.title)
        let fresh = try ids(plan)
        XCTAssertEqual(fresh.count, source.steps.count + 1)
        XCTAssertTrue(fresh.isDisjoint(with: seen), source.title)
        seen.formUnion(fresh)
    }

    @MainActor
    private func receive(_ source: Plan, byFile: Bool, in store: StepsStore, seen: inout Set<UUID>) throws -> Plan {
        let before = store.data
        let bytes: Data
        let draft: Plan
        if byFile {
            bytes = try Transfer.template(source)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tinysteps")
            try bytes.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            store.importTemplate(url)
            guard case let .editor(plan, .imported)? = store.path.last else {
                XCTFail("Expected imported preview for \(source.title)")
                throw Problem.file
            }
            draft = plan
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        } else {
            let code = try Transfer.code(source)
            draft = try Transfer.fromCode(code)
            let prefix = "tinysteps:1:"
            XCTAssertTrue(code.hasPrefix(prefix))
            bytes = try XCTUnwrap(Data(base64Encoded: String(code.dropFirst(prefix.count))))
        }
        XCTAssertEqual(store.data, before)

        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertEqual(Set(root.keys), ["format", "plan"])
        XCTAssertEqual(root["format"] as? String, "tinysteps.plan.1")
        let body = try XCTUnwrap(root["plan"] as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["id", "title", "category", "steps"])
        let steps = try XCTUnwrap(body["steps"] as? [[String: Any]])
        for step in steps { XCTAssertEqual(Set(step.keys), ["id", "title", "minutes"]) }
        let wire = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: body))
        try checkCopy(wire, of: source, seen: &seen)
        try checkCopy(draft, of: source, seen: &seen)
        return draft
    }

    @MainActor
    private func saveNew(_ draft: Plan, in store: StepsStore) throws -> Plan {
        var expected = store.data
        expected.custom.insert(draft, at: 0)
        store.saveTemplate(draft, mode: .imported)
        XCTAssertEqual(store.data, expected, draft.title)
        return try XCTUnwrap(store.data.custom.first { $0.id == draft.id })
    }

    @MainActor
    private func roundTrip(fileFirst: Bool) throws {
        for (language, replacement) in edits {
            let desk = try XCTUnwrap(Catalog.plans(language: language).first { $0.id == "desk" })
            let sender = try participant(desk.copy(), reminder: 440)
            let recipient = try participant(desk.copy(), reminder: 820)
            let original = sender.data
            let source = try XCTUnwrap(original.custom.first)
            var seen = Set<UUID>()
            for data in [original, recipient.data] {
                seen.insert(data.version)
                seen.formUnion(data.routines.map(\.id))
                seen.formUnion(data.runs.map(\.revision))
                for plan in data.custom + data.routines.map(\.plan) + data.runs.map(\.plan) {
                    seen.formUnion(try ids(plan))
                }
            }

            var draft = try receive(source, byFile: fileFirst, in: recipient, seen: &seen)
            let index = 2
            guard source.steps.indices.contains(index), draft.steps.indices.contains(index) else {
                return XCTFail("Missing third desk step for \(language)")
            }
            XCTAssertNotEqual(source.steps[index].title, replacement)
            draft.steps[index].title = replacement
            let saved = try saveNew(draft, in: recipient)
            let afterEdit = recipient.data
            XCTAssertEqual(sender.data, original)

            let reply = try receive(saved, byFile: !fileFirst, in: sender, seen: &seen)
            let returned = try saveNew(reply, in: sender)
            XCTAssertEqual(recipient.data, afterEdit)
            XCTAssertEqual(sender.data.custom, [returned, source])
            var titles = source.steps.map(\.title)
            titles[index] = replacement
            XCTAssertEqual(returned.steps.map(\.title), titles, language)

            sender.start(returned)
            let fresh = try XCTUnwrap(sender.data.current)
            XCTAssertEqual(sender.data.recent.first, returned.id)
            XCTAssertNil(fresh.routineID)
            XCTAssertTrue(fresh.done.isEmpty)
            try checkCopy(fresh.plan, of: returned, seen: &seen)
            XCTAssertEqual(sender.data.runs, [fresh] + original.runs)
            XCTAssertEqual(sender.data.routines, original.routines)
            XCTAssertEqual(sender.data.reminder, original.reminder)
        }
    }

    @MainActor
    func testLocalizedFileEditedAndReturnedByCode() async throws {
        try roundTrip(fileFirst: true)
    }

    @MainActor
    func testLocalizedCodeEditedAndReturnedByFile() async throws {
        try roundTrip(fileFirst: false)
    }

    @MainActor
    func testReplayingSixtyStepCodeKeepsEarlierEditSeparateFromNewCopy() async throws {
        let catalog = Catalog.plans(language: "ja")
        var source = try XCTUnwrap(catalog.first { $0.id == "desk" }).copy()
        source.steps = Array(catalog.flatMap(\.steps).prefix(60))
        let code = try Transfer.code(source)
        let store = StepsStore(arguments: ["test", "-demo", "empty"])
        var earlier = try saveNew(Transfer.fromCode(code), in: store)
        let later = try saveNew(Transfer.fromCode(code), in: store)
        var seen = try ids(earlier)
        try checkCopy(later, of: source, seen: &seen)
        XCTAssertEqual(earlier.steps.count, 60)
        let last = try XCTUnwrap(earlier.steps.indices.last)
        earlier.steps[last].title = "最後に机の上を確認する"
        store.saveTemplate(earlier, mode: .preview)
        XCTAssertEqual(store.data.custom, [later, earlier])
        let saved = try XCTUnwrap(store.data.custom.first { $0.id == earlier.id })
        let reply = try Transfer.importPlan(Transfer.template(saved))
        try checkCopy(reply, of: earlier, seen: &seen)
        XCTAssertNotEqual(reply.steps.last?.title, later.steps.last?.title)
    }
}
