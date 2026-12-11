import SwiftUI

@main
struct SonoraApp: App {
    @StateObject private var library = MusicLibrary()
    @StateObject private var player = PlayerEngine()
    @StateObject private var router = Router()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(router)
                .preferredColorScheme(.dark)
                .task {
                    await library.scan()
                    player.radioProvider = { [weak library] seed in library?.radio(for: seed) ?? [] }
                    player.restore(using: library)
                }
                // "Open in Sonora" from Files, Mail, AirDrop.
                .onOpenURL { url in
                    Task { await library.importFiles([url]) }
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        // Pick up files dropped in from a PC while we were away.
                        Task { await library.scan() }
                    case .background:
                        player.save()
                    default:
                        break
                    }
                }
        }
    }
}
