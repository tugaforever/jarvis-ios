import AppIntents
import SwiftUI
import UserNotifications

@main
struct JarvisApp: App {
    @UIApplicationDelegateAdaptor(Delegado.self) private var delegado
    var body: some Scene { WindowGroup { Janela().environment(\.locale, Locale(identifier: "pt_PT")) } }
}

/// Mostra os lembretes mesmo com a app aberta.
final class Delegado: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound, .list] }
}

@MainActor @Observable
final class Chamada { static let unica = Chamada(); var ouvir = false }

/// "Falar com o Jarvis": para a Siri, os Atalhos e o botão de ação.
struct Falar: AppIntent {
    static let title: LocalizedStringResource = "Falar com o Jarvis"
    static let description = IntentDescription("Abre o Jarvis já a ouvir.")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Chamada.unica.ouvir = true; return .result() }
}
struct Atalhos: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: Falar(), phrases: ["Falar com o \(.applicationName)", "Chama o \(.applicationName)", "Talk to \(.applicationName)", "Ask \(.applicationName)", "Hey \(.applicationName)"], shortTitle: "Falar", systemImageName: "waveform")
    }
}
