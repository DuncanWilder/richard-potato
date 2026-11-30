import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.scenePhase) private var scenePhase
    @ViewState private var loginItemStatus = SMAppService.mainApp.status
    @ViewState private var loginItemError: String?

    private static let systemDefaultTag = "system-default"

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: openAtLoginBinding)

                if loginItemStatus == .requiresApproval {
                    Text("Allow Richard Potato in System Settings to open it at login.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open Login Items Settings…") {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }

                HStack {
                    Text("Shortcut")
                    Spacer()
                    Text(controller.store.shortcut.displayName)
                        .font(.body.monospaced())
                    Button(controller.store.isRecording ? "Press a key…" : "Change…") {
                        controller.store.isRecording.toggle()
                    }
                }

                Picker("Activation", selection: activationBinding) {
                    ForEach(ActivationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Picker("Insert with", selection: insertionBinding) {
                    ForEach(InsertionMethod.allCases) { method in
                        Text(method.title).tag(method)
                    }
                }

                Toggle("Add a space after dictation", isOn: trailingSpaceBinding)

                if controller.store.insertionMethod == .paste {
                    Toggle("Refine transcript before pasting", isOn: postProcessBinding)
                }

                Picker("Input device", selection: microphoneBinding) {
                    Text("System default").tag(Self.systemDefaultTag)
                    ForEach(controller.engine.inputDevices) { device in
                        Text(device.name).tag(device.uid)
                    }
                }

                Toggle("Show dictation bar", isOn: indicatorBinding)

                Button("Reveal settings file in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([controller.store.fileURL])
                }
                if let message = controller.store.storageMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            controller.refreshPermissions()
            loginItemStatus = SMAppService.mainApp.status
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                loginItemStatus = SMAppService.mainApp.status
            }
        }
        .alert(
            "Could not change Open at login",
            isPresented: Binding(
                get: { loginItemError != nil },
                set: { if !$0 { loginItemError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { loginItemError = nil }
        } message: {
            Text(loginItemError ?? "")
        }
        .onDisappear {
            controller.store.isRecording = false
        }
        .onExitCommand {
            controller.store.isRecording = false
        }
    }

    private var openAtLoginBinding: Binding<Bool> {
        Binding(
            get: { loginItemStatus == .enabled || loginItemStatus == .requiresApproval },
            set: { enabled in
                let service = SMAppService.mainApp
                do {
                    if enabled {
                        try service.register()
                    } else {
                        try service.unregister()
                    }
                } catch {
                    loginItemError = error.localizedDescription
                }
                loginItemStatus = service.status
            }
        )
    }

    private var activationBinding: Binding<ActivationMode> {
        Binding(
            get: { controller.store.activationMode },
            set: { mode in
                controller.store.activationMode = mode
                controller.store.save()
            }
        )
    }

    private var insertionBinding: Binding<InsertionMethod> {
        Binding(
            get: { controller.store.insertionMethod },
            set: { method in
                controller.store.insertionMethod = method
                controller.store.save()
            }
        )
    }

    private var microphoneBinding: Binding<String> {
        Binding(
            get: { controller.store.microphoneUID ?? Self.systemDefaultTag },
            set: { uid in
                controller.selectMicrophone(uid: uid == Self.systemDefaultTag ? nil : uid)
            }
        )
    }

    private var trailingSpaceBinding: Binding<Bool> {
        Binding(
            get: { controller.store.addSpaceAfterDictation },
            set: { enabled in
                controller.store.addSpaceAfterDictation = enabled
                controller.store.save()
            }
        )
    }

    private var postProcessBinding: Binding<Bool> {
        Binding(
            get: { controller.store.postProcessTranscript },
            set: { enabled in
                controller.store.postProcessTranscript = enabled
                controller.store.save()
            }
        )
    }

    private var indicatorBinding: Binding<Bool> {
        Binding(
            get: { controller.store.showListeningIndicator },
            set: { controller.setListeningIndicatorVisible($0) }
        )
    }
}
