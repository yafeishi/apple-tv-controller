import SwiftUI

struct RemotePanel: View {
    @ObservedObject var model: ControllerModel

    private let accent = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let panel = Color(red: 0.07, green: 0.10, blue: 0.16)
    private let card = Color.white.opacity(0.08)
    private let text = Color.white
    private let muted = Color.white.opacity(0.72)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            deviceRow
            if !model.devices.isEmpty {
                deviceList
            }
            if let playing = model.playing, !(playing.title.isEmpty && playing.app.isEmpty) {
                nowPlaying(playing)
            }
            playback
            volume
            navigation
            footer
        }
        .padding(14)
        .frame(width: 320)
        .background(panel)
        .foregroundStyle(text)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "appletv.fill")
                .font(.title2)
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Apple TV Controller")
                    .font(.headline)
                    .foregroundStyle(text)
                Text(model.statusText)
                    .font(.caption)
                    .foregroundStyle(muted)
            }
            Spacer()
            Circle()
                .fill(model.connected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
        }
    }

    private var deviceRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.deviceName.isEmpty ? "No device selected" : model.deviceName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(text)
                    .lineLimit(1)
                Spacer()
                Button("Scan") {
                    Task { await model.scan() }
                }
                .disabled(model.busy || !model.serverReady)
            }
            HStack {
                if model.connected {
                    Button("Disconnect") {
                        Task { await model.disconnect() }
                    }
                    .disabled(model.busy)
                } else {
                    Button("Connect") {
                        Task { await model.connect() }
                    }
                    .disabled(model.busy || model.deviceAddress.isEmpty)
                }
                Spacer()
                if model.busy {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            if !model.errorText.isEmpty {
                Text(model.errorText)
                    .font(.caption)
                    .foregroundStyle(Color.red.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.bordered)
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.devices) { device in
                Button {
                    Task { await model.select(device) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(device.name)
                                .foregroundStyle(text)
                            Text(device.address)
                                .font(.caption2)
                                .foregroundStyle(muted)
                        }
                        Spacer()
                        if device.address == model.deviceAddress {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(accent)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(8)
                .background(card, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func nowPlaying(_ playing: PlayingInfo) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(playing.title.isEmpty ? playing.app : playing.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text([playing.artist, playing.app].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(card, in: RoundedRectangle(cornerRadius: 8))
    }

    private var playback: some View {
        VStack(spacing: 8) {
            HStack {
                remoteButton("backward.end.fill", action: "previous")
                remoteButton("playpause.fill", action: "play_pause", prominent: true)
                remoteButton("forward.end.fill", action: "next")
            }
            HStack {
                remoteButton("gobackward", action: "skip_backward")
                remoteButton("stop.fill", action: "stop")
                remoteButton("goforward", action: "skip_forward")
            }
        }
        .disabled(!model.connected || model.busy)
    }

    private var volume: some View {
        HStack {
            remoteButton("speaker.minus.fill", action: "volume_down")
            Button("Mute") {
                Task { await model.send("mute") }
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            remoteButton("speaker.plus.fill", action: "volume_up")
        }
        .disabled(!model.connected || model.busy)
    }

    private var navigation: some View {
        VStack(spacing: 8) {
            remoteButton("chevron.up", action: "up")
            HStack {
                remoteButton("chevron.left", action: "left")
                Button("OK") {
                    Task { await model.send("select") }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .frame(maxWidth: .infinity)
                remoteButton("chevron.right", action: "right")
            }
            remoteButton("chevron.down", action: "down")
            HStack {
                textButton("Menu", action: "menu")
                textButton("Home", action: "home")
                textButton("Back", action: "back")
            }
        }
        .disabled(!model.connected || model.busy)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(Color.white.opacity(0.18))
            Button("Open Web Remote") { model.openWebRemote() }
                .foregroundStyle(accent)
            Toggle("Launch at Login", isOn: Binding(
                get: { model.launchAtLogin },
                set: { _ in model.toggleLaunchAtLogin() }
            ))
            .toggleStyle(.checkbox)
            .foregroundStyle(text)
            HStack {
                Button("Open Logs") { model.openLogs() }
                Spacer()
                Button("Quit") { model.quit() }
            }
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(muted)
    }

    private func remoteButton(_ systemName: String, action: String, prominent: Bool = false) -> some View {
        Button {
            Task { await model.send(action) }
        } label: {
            Image(systemName: systemName)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.bordered)
        .tint(prominent ? accent : Color.white.opacity(0.85))
    }

    private func textButton(_ title: String, action: String) -> some View {
        Button(title) {
            Task { await model.send(action) }
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
    }
}
