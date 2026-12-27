import Foundation

enum APIError: LocalizedError {
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The controller returned an unexpected response."
        case .server(let message):
            return message
        }
    }
}

struct DeviceInfo: Identifiable, Equatable {
    var id: String { identifier.isEmpty ? address : identifier }
    let name: String
    let address: String
    let identifier: String
}

struct PlayingInfo: Equatable {
    let title: String
    let artist: String
    let app: String
}

final class APIClient {
    private let session: URLSession
    private let baseURL: URL

    init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 40
        config.timeoutIntervalForResource = 45
        session = URLSession(configuration: config)
    }

    func status() async throws -> (connected: Bool, deviceName: String, deviceAddress: String) {
        let json = try await get("/api/status")
        let connected = json["connected"] as? Bool ?? false
        let device = json["device"] as? [String: Any] ?? [:]
        return (
            connected,
            device["name"] as? String ?? "",
            device["address"] as? String ?? ""
        )
    }

    func scan() async throws -> [DeviceInfo] {
        let json = try await post("/api/devices/scan")
        try ensureSuccess(json)
        let raw = json["devices"] as? [[String: Any]] ?? []
        return raw.compactMap { item in
            guard let address = item["address"] as? String else { return nil }
            return DeviceInfo(
                name: item["name"] as? String ?? address,
                address: address,
                identifier: item["identifier"] as? String ?? ""
            )
        }
    }

    func setDevice(_ device: DeviceInfo) async throws {
        let json = try await post("/api/devices/set", body: [
            "name": device.name,
            "address": device.address,
        ])
        try ensureSuccess(json)
    }

    func connect() async throws -> String {
        let json = try await post("/api/connect")
        if json["success"] as? Bool == true {
            return json["message"] as? String ?? "Connected"
        }
        throw APIError.server(json["message"] as? String ?? json["error"] as? String ?? "Connect failed")
    }

    func disconnect() async throws {
        _ = try await post("/api/disconnect")
    }

    func control(_ action: String) async throws {
        let json = try await post("/api/control/\(action)")
        try ensureSuccess(json)
    }

    func playing() async throws -> PlayingInfo? {
        let json = try await get("/api/playing")
        guard json["success"] as? Bool == true else { return nil }
        guard let playing = json["playing"] as? [String: Any] else { return nil }
        return PlayingInfo(
            title: playing["title"] as? String ?? "",
            artist: playing["artist"] as? String ?? "",
            app: playing["app"] as? String ?? ""
        )
    }

    private func get(_ path: String) async throws -> [String: Any] {
        try await send(path: path, method: "GET", body: nil)
    }

    private func post(_ path: String, body: [String: Any]? = nil) async throws -> [String: Any] {
        try await send(path: path, method: "POST", body: body)
    }

    private func send(path: String, method: String, body: [String: Any]?) async throws -> [String: Any] {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.invalidResponse
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.invalidResponse
        }
        return json
    }

    private func ensureSuccess(_ json: [String: Any]) throws {
        if json["success"] as? Bool == false {
            throw APIError.server(json["error"] as? String ?? json["message"] as? String ?? "Request failed")
        }
    }
}
