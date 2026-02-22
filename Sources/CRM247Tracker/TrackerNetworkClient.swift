import Foundation

struct NetworkResponse {
    let ok: Bool
    let statusCode: Int
    let json: [String: Any]?
    let rawBody: String
}

final class TrackerNetworkClient {
    private let endpointBase: URL
    private let timeout: TimeInterval
    private let session: URLSession

    init(endpointBase: URL, timeout: TimeInterval) {
        self.endpointBase = endpointBase
        self.timeout = timeout
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: configuration)
    }

    func postJSON(path: String, bodyObject: Any) -> NetworkResponse {
        let base = endpointBase.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let suffix = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: "\(base)/\(suffix)") else {
            return NetworkResponse(ok: false, statusCode: 0, json: nil, rawBody: "")
        }

        guard JSONSerialization.isValidJSONObject(bodyObject),
              let bodyData = try? JSONSerialization.data(withJSONObject: bodyObject, options: []) else {
            return NetworkResponse(ok: false, statusCode: 0, json: nil, rawBody: "")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyData

        let semaphore = DispatchSemaphore(value: 0)
        var result = NetworkResponse(ok: false, statusCode: 0, json: nil, rawBody: "")

        session.dataTask(with: request) { data, response, _ in
            defer { semaphore.signal() }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let rawBody = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0, options: []) } as? [String: Any]
            result = NetworkResponse(ok: (200...299).contains(statusCode), statusCode: statusCode, json: json, rawBody: rawBody)
        }.resume()

        _ = semaphore.wait(timeout: .now() + timeout + 1)
        return result
    }
}
