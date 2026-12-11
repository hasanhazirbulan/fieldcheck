import Foundation
import Observation

struct InspectionStore {
    let file: URL

    func load() throws -> Inspection {
        do {
            return try JSONDecoder().decode(Inspection.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Inspection()
        }
    }

    func save(_ inspection: Inspection) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(inspection).write(to: file, options: .atomic)
    }
}

@MainActor
@Observable
final class InspectionModel {
    private let store: InspectionStore
    private let client: any SubmissionClient
    private(set) var inspection: Inspection
    private(set) var syncing = false
    private(set) var message: String?
    private(set) var retryAutomatically = true

    init(store: InspectionStore, client: any SubmissionClient) throws {
        self.store = store
        self.client = client
        self.inspection = try store.load()
    }

    func update(_ answer: Answer, for id: String) {
        guard inspection.status == .draft else { return }
        var next = inspection
        next.answers[id] = answer
        _ = save(next)
    }

    func sync() async {
        guard !syncing, inspection.status != .submitted else { return }
        if inspection.status == .draft {
            guard inspection.isComplete else { return }
            var queued = inspection
            queued.status = .pending
            guard save(queued) else { return }
        }

        syncing = true
        defer { syncing = false }
        do {
            try await client.submit(inspection)
            var submitted = inspection
            submitted.status = .submitted
            _ = save(submitted)
        } catch SubmissionError.conflict {
            retryAutomatically = false
            message = "The server already has a different submission for this ID."
        } catch SubmissionError.rejected {
            retryAutomatically = false
            message = "The server rejected this submission. Your checklist is still saved."
        } catch {
            message = "Saved on this device. FieldCheck will retry when the server is reachable."
        }
    }

    private func save(_ next: Inspection) -> Bool {
        do {
            try store.save(next)
            inspection = next
            message = nil
            return true
        } catch {
            message = "Unable to save changes on this device. Please try again."
            return false
        }
    }
}
