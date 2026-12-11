import Foundation
import Testing
@testable import FieldCheckCore

private actor TestServer: SubmissionClient {
    enum Mode { case offline, loseReceipt, normal }

    private(set) var received: [UUID] = []
    private(set) var saved: [UUID: Inspection] = [:]
    private var mode: Mode = .offline

    func setMode(_ mode: Mode) {
        self.mode = mode
    }

    func submit(_ inspection: Inspection) async throws {
        received.append(inspection.id)
        guard mode != .offline else { throw URLError(.notConnectedToInternet) }
        saved[inspection.id] = inspection
        if mode == .loseReceipt { throw URLError(.networkConnectionLost) }
    }
}

struct InspectionTests {
    @Test @MainActor func draftSurvivesRelaunchAndRequiresFailureNote() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        let server = TestServer()
        let model = try InspectionModel(store: store, client: server)
        model.update(Answer(outcome: .passed), for: "guards")
        model.update(Answer(outcome: .passed), for: "controls")
        model.update(Answer(outcome: .failed, note: "   "), for: "leaks")
        #expect(!model.inspection.isComplete)

        let relaunched = try InspectionModel(store: store, client: server)
        #expect(relaunched.inspection == model.inspection)
        #expect(relaunched.inspection.status == .draft)
        relaunched.update(Answer(outcome: .failed, note: "Oil under the pump"), for: "leaks")
        #expect(relaunched.inspection.isComplete)
    }

    @Test @MainActor func offlineSubmissionRetriesWithSameIDAfterRelaunch() async throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        let server = TestServer()
        let model = try InspectionModel(store: store, client: server)
        for check in Check.checklist {
            model.update(Answer(outcome: .passed), for: check.id)
        }
        let id = model.inspection.id
        await model.sync()
        #expect(try store.load().status == .pending)

        let relaunched = try InspectionModel(store: store, client: server)
        await server.setMode(.loseReceipt)
        await relaunched.sync()
        #expect(relaunched.inspection.status == .pending)
        #expect(await server.saved.count == 1)

        await server.setMode(.normal)
        await relaunched.sync()
        #expect(try store.load().status == .submitted)
        #expect(await server.received == [id, id, id])
        #expect(await server.saved.count == 1)
    }

    private func temporaryStore() -> InspectionStore {
        InspectionStore(file: FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "inspection.json"))
    }
}
