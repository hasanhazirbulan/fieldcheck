import SwiftUI

struct ChecklistView: View {
    let model: InspectionModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(statusTitle, systemImage: statusIcon)
                        .foregroundStyle(model.inspection.status == .submitted ? .green : .primary)
                    if let message = model.message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Equipment safety") {
                    ForEach(Check.checklist) { check in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(check.title).font(.headline)
                            Picker(check.title, selection: outcome(for: check.id)) {
                                Text("Not checked").tag(Outcome?.none)
                                Text("Pass").tag(Outcome?.some(.passed))
                                Text("Fail").tag(Outcome?.some(.failed))
                            }
                            .pickerStyle(.segmented)
                            if model.inspection.answers[check.id]?.outcome == .failed {
                                TextField("Describe the issue", text: note(for: check.id), axis: .vertical)
                                    .accessibilityLabel("Issue for " + check.title)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(model.inspection.status != .draft)
                }
                if model.inspection.status != .submitted {
                    Button(model.inspection.status == .draft ? "Submit inspection" : "Retry sync") {
                        Task { await model.sync() }
                    }
                    .disabled(model.syncing || !model.inspection.isComplete)
                }
            }
            .navigationTitle("FieldCheck")
        }
        .task(id: shouldRetry) {
            while shouldRetry && !Task.isCancelled {
                await model.sync()
                do { try await Task.sleep(for: .seconds(5)) }
                catch { return }
            }
        }
    }

    private var shouldRetry: Bool {
        scenePhase == .active && model.inspection.status == .pending && model.retryAutomatically
    }

    private var statusTitle: String {
        if model.syncing { return "Syncing…" }
        switch model.inspection.status {
        case .draft: return "Draft · Saved on this device"
        case .pending: return "Pending sync"
        case .submitted: return "Submitted"
        }
    }

    private var statusIcon: String {
        switch model.inspection.status {
        case .draft: return "doc.text"
        case .pending: return "arrow.clockwise"
        case .submitted: return "checkmark.circle.fill"
        }
    }

    private func outcome(for id: String) -> Binding<Outcome?> {
        Binding {
            model.inspection.answers[id]?.outcome
        } set: { value in
            var answer = model.inspection.answers[id] ?? Answer()
            answer.outcome = value
            model.update(answer, for: id)
        }
    }

    private func note(for id: String) -> Binding<String> {
        Binding {
            model.inspection.answers[id]?.note ?? ""
        } set: { value in
            var answer = model.inspection.answers[id] ?? Answer()
            answer.note = value
            model.update(answer, for: id)
        }
    }
}
