import Darwin
import Foundation

final class BackendProcess {
    static let shared = BackendProcess()

    let host: String
    let port: Int
    let logFile: URL

    private var process: Process?
    private var startedByUs = false

    var baseURL: URL {
        URL(string: "http://\(host):\(port)")!
    }

    private init() {
        host = ProcessInfo.processInfo.environment["ATV_HOST"] ?? "127.0.0.1"
        port = Int(ProcessInfo.processInfo.environment["ATV_PORT"] ?? "") ?? 5678
        let logs = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/apple-tv-controller", isDirectory: true)
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        logFile = logs.appendingPathComponent("app.log")
    }

    func start() {
        if isPortOpen() {
            startedByUs = false
            return
        }

        guard let executable = backendExecutable() else {
            appendLog("Menu bar app could not find the bundled Apple TV backend.")
            return
        }

        if !FileManager.default.fileExists(atPath: logFile.path) {
            FileManager.default.createFile(atPath: logFile.path, contents: nil)
        }

        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = executable.deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["ATV_HOST"] = host
        environment["ATV_PORT"] = String(port)
        environment["ATV_LOG_FILE"] = logFile.path
        process.environment = environment

        if let handle = try? FileHandle(forWritingTo: logFile) {
            handle.seekToEndOfFile()
            process.standardOutput = handle
            process.standardError = handle
        }

        do {
            try process.run()
            self.process = process
            startedByUs = true
        } catch {
            appendLog("Failed to start backend: \(error.localizedDescription)")
        }
    }

    func stop() {
        guard startedByUs, let process, process.isRunning else { return }
        process.terminate()
        process.waitUntilExit()
        self.process = nil
        startedByUs = false
    }

    func isPortOpen() -> Bool {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(port).bigEndian
        inet_pton(AF_INET, host == "localhost" ? "127.0.0.1" : host, &addr.sin_addr)

        let sock = socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { close(sock) }

        let result = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                Darwin.connect(sock, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    private func backendExecutable() -> URL? {
        let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("backend", isDirectory: true)
            .appendingPathComponent("atv-backend")
        if let bundled, FileManager.default.isExecutableFile(atPath: bundled.path) {
            return bundled
        }

        if let override = ProcessInfo.processInfo.environment["ATV_BACKEND"],
           FileManager.default.isExecutableFile(atPath: override) {
            return URL(fileURLWithPath: override)
        }
        return nil
    }

    private func appendLog(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) - \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: logFile.path),
           let handle = try? FileHandle(forWritingTo: logFile) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: logFile)
        }
    }
}
