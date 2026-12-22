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

/// Optional Face ID / passcode lock over the whole app.
private struct Gate<Content: View>: View {
    @ViewBuilder let content: Content
    @EnvironmentObject private var vault: Vault
    @Environment(\.scenePhase) private var phase
    @State private var open = false

    var body: some View {
        ZStack {
            content
            if vault.locked && !open {
                VStack(spacing: 18) {
                    Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Tone.brand)
                    Text("«جمعيتي» مقفل").font(.plex(.bold, 24))
                    Button("فتح", action: unlock).buttonStyle(MainButton()).frame(width: 200)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Tone.paper.ignoresSafeArea())
                .onAppear(perform: unlock)
            }
        }
        .onChange(of: phase) { if $0 == .background { open = false } }
    }

    private func unlock() {
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "افتح «جمعيتي»") { ok, _ in
            DispatchQueue.main.async { if ok { open = true } }
        }
    }
}
