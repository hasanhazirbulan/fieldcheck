import Foundation

struct Check: Identifiable, Sendable {
    let id: String
    let title: String

    static let checklist = [
        Check(id: "guards", title: "Safety guards are secure"),
        Check(id: "controls", title: "Controls respond correctly"),
        Check(id: "leaks", title: "No visible leaks")
    ]
}

enum Outcome: String, Codable, CaseIterable, Sendable {
    case passed, failed
}

struct Answer: Codable, Equatable, Sendable {
    var outcome: Outcome?
    var note = ""
}

struct Inspection: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        case draft, pending, submitted
    }

    var id = UUID()
    var answers: [String: Answer] = [:]
    var status = Status.draft

    var isComplete: Bool {
        Check.checklist.allSatisfy { check in
            guard let answer = answers[check.id], let outcome = answer.outcome else { return false }
            return outcome == .passed || !answer.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
