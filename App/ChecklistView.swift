import SwiftUI

struct ChecklistView: View {
    let model: InspectionModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var activeNote: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                masthead
                overview
                VStack(alignment: .leading, spacing: 12) {
                    Text("Safety checks")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Check.checklist) { check in
                        checkCard(check)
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

            Text("Equipment inspection")
                .font(.system(.title, design: .default, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            if let message = model.message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.87))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("\(completedCount) of \(Check.checklist.count) checks complete")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                ProgressView(value: Double(completedCount), total: Double(Check.checklist.count))
                    .tint(mint)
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

    private func checkCard(_ check: Check) -> some View {
        let answer = model.inspection.answers[check.id] ?? Answer()
        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: symbol(for: check.id))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 33, height: 33)
                    .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                Text(check.title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 33, alignment: .leading)
                Spacer(minLength: 0)
                if answer.outcome != nil && model.inspection.status == .draft {
                    Button("Clear") {
                        model.update(Answer(), for: check.id)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 33)
                    .accessibilityLabel("Clear \(check.title)")
                }
            }

            if model.inspection.status == .draft {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { choices(for: check, answer: answer) }
                    VStack(spacing: 8) { choices(for: check, answer: answer) }
                }
            } else if let outcome = answer.outcome {
                Label(outcome == .passed ? "Passed" : "Failed",
                      systemImage: outcome == .passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(outcome == .passed ? accent : failure)
            }

            if answer.outcome == .failed {
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.inspection.status == .draft ? "Issue note · Required" : "Issue note")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if model.inspection.status == .draft {
                        TextField("Describe the issue", text: note(for: check.id), axis: .vertical)
                            .focused($activeNote, equals: check.id)
                            .accessibilityIdentifier("issue-\(check.id)")
                            .font(.subheadline)
                            .lineLimit(2...4)
                            .padding(10)
                            .background(canvas, in: RoundedRectangle(cornerRadius: 10))
                    } else {
                        Text(answer.note)
                            .font(.subheadline)
                            .accessibilityIdentifier("issue-\(check.id)")
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(surface, in: RoundedRectangle(cornerRadius: 17))
        .overlay {
            RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.07))
                .allowsHitTesting(false)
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
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(check.id)-\(title.lowercased())")
        .accessibilityLabel("\(title): \(check.title)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var actionBar: some View {
        VStack(spacing: 8) {
            if model.inspection.status == .draft && !model.inspection.isComplete {
                Text("Complete every check and add notes for failures.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Button {
                activeNote = nil
                Task { await model.sync() }
            } label: {
                Label(model.inspection.status == .draft ? "Submit inspection" : "Retry sync",
                      systemImage: model.inspection.status == .draft ? "arrow.up.circle" : "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.10, green: 0.37, blue: 0.32))
            .disabled(model.syncing || !model.inspection.isComplete)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(.bar)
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
