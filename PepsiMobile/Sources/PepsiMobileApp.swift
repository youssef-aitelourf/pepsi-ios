import AppIntents
import SwiftUI

struct TalkToPepsiIntent: AppIntent {
    static let title: LocalizedStringResource = "Parler à Pepsi"
    static let description = IntentDescription("Ouvre Pepsi et lance l’écoute vocale immédiatement.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await PepsiClient.shared.startRecording()
        return .result()
    }
}

struct PepsiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TalkToPepsiIntent(),
            phrases: ["Parler à \(.applicationName)", "Demander à \(.applicationName)"],
            shortTitle: "Parler à Pepsi",
            systemImageName: "waveform.circle.fill"
        )
    }
}

@main
struct PepsiMobileApp: App {
    @StateObject private var client = PepsiClient.shared

    var body: some Scene {
        WindowGroup {
            ContentView(client: client)
                .task { client.start() }
                .onOpenURL { url in
                    if url.host == "talk" {
                        Task { await client.startRecording() }
                    }
                }
        }
    }
}
