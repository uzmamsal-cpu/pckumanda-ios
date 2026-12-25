import AVFoundation
import UserNotifications

/// Android'in bildirimi Apple'dan şifreli geçer; yazısı burada, telefonda açılır. Açılamazsa Apple'dan gelen kısa hali görünür.
final class Bildirim: UNNotificationServiceExtension {
    override func didReceive(_ istek: UNNotificationRequest, withContentHandler bitti: @escaping (UNNotificationContent) -> Void) {
        if istek.content.userInfo["ara"] != nil { return arabayaBak(istek.content, bitti) }
        guard let icerik = istek.content.mutableCopy() as? UNMutableNotificationContent, let sifreli = icerik.userInfo["sifreli"] as? String else { return bitti(istek.content) }
        guard let bag = Bag.al(.android), let y = Bag.bildirimAc(sifreli, anahtar: bag.anahtar) else {
            #if DEBUG
            icerik.title = Bag.al(.android) == nil ? "anahtar yok" : "şifre açılmadı"  // yalnız sanal denemede: neden açılmadı
            return bitti(icerik)
            #else
            return bitti(istek.content)
            #endif
        }
        icerik.title = y.baslik
        icerik.body = y.yazi
        icerik.threadIdentifier = "android"
        if let no = y.no { icerik.userInfo["no"] = no }
        icerik.categoryIdentifier = y.arama == true ? "arama" : y.cevap == true ? "cevap" : ""  // düğmeleri: Haberci.swift
        bitti(icerik)
    }

    /// CarPlay bildirim sesini susturur. Sesin nereye gittiği bilgisayara söylenir; CarPlay'deyse o, arama gibi çaldırır (Arama.swift)
    private func arabayaBak(_ icerik: UNNotificationContent, _ bitti: @escaping (UNNotificationContent) -> Void) {
        let ses = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType.rawValue)
        guard let bag = Bag.al(.bilgisayar), let govde = try? JSONSerialization.data(withJSONObject: ["baslik": icerik.title, "ses": ses] as [String: Any]) else { return bitti(icerik) }
        var i = URLRequest(url: bag.adres.appendingPathComponent("api/araba"), timeoutInterval: 5)
        i.httpMethod = "POST"
        i.httpBody = govde
        i.setValue("1", forHTTPHeaderField: "X-Aktar")
        i.setValue(bag.anahtar, forHTTPHeaderField: "X-Anahtar")
        URLSession.shared.dataTask(with: i) { _, _, _ in bitti(icerik) }.resume()
    }
}
