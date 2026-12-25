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
        // kilitliyken de çalışır: kilidi açmak şart koşulmaz
        merkez.setNotificationCategories([
            UNNotificationCategory(identifier: "cevap", actions: [UNTextInputNotificationAction(identifier: "cevap", title: "Cevapla", options: [], textInputButtonTitle: "Gönder", textInputPlaceholder: "Cevap yaz")],
                                   intentIdentifiers: []),
            UNNotificationCategory(identifier: "arama", actions: [UNNotificationAction(identifier: "sustur", title: "Sustur"), UNNotificationAction(identifier: "reddet", title: "Reddet", options: .destructive)],
                                   intentIdentifiers: []),
        ])
        yenidenVer()
    }

    /// Numara arada değişebilir: her açılışta yeniden verilir
    func yenidenVer() {
        let hedef = Tur.allCases.filter { acik($0) && Bag.al($0) != nil }
        guard !hedef.isEmpty else { return }
        Task {
            guard let numara = await numaraAl() else { return }
            for t in hedef { _ = try? await Baglanti.iste("bildirim", govde(numara, t), t) }
        }
    }

    func ac(_ t: Tur) async throws {
        guard (try? await merkez.requestAuthorization(options: [.alert, .sound])) == true else { throw Hata(mesaj: "İzin yok: iPhone Ayarlar → Bildirimler → PC Kumanda") }
        guard let numara = await numaraAl() else { throw Hata(mesaj: "Apple'dan bildirim izni alınamadı, yeniden deneyin") }
        try await Baglanti.iste("bildirim", govde(numara, t), t)
        ayar.set(true, forKey: yer(t))
    }

    private func govde(_ numara: String, _ t: Tur) -> [String: Any] {
        var g = ["cihaz": numara]
        if t == .bilgisayar { g["arama"] = Arama.ortak.numara }
        return g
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

    /// Bildirimin altındaki düğmeler; uygulama açılmadan. Gitmezse yazılan kaybolmasın diye yeni bildirimde gösterilir
    private nonisolated func androide(_ ne: String, _ c: UNNotificationResponse) async {
        do {
            if ne == "cevap" {
                guard let y = (c as? UNTextInputNotificationResponse)?.userText, let no = c.notification.request.content.userInfo["no"] as? Int else { return }
                try await Baglanti.iste("cevap", ["no": no, "metin": y], .android)
            } else {
                try await Baglanti.iste("arama", ["is": ne, "no": c.notification.request.content.userInfo["no"] as? Int ?? 0], .android)
            }
        } catch {
            let i = UNMutableNotificationContent()
            i.title = ne == "cevap" ? "Cevap gitmedi" : "Olmadı"
            i.body = [(error as? Hata)?.mesaj, (c as? UNTextInputNotificationResponse)?.userText].compactMap { $0 }.joined(separator: "\n")
            i.sound = .default
            i.userInfo = ["kaynak": "android"]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: i, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    /// Android'in bildirimine dokununca Android'in sayfası açılır
    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive c: UNNotificationResponse) async {
        let ne = c.actionIdentifier
        if ["cevap", "sustur", "reddet"].contains(ne) { return await androide(ne, c) }
        guard ne == UNNotificationDefaultActionIdentifier else { return }
        let t: Tur = c.notification.request.content.userInfo["kaynak"] as? String == "android" ? .android : .bilgisayar
        UserDefaults.standard.set(t.rawValue, forKey: "cihaz")
    }
}
