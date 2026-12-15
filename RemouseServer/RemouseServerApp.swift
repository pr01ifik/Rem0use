import SwiftUI
import AppKit

@main
struct RemouseServerApp: App {
    @StateObject private var server = RemoteServer.shared

    var body: some Scene {
        MenuBarExtra("Rem0use", systemImage: server.clientName == nil ? "iphone.slash" : "iphone.radiowaves.left.and.right") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Rem0use").font(.headline)
                Text(server.status).foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Code PIN à saisir sur l'iPhone").font(.caption).foregroundStyle(.secondary)
                    Text(server.pin).font(.system(size: 28, weight: .semibold, design: .monospaced))
                    Button("Nouveau code") { server.regeneratePIN() }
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
