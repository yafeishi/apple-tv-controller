import AppKit
import Foundation
import ServiceManagement

@MainActor
final class ControllerModel: ObservableObject {
    @Published var serverReady = false
    @Published var connected = false
    @Published var deviceName = ""
    @Published var deviceAddress = ""
    @Published var devices: [DeviceInfo] = []
    @Published var playing: PlayingInfo?
    @Published var busy = false
    @Published var statusText = "Starting…"
    @Published var errorText = ""
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let api = APIClient(baseURL: BackendProcess.shared.baseURL)
    private var pollTask: Task<Void, Never>?
    private var holdStatus = false

    var menuBarHelp: String {
        if connected {
            return deviceName.isEmpty ? "Apple TV Controller — Connected" : "Connected to \(deviceName)"
        }
        return "Apple TV Controller"
    }

    init() {
        pollTask = Task { [weak self] in
            await self?.waitForServer()
            while !Task.isCancelled {
                await self?.refreshStatus()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    deinit {
        pollTask?.cancel()
    }

    func scan() async {
        await run("Scanning…") {
            let found = try await api.scan()
            devices = found
            holdStatus = true
            if found.isEmpty {
                statusText = "No Apple TV found"
            } else {
                statusText = "Found \(found.count) device\(found.count == 1 ? "" : "s")"
            }
        }
    }

    func select(_ device: DeviceInfo) async {
        await run("Selecting \(device.name)…") {
            try await api.setDevice(device)
            deviceName = device.name
            deviceAddress = device.address
            holdStatus = true
            statusText = "Selected \(device.name)"
        }
    }

    func connect() async {
        await run("Connecting…") {
            if deviceAddress.isEmpty {
                throw APIError.server("Scan and select an Apple TV first.")
            }
            _ = try await api.connect()
            holdStatus = false
            await refreshStatus()
        }
    }

    func disconnect() async {
        await run("Disconnecting…") {
            try await api.disconnect()
            connected = false
            playing = nil
            holdStatus = false
            statusText = "Disconnected"
        }
    }

    func send(_ action: String) async {
        await run(nil) {
            try await api.control(action)
        }
    }

    func openWebRemote() {
        NSWorkspace.shared.open(BackendProcess.shared.baseURL)
    }

    func openLogs() {
        NSWorkspace.shared.open(BackendProcess.shared.logFile.deletingLastPathComponent())
    }

    func toggleLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } catch {
            errorText = error.localizedDescription
        }
    }

    func quit() {
        NSApp.terminate(nil)
    }

    private func waitForServer() async {
        for _ in 0..<40 {
            if BackendProcess.shared.isPortOpen() {
                serverReady = true
                statusText = "Disconnected"
                await refreshStatus()
                return
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        serverReady = false
        statusText = "Server failed to start"
        errorText = "See ~/Library/Logs/apple-tv-controller/app.log"
    }

    private func refreshStatus() async {
        guard serverReady || BackendProcess.shared.isPortOpen() else { return }
        do {
            let snapshot = try await api.status()
            serverReady = true
            connected = snapshot.connected
            if !snapshot.deviceName.isEmpty {
                deviceName = snapshot.deviceName
            }
            if !snapshot.deviceAddress.isEmpty {
                deviceAddress = snapshot.deviceAddress
            }
            if snapshot.connected {
                holdStatus = false
                statusText = "Connected"
                playing = try? await api.playing()
            } else if !busy && !holdStatus {
                statusText = deviceName.isEmpty ? "Disconnected" : "Ready to connect"
                playing = nil
            } else if !snapshot.connected {
                playing = nil
            }
            if errorText.hasPrefix("See ~/Library") {
                errorText = ""
            }
        } catch {
            if !busy {
                serverReady = BackendProcess.shared.isPortOpen()
            }
        }
    }

    private func run(_ label: String?, work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        if let label {
            statusText = label
        }
        errorText = ""
        do {
            try await work()
        } catch {
            errorText = error.localizedDescription
            holdStatus = true
            if !connected {
                statusText = "Disconnected"
            }
        }
        busy = false
    }
}
