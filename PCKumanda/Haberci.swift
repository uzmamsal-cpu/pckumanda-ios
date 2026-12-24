import UIKit
import UserNotifications

/// Haberler Apple üzerinden gelir: uygulama kapalıyken de. Burada yalnız izin alınır, telefonun numarası bağlı cihazlara verilir.
@MainActor
final class Haberci: NSObject, UNUserNotificationCenterDelegate {
    static let ortak = Haberci()
    private let ayar = UserDefaults.standard, merkez = UNUserNotificationCenter.current()
    private var bekleyen: CheckedContinuation<String?, Never>?

    private func yer(_ t: Tur) -> String { t == .android ? "haber.android" : "haber" }
    func acik(_ t: Tur) -> Bool { ayar.bool(forKey: yer(t)) }

    func hazirla() {
        merkez.delegate = self
        let hedef = Tur.allCases.filter { acik($0) && Bag.al($0) != nil }
        guard !hedef.isEmpty else { return }
        Task {  // numara arada değişebilir: her açılışta yeniden verilir
            guard let numara = await numaraAl() else { return }
            for t in hedef { _ = try? await Baglanti.iste("bildirim", ["cihaz": numara], t) }
        }
    }

    func ac(_ t: Tur) async throws {
        guard (try? await merkez.requestAuthorization(options: [.alert, .sound])) == true else { throw Hata(mesaj: "İzin yok: iPhone Ayarlar → Bildirimler → PC Kumanda") }
        guard let numara = await numaraAl() else { throw Hata(mesaj: "Apple'dan bildirim izni alınamadı, yeniden deneyin") }
        try await Baglanti.iste("bildirim", ["cihaz": numara], t)
        ayar.set(true, forKey: yer(t))
    }

    func kapat(_ t: Tur) {
        ayar.set(false, forKey: yer(t))
        Task { _ = try? await Baglanti.iste("bildirim", ["cihaz": ""], t) }
        if !Tur.allCases.contains(where: { acik($0) }) { UIApplication.shared.unregisterForRemoteNotifications() }
    }

    private func numaraAl() async -> String? {
        #if targetEnvironment(simulator)
        return "deneme"
        #else
        numaraGeldi(nil)
        return await withCheckedContinuation { c in
            bekleyen = c
            UIApplication.shared.registerForRemoteNotifications()
            sure = Task {
                try await Task.sleep(nanoseconds: 15_000_000_000)  // internet yoksa Apple hiç cevap vermeyebilir
                numaraGeldi(nil)
            }
        }
        #endif
    }

    private var sure: Task<Void, Error>?

    func numaraGeldi(_ n: Data?) {
        sure?.cancel()
        bekleyen?.resume(returning: n.map { $0.map { String(format: "%02x", $0) }.joined() })
        bekleyen = nil
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    /// Android'in bildirimine dokununca Android'in sayfası açılır
    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive c: UNNotificationResponse) async {
        let t: Tur = c.notification.request.content.userInfo["kaynak"] as? String == "android" ? .android : .bilgisayar
        UserDefaults.standard.set(t.rawValue, forKey: "cihaz")
    }
}
