import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: ClipboardStore
    @State private var accessibilityTrusted = PasteController.hasAccessibilityPermission
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section("Keyboard") {
                LabeledContent("Open clipboard history", value: "⌘⇧V")
            }

            Section("Startup") {
                Toggle("Launch Clipboard Deck at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: updateLaunchAtLogin
                ))
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Automatic paste") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(accessibilityTrusted ? "Enabled" : "Permission required")
                        Text(
                            accessibilityTrusted
                                ? "Selected entries can be pasted into the previous app."
                                : "Without permission, selections are copied for manual paste."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !accessibilityTrusted {
                        Button("Grant Accessibility Access") {
                            PasteController.requestAccessibilityPermission()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                                accessibilityTrusted =
                                    PasteController.hasAccessibilityPermission
                            }
                        }
                    }
                }
            }

            Section("Privacy") {
                Text(
                    "Clipboard text is stored locally in Application Support and is never transmitted."
                )
                Toggle("Pause clipboard capture", isOn: $store.isPaused)
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 520, height: 380)
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
            loginItemError = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginItemError = error.localizedDescription
        }
    }
}
