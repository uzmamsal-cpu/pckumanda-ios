import UIKit
import UserNotifications

/// Bilgisayarın haberleri Apple üzerinden gelir: uygulama kapalıyken de. Burada yalnız izin alınır, telefonun numarası bilgisayara verilir.
@MainActor
final class Haberci: NSObject, UNUserNotificationCenterDelegate {
    static let ortak = Haberci()
    private let ayar = UserDefaults.standard, merkez = UNUserNotificationCenter.current()
    private var bekleyen: CheckedContinuation<String?, Never>?

    var acik: Bool { ayar.bool(forKey: "haber") }

    func hazirla() {
        merkez.delegate = self
        guard acik else { return }
        Task { try? await kaydol() }  // numara arada değişebilir: her açılışta yeniden verilir
    }

    func ac() async throws {
        guard (try? await merkez.requestAuthorization(options: [.alert, .sound])) == true else { throw Hata(mesaj: "İzin yok: iPhone Ayarlar → Bildirimler → PC Kumanda") }
        try await kaydol()
        ayar.set(true, forKey: "haber")
    }

    func kapat() {
        ayar.set(false, forKey: "haber")
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    private func kaydol() async throws {
        guard let numara = await numaraAl() else { throw Hata(mesaj: "Apple'dan bildirim izni alınamadı, yeniden deneyin") }
        try await Baglanti.iste("bildirim", ["cihaz": numara])
    }

    private func numaraAl() async -> String? {
        #if targetEnvironment(simulator)
        return "deneme"
        #else
        numaraGeldi(nil)
        return await withCheckedContinuation { c in
            bekleyen = c
            UIApplication.shared.registerForRemoteNotifications()
            Task {
                try? await Task.sleep(nanoseconds: 15_000_000_000)  // internet yoksa Apple hiç cevap vermeyebilir
                numaraGeldi(nil)
            }
        }
        #endif
    }

    func numaraGeldi(_ n: Data?) {
        bekleyen?.resume(returning: n.map { $0.map { String(format: "%02x", $0) }.joined() })
        bekleyen = nil
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
