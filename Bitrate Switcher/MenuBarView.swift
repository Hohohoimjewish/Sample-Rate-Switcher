//
//  MenuBarView.swift
//  Bitrate Switcher
//
//  The compact panel shown from the menu bar icon.
//

import AppKit
import SwiftUI

struct MenuBarView: View {
    @Bindable var controller: SwitcherController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sample Rate Switcher")
                .font(.headline)

            Divider()

            statusRow("Output", controller.deviceName)
            statusRow("Device rate", controller.currentDeviceRate.map(AudioOutputDevice.format) ?? "—")
            statusRow("Music rate", controller.detectedRate.map(AudioOutputDevice.format) ?? "—")

            Toggle("Match Apple Music automatically", isOn: $controller.autoSwitchEnabled)
                .toggleStyle(.switch)
                .padding(.vertical, 2)

            if !controller.supportedRates.isEmpty {
                Divider()
                Text("Set manually")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                manualRateGrid
            }

            Divider()

            Button("Advanced…") {
                openWindow(id: "advanced")
                NSApp.activate(ignoringOtherApps: true)
            }
            Button("Quit Sample Rate Switcher") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(12)
        .frame(width: 264)
    }

    private var manualRateGrid: some View {
        let columns = [GridItem(.adaptive(minimum: 72), spacing: 6)]
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(controller.supportedRates, id: \.self) { rate in
                Button {
                    controller.manualSet(rate)
                } label: {
                    Text(AudioOutputDevice.format(rate))
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(isCurrent(rate) ? .accentColor : nil)
            }
        }
    }

    private func isCurrent(_ rate: Double) -> Bool {
        guard let current = controller.currentDeviceRate else { return false }
        return abs(current - rate) < 1
    }

    private func statusRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
        .font(.callout)
    }
}
