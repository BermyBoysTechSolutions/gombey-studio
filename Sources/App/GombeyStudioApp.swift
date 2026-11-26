import CoreText
import SwiftUI

@main
struct GombeyStudioApp: App {
    init() {
        AppFonts.register()
    }

    var body: some Scene {
        WindowGroup("Gombey Studio") {
            ContentView()
        }
        .defaultSize(width: 1240, height: 820)
        .windowResizability(.contentMinSize)
    }
}

enum AppFonts {
    static func register() {
        let fontNames = ["Inter-Variable", "Outfit-Variable"]
        for name in fontNames {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            var registrationError: Unmanaged<CFError>?
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, &registrationError)
        }
    }
}
