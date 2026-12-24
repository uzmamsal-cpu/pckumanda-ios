import SwiftUI

/// Bütün sekmelerin ortak işi: bağlantı durumu, kısa yazılar, sorular
@MainActor
final class Merkez: ObservableObject {
    struct Soru {
        let baslik: String, mesaj: String, dugme: String
        let cevap: CheckedContinuation<Bool, Never>
    }

    @Published private(set) var kopuk = false
    @Published private(set) var yazi: String?
    @Published private(set) var soru: Soru?
    private var sonSoru = Date.distantPast
    private var yaziSaati: Task<Void, Never>?

    func cihazDegisti() { kopuk = false }

    func bildir(_ y: String) {
        guard !y.isEmpty else { return }
        yazi = y
        UIAccessibility.post(notification: .announcement, argument: y)
        yaziSaati?.cancel()
        yaziSaati = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(3.5, Double(y.count) * 0.08) * 1e9))
            if !Task.isCancelled { yazi = nil }
        }
    }

    func sor(_ baslik: String, _ mesaj: String, _ dugme: String) async -> Bool {
        cevapla(false)  // önceki soru başka sayfanın altında kalmış olabilir
        let ara = 0.6 - Date().timeIntervalSince(sonSoru)  // önceki soru ekrandan çıkmadan yenisi açılamaz
        if ara > 0 { try? await Task.sleep(nanoseconds: UInt64(ara * 1e9)) }
        guard soru == nil else { return false }
        return await withCheckedContinuation { soru = Soru(baslik: baslik, mesaj: mesaj, dugme: dugme, cevap: $0) }
    }

    func cevapla(_ evet: Bool) {
        guard let s = soru else { return }
        soru = nil
        sonSoru = Date()
        s.cevap.resume(returning: evet)
    }

    /// Kullanıcının istediği iş: olmazsa nedeni yazar
    func yap(_ is_: @escaping @MainActor () async throws -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            do { try await is_() } catch { if let h = error as? Hata { bildir(h.mesaj) } }
        }
    }

    /// Kendiliğinden tazeleme. Döner: gösterilecek engel (bilgisayar kilitli gibi) ya da nil
    func tazele(_ is_: @MainActor () async throws -> Void) async -> String? {
        do {
            try await is_()
            kopuk = false
        } catch {
            guard let h = error as? Hata else { return nil }
            kopuk = h.kopuk
            return h.kopuk ? nil : h.mesaj
        }
        return nil
    }
}
