import AVFoundation
import CallKit
import PushKit

/// Seçilen program kapanınca CarPlay'de arama gibi çalar: CarPlay bildirimleri susturur, aramaları susturmaz. Açınca yazıyı okur ve kapanır.
final class Arama: NSObject, PKPushRegistryDelegate, CXProviderDelegate, AVSpeechSynthesizerDelegate {
    static let ortak = Arama()
    private(set) var numara: String?
    private let kayit = PKPushRegistry(queue: .main), okuyan = AVSpeechSynthesizer()
    private let saglayan: CXProvider = {
        let a = CXProviderConfiguration()
        a.supportsVideo = false
        a.maximumCallsPerCallGroup = 1
        a.includesCallsInRecents = false
        return CXProvider(configuration: a)
    }()
    private var suren: (no: UUID, yazi: String)?

    func hazirla() {
        saglayan.setDelegate(self, queue: .main)
        okuyan.delegate = self
        kayit.delegate = self
        kayit.desiredPushTypes = [.voIP]
    }

    func pushRegistry(_: PKPushRegistry, didUpdate n: PKPushCredentials, for _: PKPushType) {
        numara = n.token.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in Haberci.ortak.yenidenVer() }
    }

    func pushRegistry(_: PKPushRegistry, didInvalidatePushTokenFor _: PKPushType) { numara = nil }

    /// iOS her seferinde arama gösterilmesini şart koşar, yoksa uygulamayı kapatır
    func pushRegistry(_: PKPushRegistry, didReceiveIncomingPushWith p: PKPushPayload, for _: PKPushType, completion bitti: @escaping () -> Void) {
        let yazi = p.dictionaryPayload["baslik"] as? String ?? "PC Kumanda", no = UUID(), a = CXCallUpdate()
        a.remoteHandle = CXHandle(type: .generic, value: yazi)
        a.localizedCallerName = yazi
        (a.supportsHolding, a.supportsGrouping, a.supportsUngrouping, a.supportsDTMF, a.hasVideo) = (false, false, false, false, false)
        kapat(.remoteEnded)
        suren = (no, yazi)
        saglayan.reportNewIncomingCall(with: no, update: a) { hata in
            if hata != nil { DispatchQueue.main.async { if self.suren?.no == no { self.suren = nil } } }
            bitti()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { if self.suren?.no == no { self.kapat(.unanswered) } }
    }

    private func kapat(_ neden: CXCallEndedReason) {
        guard let s = suren else { return }
        suren = nil
        okuyan.stopSpeaking(at: .immediate)
        saglayan.reportCall(with: s.no, endedAt: nil, reason: neden)
    }

    func provider(_: CXProvider, perform a: CXAnswerCallAction) {
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth])
        a.fulfill()
    }

    func provider(_: CXProvider, didActivate _: AVAudioSession) {
        guard let s = suren else { return }
        let y = AVSpeechUtterance(string: s.yazi)
        y.voice = AVSpeechSynthesisVoice(language: "tr-TR")
        okuyan.speak(y)
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didFinish _: AVSpeechUtterance) { DispatchQueue.main.async { self.kapat(.remoteEnded) } }

    func provider(_: CXProvider, perform a: CXEndCallAction) {
        suren = nil
        okuyan.stopSpeaking(at: .immediate)
        a.fulfill()
    }

    func providerDidReset(_: CXProvider) { suren = nil }
}
