import GoogleMobileAds
import SwiftUI

/// Free version only: one interstitial after a share, at most every three minutes.
@MainActor
final class AdBreak: NSObject, ObservableObject, FullScreenContentDelegate {
    private var ad: InterstitialAd?
    private var started = false
    private var last = Date().addingTimeInterval(-120)
    private let unit = Bundle.main.object(forInfoDictionaryKey: "GADInterstitialUnit") as? String ?? ""

    func warm() {
        guard ad == nil, unit.hasPrefix("ca-app-pub-") else { return }
        Task {
            if !started {
                started = true
                await MobileAds.shared.start()
            }
            ad = try? await InterstitialAd.load(with: unit, request: Request())
            ad?.fullScreenContentDelegate = self
        }
    }

    func afterShare(plus: Bool) {
        guard !plus, Date().timeIntervalSince(last) > 180, let ready = ad else { return }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let root = scene?.keyWindow?.rootViewController, root.presentedViewController == nil else { return }
        last = Date()
        ad = nil
        ready.present(from: root)
    }

    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { @MainActor in self.warm() }
    }
}
