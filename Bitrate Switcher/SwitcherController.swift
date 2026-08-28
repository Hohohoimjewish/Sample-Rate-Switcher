//
//  SwitcherController.swift
//  Bitrate Switcher
//
//  Ties the Apple Music sample-rate detector to the Core Audio output device.
//  Owns all observable UI state.
//

import CoreAudio
import Foundation

/// A single line in the activity log shown in the advanced window.
struct LogEntry: Identifiable {
    let id: Int
    let time: Date
    let text: String
}

@MainActor
@Observable
final class SwitcherController {

    // MARK: - Settings (persisted)

    /// When on, the output device follows Apple Music automatically.
    var autoSwitchEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoSwitchEnabled, forKey: Self.autoKey)
            if autoSwitchEnabled {
                detector.start()
                log("Automatic matching enabled.")
            } else {
                detector.stop()
                log("Automatic matching disabled.")
            }
        }
    }

    // MARK: - Live state

    private(set) var deviceName = "—"
    private(set) var currentDeviceRate: Double?
    private(set) var detectedRate: Double?
    private(set) var supportedRates: [Double] = []
    private(set) var entries: [LogEntry] = []

    private let detector = SampleRateDetector()
    private var nextLogID = 0
    private static let autoKey = "autoSwitchEnabled"
    private static let maxLogEntries = 200

    // MARK: - Init

    init() {
        autoSwitchEnabled = UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true

        detector.onDetect = { [weak self] rate in self?.handleDetected(rate) }
        detector.onDiagnostic = { [weak self] text in self?.log(text) }

        refreshDevice()
        installDefaultDeviceListener()

        if autoSwitchEnabled { detector.start() }
    }

    // MARK: - Device info

    /// Re-reads the current default output device's name, rate and capabilities.
    func refreshDevice() {
        guard let device = AudioOutputDevice.defaultDeviceID else {
            deviceName = "No output device"
            currentDeviceRate = nil
            supportedRates = []
            return
        }
        deviceName = AudioOutputDevice.name(of: device)
        currentDeviceRate = AudioOutputDevice.currentSampleRate(of: device)
        supportedRates = AudioOutputDevice.supportedSampleRates(of: device)
    }

    /// Re-reads the device and asks Music for its current rate right now.
    func recheck() {
        refreshDevice()
        detector.queryNow(reason: "manual refresh")
    }

    // MARK: - Switching

    private func handleDetected(_ rate: Double) {
        detectedRate = rate
        guard autoSwitchEnabled else {
            log("Detected \(AudioOutputDevice.format(rate)) (automatic matching off).")
            return
        }
        apply(rate, source: "auto")
    }

    /// Manually forces the output device to a specific rate.
    func manualSet(_ rate: Double) {
        apply(rate, source: "manual")
    }

    private func apply(_ detected: Double, source: String) {
        guard let device = AudioOutputDevice.defaultDeviceID else {
            log("No output device to switch.")
            return
        }
        let supported = AudioOutputDevice.supportedSampleRates(of: device)
        let target = AudioOutputDevice.bestSupportedRate(for: detected, among: supported) ?? detected

        if let current = AudioOutputDevice.currentSampleRate(of: device), abs(current - target) < 1 {
            log("Already at \(AudioOutputDevice.format(target)).")
            refreshDevice()
            return
        }

        if AudioOutputDevice.setSampleRate(target, on: device) {
            log("Switched to \(AudioOutputDevice.format(target)) (\(source)).")
        } else {
            log("Failed to set \(AudioOutputDevice.format(target)).")
        }
        refreshDevice()
    }

    // MARK: - Default-device change listener

    private func installDefaultDeviceListener() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main
        ) { [weak self] _, _ in
            Task { @MainActor in
                self?.refreshDevice()
                self?.log("Output device changed.")
            }
        }
    }

    // MARK: - Logging

    func log(_ text: String) {
        entries.append(LogEntry(id: nextLogID, time: Date(), text: text))
        nextLogID += 1
        if entries.count > Self.maxLogEntries {
            entries.removeFirst(entries.count - Self.maxLogEntries)
        }
    }

    func clearLog() {
        entries.removeAll()
    }
}
