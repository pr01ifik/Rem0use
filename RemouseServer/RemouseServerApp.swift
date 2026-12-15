import SwiftUI
import AppKit

@main
struct RemouseServerApp: App {
    @StateObject private var server = RemoteServer.shared
    @AppStorage(DockHider.enabledKey) private var hideDock = true

    var body: some Scene {
        MenuBarExtra("Rem0use", systemImage: server.clientName == nil ? "iphone.slash" : "iphone.radiowaves.left.and.right") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Rem0use").font(.headline)
                if let name = server.clientName {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(name, systemImage: "iphone.radiowaves.left.and.right").font(.headline)
                        if let since = server.connectedSince {
                            HStack(spacing: 4) {
                                Text("Connecté depuis")
                                Text(since, style: .relative)
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                        Label(server.screenInfoText ?? String(localized: "Écran non partagé"),
                              systemImage: server.screenInfoText == nil ? "rectangle.slash" : "rectangle.on.rectangle")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Déconnecter l'iPhone") { server.disconnectClient() }
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                } else {
                    Text(server.status).foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Code PIN à saisir sur l'iPhone").font(.caption).foregroundStyle(.secondary)
                    Text(server.pin).font(.system(size: 28, weight: .semibold, design: .monospaced))
                    Button("Nouveau code") { server.regeneratePIN() }
                }

                Toggle("Masquer le Dock du Mac pendant le partage d'écran", isOn: $hideDock)
                    .toggleStyle(.checkbox).font(.caption)
                    .onChange(of: hideDock) { _, on in
                        guard server.screenInfoText != nil else { return }
                        if on { DockHider.hide() } else { DockHider.restore() }
                    }

                if let issue = server.autoConnectIssue {
                    Label(issue, systemImage: "icloud.slash").font(.caption).foregroundStyle(.orange)
                }

                if !server.hasAccessibility || !server.hasScreenRecording {
                    Divider()
                    if !server.hasAccessibility {
                        Label("Accessibilité requise (souris et clavier)", systemImage: "exclamationmark.triangle").font(.caption)
                        Button("Autoriser l'Accessibilité…") { server.requestAccessibility() }
                    }
                    if !server.hasScreenRecording {
                        Label("Enregistrement de l'écran requis", systemImage: "exclamationmark.triangle").font(.caption)
                        Button("Autoriser l'enregistrement…") { server.requestScreenRecording() }
                    }
                }
                Divider()
                Button("Quitter") { NSApplication.shared.terminate(nil) }
            }
            .padding()
            .frame(width: 280)
            .onAppear { server.refreshPermissions() }
        }
        .menuBarExtraStyle(.window)
    }

    init() {
        // MenuBarExtra content is lazy; start the listener right away.
        RemoteServer.shared.start()
    }
}
