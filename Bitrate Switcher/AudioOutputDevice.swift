//
//  AudioOutputDevice.swift
//  Bitrate Switcher
//
//  Thin, dependency-free wrapper around Core Audio for reading and controlling
//  the default output device's nominal sample rate.
//

import CoreAudio
import Foundation

/// Namespace of stateless Core Audio helpers. All calls are `nonisolated` so they
/// can be used from any thread (Core Audio's HAL is safe to query off the main actor).
enum AudioOutputDevice {

    /// The common sample rates we care about, in Hz.
    nonisolated static let standardRates: [Double] =
        [44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000]

    /// The system's current default output device, or `nil` if there is none.
    nonisolated static var defaultDeviceID: AudioObjectID? {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    /// Human-readable name of a device.
    nonisolated static func name(of device: AudioObjectID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name)
        guard status == noErr, let value = name?.takeRetainedValue() else { return "Unknown Device" }
        return value as String
    }

    /// The device's current nominal sample rate in Hz, or `nil` on failure.
    nonisolated static func currentSampleRate(of device: AudioObjectID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &rate)
        return status == noErr ? Double(rate) : nil
    }

    /// All nominal sample rates the device supports, sorted ascending.
    nonisolated static func supportedSampleRates(of device: AudioObjectID) -> [Double] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyAvailableNominalSampleRates,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr else { return [] }
        let count = Int(size) / MemoryLayout<AudioValueRange>.size
        guard count > 0 else { return [] }
        var ranges = [AudioValueRange](repeating: AudioValueRange(), count: count)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &ranges) == noErr else { return [] }
        // Each entry is typically a discrete rate (min == max). Collect distinct maxima.
        var rates = Set<Double>()
        for range in ranges { rates.insert(range.mMaximum) }
        return rates.sorted()
    }

    /// Sets the nominal sample rate. Returns `true` on success.
    @discardableResult
    nonisolated static func setSampleRate(_ rate: Double, on device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var value = Float64(rate)
        let size = UInt32(MemoryLayout<Float64>.size)
        return AudioObjectSetPropertyData(device, &address, 0, nil, size, &value) == noErr
    }

    /// Picks the best device rate to represent a detected source rate:
    /// exact match if available, otherwise the smallest supported integer multiple
    /// (keeps 44.1 vs 48 kHz families aligned), otherwise the closest supported rate.
    nonisolated static func bestSupportedRate(for detected: Double, among supported: [Double]) -> Double? {
        guard !supported.isEmpty else { return nil }
        if let exact = supported.first(where: { abs($0 - detected) < 1 }) { return exact }
        let multiples = supported
            .filter { $0 >= detected && abs(($0 / detected).rounded() * detected - $0) < 1 }
            .sorted()
        if let smallestMultiple = multiples.first { return smallestMultiple }
        return supported.min(by: { abs($0 - detected) < abs($1 - detected) })
    }

    /// Formats a rate in Hz as a compact kHz string, e.g. `44.1 kHz`, `96 kHz`.
    nonisolated static func format(_ hz: Double) -> String {
        let khz = hz / 1000
        if khz == khz.rounded() { return "\(Int(khz)) kHz" }
        return String(format: "%.1f kHz", khz)
    }
}
