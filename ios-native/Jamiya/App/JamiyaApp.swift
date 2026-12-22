import LocalAuthentication
import SwiftUI

@main
struct JamiyaApp: App {
    @StateObject private var vault: Vault
    @StateObject private var plus = PlusStore()
    @StateObject private var ads = AdBreak()

    init() {
        #if DEBUG
        DebugShots.seed()
        #endif
        _vault = StateObject(wrappedValue: Vault())
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: UIFont(name: "IBMPlexSansArabic-SemiBold", size: 18) ?? .boldSystemFont(ofSize: 18)]
        bar.largeTitleTextAttributes = [.font: UIFont(name: "IBMPlexSansArabic-Bold", size: 32) ?? .boldSystemFont(ofSize: 32)]
    }

    var body: some Scene {
        WindowGroup {
            Gate { HomeView() }
                .environmentObject(vault)
                .environmentObject(plus)
                .environmentObject(ads)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar_EG@numbers=latn"))
                .preferredColorScheme(.light)
                .tint(Tone.brand)
                .task { plus.start() }
        }
    }
}

/// Optional Face ID / passcode lock. It lives in its own window so that it also covers open sheets.
private struct Gate<Content: View>: View {
    @ViewBuilder let content: Content
    @EnvironmentObject private var vault: Vault
    @Environment(\.scenePhase) private var phase
    @State private var cover: UIWindow?
    @State private var asked = false

    var body: some View {
        content
            .onAppear { if vault.locked { lock() } }
            .onChange(of: phase) { now in
                if now == .background, vault.locked { lock() }
                // Face ID itself makes the app inactive and then active again, so ask only once per lock.
                if now == .active, cover != nil, !asked { unlock() }
            }
    }

    private func lock() {
        asked = false
        guard cover == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: LockScreen(unlock: unlock).environment(\.layoutDirection, .rightToLeft).tint(Tone.brand))
        window.isHidden = false
        cover = window
    }

    private func unlock() {
        asked = true
        guard DeviceLock.available else { return open() } // The passcode was removed from the phone: nothing left to check.
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "افتح «جمعيتي»") { ok, _ in
            DispatchQueue.main.async { if ok { open() } }
        }
    }

    private func open() {
        cover?.isHidden = true
        cover = nil
    }
}

private struct LockScreen: View {
    let unlock: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Tone.brand)
            Text("«جمعيتي» مقفل").font(.plex(.bold, 24)).foregroundStyle(Tone.ink)
            Button("فتح", action: unlock).buttonStyle(MainButton()).frame(width: 200)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tone.paper.ignoresSafeArea())
    }
}

enum DeviceLock {
    static var available: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
}
