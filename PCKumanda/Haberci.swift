import AVFoundation
import UIKit
import UserNotifications

/// Bilgisayardaki haberleri bildirim olarak gösterir. Apple'ın anlık bildirimi ücretli geliştirici hesabı ister;
/// onun yerine uygulama sessiz ses çalarak arka planda açık kalır ve haberi bilgisayardan kendisi sorar.
/// shortcut: uygulama yukarı kaydırılıp kapatılırsa haber gelmez; geliştirici hesabı olursa APNs'e geçilmeli
@MainActor
final class Haberci: NSObject, UNUserNotificationCenterDelegate {
    static let ortak = Haberci()
    private let ayar = UserDefaults.standard, merkez = UNUserNotificationCenter.current()
    private var ekSure = UIBackgroundTaskIdentifier.invalid
    private var calar: AVAudioPlayer?, dongu: Task<Void, Never>?

    var acik: Bool { ayar.bool(forKey: "haber") }

    func hazirla() {
        merkez.delegate = self
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(sesKesildi), name: AVAudioSession.interruptionNotification, object: nil)
        n.addObserver(self, selector: #selector(sesSifirlandi), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        n.addObserver(self, selector: #selector(sesiSurdur), name: UIApplication.didBecomeActiveNotification, object: nil)
        n.addObserver(self, selector: #selector(kapaniyor), name: UIApplication.willTerminateNotification, object: nil)
        if acik { basla() }
    }

    func ac() async -> Bool {
        guard (try? await merkez.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        ayar.set(true, forKey: "haber")
        ayar.set(0, forKey: "son")
        basla()
        goster("Bildirimler açık", "Uygulamayı yukarı kaydırıp kapatmayın")
        return true
    }

    func kapat() {
        ayar.set(false, forKey: "haber")
        dongu?.cancel()
        calar?.stop()
        calar = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func basla() {
        sesiSurdur()
        dongu?.cancel()
        dongu = Task { while !Task.isCancelled { await sor() } }
    }

    private struct Cevap: Decodable {
        struct Haber: Decodable { let baslik, yazi: String }
        let haberler: [Haber], son: Int
    }

    private func sor() async {  // bilgisayar haber gelene kadar (en çok 50 sn) cevabı bekletir
        var istek = try? Baglanti.istek("haber/\(ayar.integer(forKey: "son"))")  // nil: telefon bağlı değil
        istek?.timeoutInterval = 80
        if let istek, let (veri, _) = try? await Baglanti.oturum.data(for: istek), !Task.isCancelled,
           let c = try? JSONDecoder().decode(Cevap.self, from: veri) {
            for h in c.haberler { goster(h.baslik, h.yazi) }
            ayar.set(c.son, forKey: "son")
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        } else {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
        }
        sesiSurdur()
    }

    private func goster(_ baslik: String, _ yazi: String) {
        let i = UNMutableNotificationContent()
        (i.title, i.body, i.sound) = (baslik, yazi, .default)
        merkez.add(UNNotificationRequest(identifier: UUID().uuidString, content: i, trigger: nil))
    }

    // MARK: sessiz ses

    @objc private func sesiSurdur() {
        guard acik, calar?.isPlaying != true else { return }
        let oturum = AVAudioSession.sharedInstance()
        try? oturum.setCategory(.playback, options: .mixWithOthers)  // müziği ve videoyu kesmesin
        try? oturum.setActive(true)
        if calar == nil {
            calar = try? AVAudioPlayer(data: Self.sessizlik)
            calar?.numberOfLoops = -1
        }
        calar?.play()
    }

    @objc private func sesSifirlandi() { calar = nil; sesiSurdur() }

    @objc private func sesKesildi(_ n: Notification) {  // telefon görüşmesi
        if n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue { return sesiSurdur() }
        guard acik, ekSure == .invalid else { return }
        ekSure = UIApplication.shared.beginBackgroundTask { [weak self] in self?.ekSureBitti() }  // ses yokken iOS hemen uyutmasın
        Task {
            while ekSure != .invalid, calar?.isPlaying != true {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                sesiSurdur()
            }
            ekSureBitti()
        }
    }

    private func ekSureBitti() {
        guard ekSure != .invalid else { return }
        UIApplication.shared.endBackgroundTask(ekSure)
        ekSure = .invalid
    }

    @objc private func kapaniyor() {
        if acik { goster("Bildirimler durdu", "Haber gelmesi için PC Kumanda'yı yeniden açın") }
    }

    /// 1 saniyelik boş WAV: 8000 Hz, tek kanal, 16 bit
    static let sessizlik: Data = {
        let boy: UInt32 = 16000
        var d = Data()
        func sayi<T: FixedWidthInteger>(_ s: T) { withUnsafeBytes(of: s.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: "RIFF".utf8)
        sayi(36 + boy)
        d.append(contentsOf: "WAVEfmt ".utf8)
        sayi(UInt32(16))
        for a in [UInt16(1), 1] { sayi(a) }  // PCM, tek kanal
        for a in [UInt32(8000), 16000] { sayi(a) }
        for a in [UInt16(2), 16] { sayi(a) }
        d.append(contentsOf: "data".utf8)
        sayi(boy)
        d.append(Data(count: Int(boy)))
        return d
    }()

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
