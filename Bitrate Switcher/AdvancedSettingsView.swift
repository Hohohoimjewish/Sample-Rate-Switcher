//
//  AdvancedSettingsView.swift
//  Bitrate Switcher
//
//  The full window with device details, manual controls and a live activity log.
//

import SwiftUI

struct AdvancedSettingsView: View {
    @Bindable var controller: SwitcherController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            deviceSection
            manualSection
            logSection
        }
        .padding(20)
        .frame(minWidth: 460, minHeight: 520)
    }

    // MARK: - Header

    private var header: some View {
        GroupBox {
            Text("Matches your output device's sample rate to the track playing in Apple Music, so audio plays without resampling.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        }
    }

    // MARK: - Device

    private var deviceSection: some View {
        GroupBox("Output Device") {
            VStack(alignment: .leading, spacing: 10) {
                row("Device", controller.deviceName)
                row("Current rate", controller.currentDeviceRate.map(AudioOutputDevice.format) ?? "—")
                row("Detected in Music", controller.detectedRate.map(AudioOutputDevice.format) ?? "—")

                Toggle("Match Apple Music automatically", isOn: $controller.autoSwitchEnabled)
                    .toggleStyle(.switch)

                Button("Refresh") { controller.recheck() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    // MARK: - Manual

    private var manualSection: some View {
        GroupBox("Set Rate Manually") {
            if controller.supportedRates.isEmpty {
                Text("No output device available.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    let columns = [GridItem(.adaptive(minimum: 84), spacing: 8)]
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(displayRates, id: \.self) { rate in
                            Button {
                                controller.manualSet(rate)
                            } label: {
                                Text(AudioOutputDevice.format(rate))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(isCurrent(rate) ? .accentColor : nil)
                            .disabled(!isSupported(rate))
                        }
                    }

                    Text("Rates your current output device doesn't support are dimmed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(6)
            }
        }
    }

    /// Common rates always shown, merged with anything extra the device supports.
    private var displayRates: [Double] {
        let common: [Double] = [44100, 48000, 88200, 96000, 176400, 192000]
        return Array(Set(common).union(controller.supportedRates)).sorted()
    }

    private func isSupported(_ rate: Double) -> Bool {
        controller.supportedRates.contains { abs($0 - rate) < 1 }
    }

    // MARK: - Log

    private var logSection: some View {
        GroupBox {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(controller.entries) { entry in
                            HStack(alignment: .top, spacing: 8) {
                                Text(entry.time, format: .dateTime.hour().minute().second())
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Text(entry.text)
                                Spacer(minLength: 0)
                            }
                            .font(.caption)
                            .textSelection(.enabled)
                            .id(entry.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }
                .frame(minHeight: 160)
                .onChange(of: controller.entries.count) {
                    if let last = controller.entries.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            .padding(6)
        } label: {
            HStack {
                Text("Activity")
                Spacer()
                Button("Clear") { controller.clearLog() }
                    .disabled(controller.entries.isEmpty)
            }
        }
    }

    // MARK: - Helpers

    private func isCurrent(_ rate: Double) -> Bool {
        guard let current = controller.currentDeviceRate else { return false }
        return abs(current - rate) < 1
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
    }
}

#Preview {
    AdvancedSettingsView(controller: SwitcherController())
}
