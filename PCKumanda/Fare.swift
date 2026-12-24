import SwiftUI

/// Ekrana dokununca ne olur
enum Kip: String, CaseIterable {
    case bak = "Bak", fare = "Fare", dokun = "Dokunmatik"

    var simge: String {
        switch self {
        case .bak: return "eye"
        case .fare: return "cursorarrow"
        case .dokun: return "hand.tap"
        }
    }
}

/// Fare olayları bilgisayara sırayla gider; yoldayken biriken hareketler birleşir, yavaş hatta imleç geride kalmaz
@MainActor
final class Fare {
    struct Olay {
        var is_: String, ekran: Int, x: Double?, y: Double?, tus = "sol"

        var govde: [String: Any] {
            var g: [String: Any] = ["is": is_, "ekran": ekran, "tus": tus]
            g["x"] = x
            g["y"] = y
            return g
        }
    }

    private struct Yer: Decodable { let x, y: Double }
    private let uc: String, tur: Tur
    private var sira: [Olay] = [], calisiyor = false

    init(_ uc: String = "fare", _ tur: Tur = .bilgisayar) { (self.uc, self.tur) = (uc, tur) }

    var imlec: (CGPoint) -> Void = { _ in }, hata: (String) -> Void = { _ in }

    nonisolated static func ekle(_ sira: inout [Olay], _ o: Olay) {
        if let son = sira.last, son.is_ == o.is_, son.ekran == o.ekran {
            if o.is_ == "git" { return sira[sira.count - 1] = o }
            if o.is_ == "kay" || o.is_ == "teker" {
                sira[sira.count - 1].x = (son.x ?? 0) + (o.x ?? 0)
                sira[sira.count - 1].y = (son.y ?? 0) + (o.y ?? 0)
                return
            }
        }
        sira.append(o)
    }

    func yolla(_ is_: String, _ ekran: Int, _ yer: CGPoint? = nil, tus: String = "sol") {
        Self.ekle(&sira, Olay(is_: is_, ekran: ekran, x: yer.map { Double($0.x) }, y: yer.map { Double($0.y) }, tus: tus))
        guard !calisiyor else { return }
        calisiyor = true
        Task {
            while !sira.isEmpty {
                do {
                    var istek = try Baglanti.istek(uc, sira.removeFirst().govde, Bag.al(tur))
                    istek.timeoutInterval = 5
                    let veri = try await Baglanti.gonder(istek, tur)
                    if let y = try? JSONDecoder().decode(Yer.self, from: veri) { imlec(CGPoint(x: y.x, y: y.y)) }
                } catch {
                    sira.removeAll()  // kopukken yapılan tıklamalar bağlantı gelince topluca basılmasın
                    hata((error as? Hata)?.mesaj ?? "Gönderilemedi")
                }
            }
            calisiyor = false
        }
    }
}
