import UserNotifications

/// Android'in bildirimi Apple'dan şifreli geçer; yazısı burada, telefonda açılır. Açılamazsa Apple'dan gelen kısa hali görünür.
final class Bildirim: UNNotificationServiceExtension {
    override func didReceive(_ istek: UNNotificationRequest, withContentHandler bitti: @escaping (UNNotificationContent) -> Void) {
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
}
