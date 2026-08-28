//
//  SampleRateDetector.swift
//  Sample Rate Switcher
//
//  Detects the sample rate of the track Apple Music is currently playing by
//  asking the Music app directly through its scripting interface. This reports
//  the true *source* rate of the track (e.g. 44.1 kHz), unlike the system log,
//  which only exposes the output device's current rate.
//
//  Energy strategy: entirely event-driven. It listens for Apple Music's
//  `playerInfo` distributed notification (posted only on track / play-state
//  changes, never continuously) and runs one short `osascript` query per change.
//  Nothing runs while music is paused; there are no polling loops or timers.
//

import Foundation

@MainActor
@Observable
final class SampleRateDetector {

    /// The most recently detected source sample rate, in Hz.
    private(set) var detectedRate: Double?

    /// Called on the main actor whenever a rate is detected.
    var onDetect: ((Double) -> Void)?

    /// Called with human-readable diagnostic lines for the advanced window.
    var onDiagnostic: ((String) -> Void)?

    private var observerToken: NSObjectProtocol?

    // MARK: - Lifecycle

    /// Begins listening for Apple Music activity. Idempotent.
    func start() {
        guard observerToken == nil else { return }
        observerToken = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated { self?.handlePlayerInfo(note) }
        }
        diagnostic("Listening for Apple Music.")
        // Music may already be playing when we start.
        queryNow(reason: "startup")
    }

    /// Stops listening.
    func stop() {
        if let token = observerToken {
            DistributedNotificationCenter.default().removeObserver(token)
            observerToken = nil
            diagnostic("Stopped listening.")
        }
    }

    // MARK: - Apple Music notifications

    private func handlePlayerInfo(_ note: Notification) {
        let state = note.userInfo?["Player State"] as? String
        if state == "Playing" {
            let track = note.userInfo?["Name"] as? String ?? "track"
            queryNow(reason: "playing “\(track)”")
        }
        // Paused / Stopped: intentionally do nothing — keeps energy at zero.
    }

    // MARK: - Querying Music

    /// Asks Music for the current track's sample rate and publishes the result.
    func queryNow(reason: String) {
        Task { [weak self] in
            guard let rate = await SampleRateDetector.currentTrackSampleRate() else {
                self?.diagnostic("No sample rate reported (\(reason)).")
                return
            }
            self?.detectedRate = rate
            self?.diagnostic("Music reports \(AudioOutputDevice.format(rate)) (\(reason)).")
            self?.onDetect?(rate)
        }
    }

    /// Runs the scripting query off the main actor.
    nonisolated static func currentTrackSampleRate() async -> Double? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: runSampleRateScript())
            }
        }
    }

    /// Invokes `osascript` to read `sample rate of current track`. Returns the
    /// rate in Hz, or `nil` if Music isn't playing, the value is unavailable,
    /// or automation permission has not been granted.
    nonisolated static func runSampleRateScript() -> Double? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e", #"tell application "Music""#,
            "-e", "try",
            "-e", "if player state is playing then return sample rate of current track",
            "-e", "end try",
            "-e", "return 0",
            "-e", "end tell",
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              let value = Double(text), value > 0
        else { return nil }
        return value
    }

    private func diagnostic(_ text: String) {
        onDiagnostic?(text)
    }
}
