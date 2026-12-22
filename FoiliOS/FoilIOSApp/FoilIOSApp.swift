import SwiftUI

@main
struct FoilIOSApp: App {
    @UIApplicationDelegateAdaptor(FoilAppDelegate.self) var delegate

    init() { KeyboardClip.purgeAbandonedClips() }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
