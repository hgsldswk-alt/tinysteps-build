import Foundation
import XCTest
@testable import TinySteps

final class TemplateBackupInteropTests: XCTestCase {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func stateWithHistory() throws -> StepsData {
        var data = StepsData()
        let day = try Sample.date(8)
        var custom = try XCTUnwrap(Catalog.plans(language: "ja").first { $0.id == "desk" }).copy()
        custom.steps.append(Step(title: "复查 / \"Check\" / 確認", minutes: 180))
        try data.saveTemplate(custom, premium: false)
        try data.saveRoutine(custom, premium: false)
        let routine = try XCTUnwrap(data.routines.first)
        data.routines[0].reminder = 425
        try data.start(routine.plan, routineID: routine.id, at: day, premium: false)
        try Sample.knock(&data, at: day.addingTimeInterval(60))

        var other = try XCTUnwrap(Catalog.all.first { $0.id == "water" })
        other.title = "history-only"
        try data.saveTemplate(other, premium: false)
        try data.start(other, at: day.addingTimeInterval(120), premium: false)
        for i in other.steps.indices {
            try Sample.knock(&data, at: day.addingTimeInterval(Double(i + 3) * 60))
        }
        data.hidden.insert(other.id)
        data.reminder = 1100
        data.haptics = false
        data.theme = 2
        data.gardens[Day.month(day)] = [Placement(id: "moss", x: 0.25, y: 0.75)]
        return data
    }

    private func assertCopy(_ copy: Plan, of source: Plan, _ context: String) throws {
        try copy.validate()
        XCTAssertNotNil(UUID(uuidString: copy.id), context)
        XCTAssertNotEqual(copy.id, source.id, context)
        XCTAssertTrue(Set(copy.steps.map(\.id)).isDisjoint(with: source.steps.map(\.id)), context)
        XCTAssertEqual(copy.title, source.title, context)
        XCTAssertEqual(copy.category, source.category, context)
        XCTAssertEqual(copy.steps.map(\.title), source.steps.map(\.title), context)
        XCTAssertEqual(copy.steps.map(\.minutes), source.steps.map(\.minutes), context)
    }

    func testEveryLocalizedCustomPlanSurvivesBackupAndBothShareFormats() throws {
        for language in ["zh-Hans", "en", "ja"] {
            let catalog = Catalog.plans(language: language)
            XCTAssertFalse(catalog.isEmpty, language)
            var data = StepsData()
            for plan in catalog { try data.saveTemplate(plan.copy(), premium: true) }
            let restored = try Transfer.decode(Transfer.backup(data))
            XCTAssertEqual(restored.custom.count, catalog.count, language)
            XCTAssertEqual(restored, data, language)
            for (base, saved) in zip(catalog, restored.custom.reversed()) {
                let context = "\(language) \(base.id)"
                let fileCopy = try Transfer.importPlan(Transfer.template(saved))
                let codeCopy = try Transfer.fromCode(Transfer.code(saved))
                try assertCopy(saved, of: base, context)
                try assertCopy(fileCopy, of: saved, context)
                try assertCopy(codeCopy, of: saved, context)
                try assertCopy(codeCopy, of: fileCopy, context)
            }
        }
    }

