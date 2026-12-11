import SwiftUI

@main
struct FieldCheckApp: App {
    private let model = Result {
        var filename = "inspection.json"
        var endpoint = URL(string: "http://127.0.0.1:8000/submissions")!
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let value = environment["FIELDCHECK_TEST_RUN"], let id = UUID(uuidString: value) {
            filename = "test-\(id.uuidString).json"
            if let value = environment["FIELDCHECK_TEST_ENDPOINT"], let url = URL(string: value) {
                endpoint = url
            }
        }
        #endif
        return try InspectionModel(
            store: InspectionStore(file: URL.applicationSupportDirectory
                .appending(path: "FieldCheck").appending(path: filename)),
            client: HTTPSubmissionClient(endpoint: endpoint)
        )
    }

    var body: some Scene {
        WindowGroup {
            switch model {
            case .success(let model):
                ChecklistView(model: model)
            case .failure:
                ContentUnavailableView(
                    "Checklist unavailable", systemImage: "exclamationmark.circle",
                    description: Text("FieldCheck couldn't open the saved checklist.")
                )
            }
        }
    }
}
