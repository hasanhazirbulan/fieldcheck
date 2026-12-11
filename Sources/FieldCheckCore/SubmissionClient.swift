import Foundation

protocol SubmissionClient: Sendable {
    func submit(_ inspection: Inspection) async throws
}

enum SubmissionError: Error {
    case conflict
    case rejected
    case unavailable
}

struct HTTPSubmissionClient: SubmissionClient {
    let endpoint: URL

    func submit(_ inspection: Inspection) async throws {
        struct Payload: Encodable {
            let id: String
            let answers: [String: Answer]
        }
        struct Receipt: Decodable {
            let id: String
        }

        let id = inspection.id.uuidString.lowercased()
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Payload(id: id, answers: inspection.answers))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SubmissionError.unavailable }
        switch http.statusCode {
        case 200, 201:
            guard let receipt = try? JSONDecoder().decode(Receipt.self, from: data),
                  receipt.id == id else { throw SubmissionError.unavailable }
        case 409:
            throw SubmissionError.conflict
        case 400..<500:
            throw SubmissionError.rejected
        default:
            throw SubmissionError.unavailable
        }
    }
}
