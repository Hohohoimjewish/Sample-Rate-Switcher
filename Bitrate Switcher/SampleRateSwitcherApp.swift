//
//  SampleRateSwitcherApp.swift
//  Sample Rate Switcher
//
//  Created by Jonathan Lewin on 8/27/26.
//

import AppKit
import SwiftUI

@main
struct SampleRateSwitcherApp: App {
    @State private var controller = SwitcherController()

    init() {
        // Menu-bar utility: no Dock icon, no default window.
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(controller: controller)
        } label: {
            Image(systemName: "waveform.circle")
        }
        .menuBarExtraStyle(.window)

        Window("Sample Rate Switcher", id: "advanced") {
            AdvancedSettingsView(controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
