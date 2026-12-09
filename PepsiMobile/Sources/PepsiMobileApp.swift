import AppIntents
import SwiftUI

struct TalkToPepsiIntent: AppIntent {
    static let title: LocalizedStringResource = "Parler à Pepsi"
    static let description = IntentDescription("Ouvre Pepsi et lance l’écoute vocale immédiatement.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PepsiClient.shared.activeSheet = nil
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
                    switch url.host {
                    case "talk":
                        client.activeSheet = nil
                        Task { await client.startRecording() }
                    case "new":
                        client.activeSheet = nil
                        client.startNewSession()
                        Task { await client.startRecording() }
                    case "home":
                        client.activeSheet = .home
                    case "type":
                        client.activeSheet = nil
                        client.focusKeyboard = true
                    default:
                        break
                    }
                }
        }
    }
}