    @MainActor
    func testSavingAnActiveRoutineSharesAllStepsButNoPrivateState() async throws {
        let store = StepsStore(arguments: ["test", "-demo", "empty"])
        let before = try stateWithHistory()
        store.data = before
        let run = try XCTUnwrap(before.current)
        XCTAssertEqual(run.done.count, 1)
        let routineID = try XCTUnwrap(run.routineID)
        let completedID = try XCTUnwrap(before.lastCompletion)
        store.saveTemplate(run.remaining, mode: .active(run.id, run.revision))
        let saved = try XCTUnwrap(store.data.custom.first)
        try assertCopy(saved, of: run.plan, "active editor")
        var expected = before
        expected.custom.insert(saved, at: 0)
        XCTAssertEqual(store.data, expected)

        let prefix = "tinysteps:1:"
        let code = try Transfer.code(saved)
        XCTAssertTrue(code.hasPrefix(prefix))
        let payload = try XCTUnwrap(Data(base64Encoded: String(code.dropFirst(prefix.count))))
        let savedID = try XCTUnwrap(UUID(uuidString: saved.id))
        var seen = Set(saved.steps.map(\.id) + [savedID, before.version, run.id, run.revision, routineID, completedID])
        for bytes in [try Transfer.template(saved), payload, try Transfer.template(saved)] {
            let root = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            XCTAssertEqual(Set(root.keys), ["format", "plan"])
            XCTAssertEqual(root["format"] as? String, "tinysteps.plan.1")
            let plan = try XCTUnwrap(root["plan"] as? [String: Any])
            XCTAssertEqual(Set(plan.keys), ["id", "title", "category", "steps"])
            let steps = try XCTUnwrap(plan["steps"] as? [[String: Any]])
            for step in steps { XCTAssertEqual(Set(step.keys), ["id", "title", "minutes"]) }
            let wire = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: plan))
            try assertCopy(wire, of: run.plan, "shared fields")
            try assertCopy(wire, of: saved, "outbound template")
            let planID = try XCTUnwrap(UUID(uuidString: wire.id))
            let ids = Set(wire.steps.map(\.id) + [planID])
            XCTAssertEqual(ids.count, wire.steps.count + 1)
            XCTAssertTrue(ids.isDisjoint(with: seen))
            seen.formUnion(ids)
            let imported = try Transfer.importPlan(bytes)
            try assertCopy(imported, of: saved, "import")
            try assertCopy(imported, of: wire, "incoming identity")
        }
        XCTAssertEqual(store.data, expected)
    }

    func testReimportAndEditLeaveOriginalHistoryAndDailySnapshotIntact() throws {
        let root = try directory()
        let vault = Vault(root: root)
        let before = try vault.update { $0 = try self.stateWithHistory() }
        let daily = try XCTUnwrap(vault.backups().first)
        let source = try XCTUnwrap(before.custom.first)
        let url = root.appendingPathComponent("copy.tinysteps")
        try Transfer.template(source).write(to: url)
        var imported = try Transfer.importPlan(Transfer.read(url, limit: Transfer.planLimit))
        try assertCopy(imported, of: source, "same library")
        try vault.update { try $0.saveTemplate(imported, premium: false) }
        imported.title = "Edited copy"
        imported.steps.reverse()
        let after = try vault.update { try $0.saveTemplate(imported, premium: false) }
        var expected = before
        expected.version = after.version
        expected.custom.insert(imported, at: 0)
        let reopened = Vault(root: root)
        XCTAssertEqual(try reopened.read(), expected)
        XCTAssertEqual(try reopened.saved(daily), before)
    }

    @MainActor
    func testWrongFormatAndTruncationLeaveAnExistingImportPreviewUntouched() async throws {
        let store = StepsStore(arguments: ["test", "-demo", "empty"])
        let before = try stateWithHistory()
        store.data = before
        let backup = try Transfer.backup(before)
        let source = try XCTUnwrap(before.custom.first)
        let template = try Transfer.template(source)
        let url = try directory().appendingPathComponent("input.json")
        try template.write(to: url)
        store.importTemplate(url)
        let preview = store.path
        guard case let .editor(draft, .imported)? = preview.last else { return XCTFail("Missing import preview") }
        try assertCopy(draft, of: source, "import preview")
        XCTAssertEqual(store.data, before)
        let state = try XCTUnwrap(JSONSerialization.jsonObject(with: backup) as? [String: Any])
        let shared = try XCTUnwrap(JSONSerialization.jsonObject(with: template) as? [String: Any])
        let mixed = state.merging(shared) { _, new in new }
        let invalid: [[String: Any]] = [mixed, state.merging(["format": NSNull()]) { _, new in new },
                                        state.merging(["plan": NSNull()]) { _, new in new },
                                        shared.merging(["schema": NSNull()]) { _, new in new }]
        let conflicts = try invalid.map { try JSONSerialization.data(withJSONObject: $0) }
        for bad in [backup, Data(template.dropLast()), Data()] + conflicts {
            store.alert = nil
            try bad.write(to: url, options: .atomic)
            store.importTemplate(url)
            XCTAssertEqual(store.alert, Problem.file.localizedDescription)
            XCTAssertEqual(store.path, preview)
            XCTAssertEqual(store.data, before)
        }
        for bad in [template, Data(backup.dropLast())] + conflicts {
            XCTAssertThrowsError(try Transfer.decode(bad)) { error in
                guard case Problem.file = error else { return XCTFail("Expected invalid backup") }
            }
        }
        for bad in [backup] + conflicts {
            XCTAssertThrowsError(try Transfer.fromCode("tinysteps:1:" + bad.base64EncodedString())) { error in
                guard case Problem.file = error else { return XCTFail("Expected invalid template code") }
            }
        }
        XCTAssertEqual(try Transfer.decode(backup), before, "A routine's nested plan is not a template header")
        XCTAssertEqual(store.path, preview)
        XCTAssertEqual(store.data, before)
        store.saveTemplate(draft, mode: .imported)
        var expected = before
        expected.custom.insert(draft, at: 0)
        XCTAssertEqual(store.data, expected)
    }

    func testLegacyTemplateStillOpensAndBadStepIDsCannotBeWashedByCopy() throws {
        struct Legacy: Encodable { let format: String; let plan: Plan }
        var plan = try XCTUnwrap(stateWithHistory().custom.first)
        let old = try JSONEncoder().encode(Legacy(format: "tinysteps.plan.1", plan: plan))
        try assertCopy(Transfer.importPlan(old), of: plan, "legacy file")
        try assertCopy(Transfer.fromCode("tinysteps:1:" + old.base64EncodedString()), of: plan, "legacy code")
        plan.steps.append(try XCTUnwrap(plan.steps.first))
        XCTAssertThrowsError(try Transfer.template(plan))
        XCTAssertThrowsError(try Transfer.code(plan))
    }

    private func assertOversized<T>(_ operation: @autoclosure () throws -> T,
                                    file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try operation(), file: file, line: line) { error in
            guard case Problem.oversized = error else {
                return XCTFail("Expected size rejection, got \(error)", file: file, line: line)
            }
        }
    }

    func testOneExtraDecodedByteRejectsAnEquallyLongCodeAndReplacedFile() throws {
        XCTAssertEqual(Transfer.planLimit, 128 * 1024)
        let plan = try XCTUnwrap(stateWithHistory().custom.first)
        let url = try directory().appendingPathComponent("boundary.tinysteps")
        var bytes = try Transfer.template(plan)
        bytes.append(Data(repeating: 0x20, count: Transfer.planLimit - bytes.count))
        try bytes.write(to: url)
        let exact = "tinysteps:1:" + bytes.base64EncodedString()
        try assertCopy(Transfer.fromCode(exact), of: plan, "exact code limit")
        let read = try Transfer.read(url, limit: Transfer.planLimit)
        try assertCopy(Transfer.importPlan(read), of: plan, "exact file limit")

        bytes.append(0x20)
        let larger = "tinysteps:1:" + bytes.base64EncodedString()
        XCTAssertEqual(larger.utf8.count, exact.utf8.count)
        assertOversized(try Transfer.fromCode(larger))
        assertOversized(try Transfer.importPlan(bytes))
        try bytes.write(to: url, options: .atomic)
        assertOversized(try Transfer.read(url, limit: Transfer.planLimit))
    }

    func testValidBackupAtByteLimitAndOneByteOver() throws {
        XCTAssertEqual(Transfer.backupLimit, 32 * 1024 * 1024)
        let before = try stateWithHistory()
        let backup = try Transfer.backup(before)
        var bytes = Data(repeating: 0x20, count: Transfer.backupLimit + 1)
        bytes.replaceSubrange(0..<backup.count, with: backup)
        assertOversized(try Transfer.decode(bytes))
        bytes.removeLast()
        XCTAssertEqual(try Transfer.decode(bytes), before)
    }
}
