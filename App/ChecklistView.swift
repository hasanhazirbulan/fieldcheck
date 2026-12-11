import SwiftUI

struct ChecklistView: View {
    let model: InspectionModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var activeNote: String?
    @State private var selectedCheck: Check?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                masthead
                overview
                VStack(alignment: .leading, spacing: 12) {
                    checksHeading
                    VStack(spacing: 0) {
                        ForEach(Check.checklist) { check in
                            if check.id != Check.checklist.first?.id { Divider().padding(.leading, 53) }
                            checkRow(check)
                        }
                    }
                    .background(surface, in: RoundedRectangle(cornerRadius: 17))
                    .overlay {
                        RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.08))
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
        }
        .background(canvas.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.inspection.status != .submitted { actionBar }
        }
        .sheet(isPresented: Binding(
            get: { selectedCheck != nil },
            set: { if !$0 { selectedCheck = nil } }
        )) {
            if let selectedCheck {
                checkSheet(selectedCheck)
            }
        }
        .task(id: shouldRetry) {
            while shouldRetry && !Task.isCancelled {
                await model.sync()
                do { try await Task.sleep(for: .seconds(5)) }
                catch { return }
            }
        }
    }

    private var masthead: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color(red: 0.12, green: 0.25, blue: 0.29),
                            in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            Text("FieldCheck")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(statusTitle, systemImage: statusIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(mint)
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .background(.white.opacity(0.09), in: Capsule())
                .accessibilityIdentifier("inspection-status")

            VStack(alignment: .leading, spacing: 4) {
                Text("Hydraulic press")
                    .font(.system(.largeTitle, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("HP-01 · Equipment safety inspection")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }

            if let message = model.message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.87))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("\(completedCount) of \(Check.checklist.count) checks complete")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                HStack(spacing: 5) {
                    ForEach(Check.checklist) { check in
                        Capsule()
                            .fill(model.inspection.isComplete(checkID: check.id) ? mint : .white.opacity(0.2))
                            .frame(height: 5)
                    }
                }
                .accessibilityHidden(true)
            }
            .foregroundStyle(.white.opacity(0.87))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [
                    Color(red: 0.09, green: 0.17, blue: 0.23),
                    Color(red: 0.13, green: 0.27, blue: 0.29)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    private var checksHeading: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.inspection.status == .draft ? "Safety checks" : "Inspection results")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if model.inspection.isComplete {
                Text("\(passedCount) passed · \(Check.checklist.count - passedCount) failed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func checkRow(_ check: Check) -> some View {
        let answer = model.inspection.answers[check.id] ?? Answer()
        if model.inspection.status == .draft {
            Button {
                selectedCheck = check
            } label: {
                checkSummary(check, answer: answer, editable: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-\(check.id)")
        } else {
            checkSummary(check, answer: answer, editable: false)
        }
    }

    private func checkSummary(_ check: Check, answer: Answer, editable: Bool) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol(for: check.id))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 34, height: 34)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(check.title)
                    .font(.subheadline.weight(.semibold))
                if answer.outcome == .passed {
                    Label("Passed", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accent)
                } else if answer.outcome == .failed {
                    Label(model.inspection.isComplete(checkID: check.id) ? "Failed" : "Failure note needed",
                          systemImage: "exclamationmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(failure)
                    if !editable {
                        Text(answer.note)
                            .font(.subheadline)
                            .accessibilityIdentifier("issue-\(check.id)")
                    }
                } else {
                    Text("Not checked")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if editable {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(height: 34)
                    .accessibilityHidden(true)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func checkSheet(_ check: Check) -> some View {
        let answer = model.inspection.answers[check.id] ?? Answer()
        let next = Check.checklist.drop(while: { $0.id != check.id }).dropFirst()
            .first(where: { !model.inspection.isComplete(checkID: $0.id) })
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: symbol(for: check.id))
                        .font(.title.weight(.medium))
                        .foregroundStyle(accent)
                        .frame(width: 56, height: 56)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                    Text(check.title)
                        .font(.title.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(guidance(for: check.id))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { choices(for: check, answer: answer) }
                        VStack(spacing: 8) { choices(for: check, answer: answer) }
                    }
                    if answer.outcome == .failed {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Issue note · Required")
                                .font(.subheadline.weight(.semibold))
                            TextField("Describe the issue", text: note(for: check.id), axis: .vertical)
                                .focused($activeNote, equals: check.id)
                                .accessibilityIdentifier("issue-\(check.id)")
                                .lineLimit(3...6)
                                .padding(12)
                                .background(canvas, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Record check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { selectedCheck = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(next == nil ? "Done" : "Next check") {
                        activeNote = nil
                        selectedCheck = next
                    }
                    .accessibilityIdentifier("advance-check")
                    .fontWeight(.semibold)
                    .disabled(!model.inspection.isComplete(checkID: check.id))
                }
            }
        }
    }

    private func guidance(for id: String) -> String {
        switch id {
        case "guards": return "Check that the installed guards are present and secure."
        case "controls": return "Record whether the controls respond as expected during the site's approved check."
        default: return "Look for visible fluid leaks around the press."
        }
    }

    @ViewBuilder
    private func choices(for check: Check, answer: Answer) -> some View {
        choice("Pass", icon: "checkmark", outcome: .passed, tint: accent, check: check, answer: answer)
        choice("Fail", icon: "xmark", outcome: .failed, tint: failure, check: check, answer: answer)
    }

    private func choice(_ title: String, icon: String, outcome: Outcome, tint: Color,
                        check: Check, answer: Answer) -> some View {
        let selected = answer.outcome == outcome
        return Button {
            var next = answer
            next.outcome = outcome
            model.update(next, for: check.id)
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? tint : .primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 8)
                .background(selected ? tint.opacity(0.14) : canvas, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(selected ? tint.opacity(0.55) : .primary.opacity(0.08))
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(check.id)-\(title.lowercased())")
        .accessibilityLabel("\(title): \(check.title)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var actionBar: some View {
        Button {
            if model.inspection.status == .draft && !model.inspection.isComplete {
                selectedCheck = Check.checklist.first(where: { !model.inspection.isComplete(checkID: $0.id) })
            } else {
                Task { await model.sync() }
            }
        } label: {
            HStack {
                Text(actionTitle)
                Spacer()
                Image(systemName: actionIcon)
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 7)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.10, green: 0.37, blue: 0.32))
        .disabled(model.syncing)
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var actionTitle: String {
        if model.inspection.status == .pending { return "Retry sync" }
        if model.inspection.isComplete { return "Submit inspection" }
        return model.inspection.answers.isEmpty ? "Start inspection" : "Continue inspection"
    }

    private var actionIcon: String {
        if model.inspection.status == .pending { return "arrow.clockwise" }
        return model.inspection.isComplete ? "arrow.up.circle" : "arrow.right"
    }

    private var passedCount: Int {
        model.inspection.answers.values.filter { $0.outcome == .passed }.count
    }

    private var completedCount: Int {
        Check.checklist.filter { model.inspection.isComplete(checkID: $0.id) }.count
    }

    private var shouldRetry: Bool {
        scenePhase == .active && model.inspection.status == .pending && model.retryAutomatically
    }

    private var statusTitle: String {
        if model.syncing { return "Syncing…" }
        switch model.inspection.status {
        case .draft: return "Draft · Saved on device"
        case .pending: return "Pending sync"
        case .submitted: return "Submitted"
        }
    }

    private var statusIcon: String {
        switch model.inspection.status {
        case .draft: return "externaldrive"
        case .pending: return "arrow.clockwise"
        case .submitted: return "checkmark.circle.fill"
        }
    }

    private var canvas: Color {
        colorScheme == .dark ? Color(uiColor: .systemGroupedBackground) :
            Color(red: 0.95, green: 0.96, blue: 0.96)
    }
    private var surface: Color {
        Color(uiColor: .secondarySystemGroupedBackground)
    }
    private var mint: Color { Color(red: 0.65, green: 0.90, blue: 0.80) }
    private var accent: Color {
        colorScheme == .dark ? mint : Color(red: 0.10, green: 0.38, blue: 0.32)
    }
    private var failure: Color {
        colorScheme == .dark ? Color(red: 1, green: 0.69, blue: 0.62) :
            Color(red: 0.61, green: 0.20, blue: 0.15)
    }

    private func symbol(for id: String) -> String {
        switch id {
        case "guards": return "shield"
        case "controls": return "slider.horizontal.3"
        default: return "drop"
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
