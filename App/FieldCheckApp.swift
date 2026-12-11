import SwiftUI

@main
struct FieldCheckApp: App {
    private let model = Result {
        try InspectionModel(
            store: InspectionStore(file: URL.applicationSupportDirectory
                .appending(path: "FieldCheck/inspection.json")),
            client: HTTPSubmissionClient(endpoint: URL(string: "http://127.0.0.1:8000/submissions")!)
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
