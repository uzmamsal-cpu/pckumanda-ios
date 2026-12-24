import AVFoundation
import SwiftUI

/// Telefonla konuşma: mikrofon bilgisayardaki sanal kabloya gider (Kanki onu mikrofon sanır), bilgisayarın sesi de istenirse gelir.
/// Uygulama arka plandayken sürer; görüntü o sırada durduğu için telefon yalnız küçük bir ses akışı taşır.
@MainActor
final class Konusma: ObservableObject {
    static let ortak = Konusma()

    @Published private(set) var acik = false
    @Published private(set) var durum = ""
    @Published private(set) var hata: String?
    @Published var duy = UserDefaults.standard.object(forKey: "duy") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(duy, forKey: "duy")
            hat?.send(.string(duy ? "dinle" : "sus")) { _ in }
        }
    }

    private var ses: SesYolu?
    private var hat: URLSessionWebSocketTask?
    private var is_: Task<Void, Never>?
    private var izleyiciler: [NSObjectProtocol] = []
    private var gorusme = false, canlaniyor = false, aciliyor = false
    private var sonGelen = Date()

    func ac() async throws {
        guard !acik, !aciliyor else { return }
        aciliyor = true
        defer { aciliyor = false }
        guard await withCheckedContinuation({ c in AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) } }) else {
            throw Hata(mesaj: "Mikrofon izni yok: iPhone Ayarlar → PC Kumanda → Mikrofon")
        }
        let s = SesYolu()
        do { try await s.ac() } catch {
            s.kapat()
            throw Hata(mesaj: "Mikrofon açılamadı, yeniden deneyin")
        }
        (ses, acik, durum, hata) = (s, true, "Bağlanıyor…", nil)
        (gorusme, sonGelen) = (false, Date())
        let n = NotificationCenter.default
        izleyiciler = [
            n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] b in  // telefon çaldı
                let bitti = b.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
                Task { @MainActor in
                    self?.gorusme = !bitti
                    self?.sonGelen = Date()  // uzun görüşmeden sonra konuşma kendiliğinden sürsün
                    if bitti { self?.canlandir() } else { self?.durum = "Ara verildi" }
                }
            },
            n.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.canlandir() } },  // kulaklık takıldı
            n.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.canlandir() } },
        ]
        is_ = Task { await surdur(s) }
    }

    func kapat(_ neden: String? = nil) {
        guard acik else { return }
        (acik, hata) = (false, neden)
        is_?.cancel()
        hat?.cancel(with: .goingAway, reason: nil)
        izleyiciler.forEach(NotificationCenter.default.removeObserver)
        ses?.kapat()
        (is_, hat, ses, izleyiciler) = (nil, nil, nil, [])
    }

    /// Mikrofon durmuşsa yeniden açar (görüşme ya da kulaklık değişimi bitince iPhone birkaç saniye izin vermeyebilir)
    func canlandir() {
        guard acik, !canlaniyor else { return }
        canlaniyor = true
        Task {
            defer { canlaniyor = false }
            for _ in 0..<5 {
                guard acik, let ses, !ses.calisiyor else { return }
                if (try? await ses.ac()) != nil { return }
                durum = "Mikrofon durdu, uygulamayı açın"
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func surdur(_ ses: SesYolu) async {
        while !Task.isCancelled {
            do { try await birKez(ses) } catch let h as Hata { return kapat(h.mesaj) } catch {}  // kopan hat: yeniden
            guard !Task.isCancelled else { return }
            if Date().timeIntervalSince(sonGelen) > 300 { return kapat("Bilgisayara ulaşılamadı, konuşma bitti") }  // cepte unutulan mikrofon açık kalmasın
            durum = "Bağlanıyor…"
            try? await Task.sleep(nanoseconds: 1_500_000_000)
        }
    }

    private func birKez(_ ses: SesYolu) async throws {
        var i = try Baglanti.istek(duy ? "konus/dinle" : "konus")
        var u = URLComponents(url: i.url!, resolvingAgainstBaseURL: false)!
        u.scheme = u.scheme == "http" ? "ws" : "wss"
        i.url = u.url
        let h = Baglanti.oturum.webSocketTask(with: i)
        hat = h
        h.resume()
        ses.bagla(h)
        defer {
            ses.bagla(nil)
            h.cancel()
        }
        let bekci = Task {  // bilgisayar üç saniyede bir yazar; susarsa hat ölmüştür (ağ değişti)
            while !Task.isCancelled {
                let once = ses.gelen
                try await Task.sleep(nanoseconds: 10_000_000_000)
                if ses.gelen == once { h.cancel() }
            }
        }
        defer { bekci.cancel() }
        do {
            while true {
                let gelen = try await h.receive()
                sonGelen = Date()
                switch gelen {
                case .data(let d): ses.cal(d)
                case .string(let s):
                    ses.gelen += 1
                    if !ses.calisiyor, !gorusme { canlandir() }
                    struct Alan: Decodable { let alan: [String] }
                    guard ses.calisiyor, let a = try? JSONDecoder().decode(Alan.self, from: Data(s.utf8)).alan else { continue }
                    let y = a.isEmpty ? "Sesini alan program yok" : "Sesini alan: " + a.joined(separator: ", ")
                    if durum != y { durum = y }
                @unknown default: break
                }
            }
        } catch {
            switch (h.response as? HTTPURLResponse)?.statusCode {
            case 401: NotificationCenter.default.post(name: Baglanti.dustu, object: Tur.bilgisayar)
                throw Hata(mesaj: "Bilgisayara bağlı değilsiniz")
            case 404: throw Hata(mesaj: "Bilgisayardaki PC Kumanda eski, konuşma yok")
            case 409: throw Hata(mesaj: "Bilgisayarda sanal ses kablosu (VB-Cable) yok")
            default: throw error
            }
        }
    }
}

/// Mikrofon → Opus → hat ve hat → Opus → hoparlör. Yankıyı ve gürültüyü iPhone'un görüşme kipi temizler.
final class SesYolu: @unchecked Sendable {
    static let ham = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 1, interleaved: false)!
    static let opus: AVAudioFormat = {
        var a = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatOpus, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 960,
                                            mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
        return AVAudioFormat(streamDescription: &a)!
    }()

    private let sira = DispatchQueue(label: "konusma", qos: .userInteractive)
    private var motor: AVAudioEngine?, calan: AVAudioPlayerNode?
    private var kod: AVAudioConverter?
    private let coz = AVAudioConverter(from: SesYolu.opus, to: SesYolu.ham)
    private var hat: URLSessionWebSocketTask?
    private var yolda = 0, sirada = 0, enAz = 99, sayac = 0
    private let kilit = NSLock()
    private var gelenSayisi = 0
    #if targetEnvironment(simulator)
    private var saat: DispatchSourceTimer?
    #endif

    var gelen: Int {
        get { kilit.withLock { gelenSayisi } }
        set { kilit.withLock { gelenSayisi = newValue } }
    }
    var calisiyor: Bool { kilit.withLock { motor }?.isRunning ?? false }

    /// iPhone ses aygıtını açıp kapatırken saniyelerce bekletebilir: arayüz donmasın. Hepsinin ortak sırası: eskisi kapanmadan yenisi açılmaz
    private static let aygit = DispatchQueue(label: "ses-aygiti", qos: .userInitiated)

    /// Döner: eskisi. Açılırken ve kapanırken boş durur
    private func degistir(_ m: AVAudioEngine?) -> AVAudioEngine? {
        kilit.withLock {
            defer { motor = m }
            return motor
        }
    }

    func bagla(_ h: URLSessionWebSocketTask?) { sira.async { (self.hat, self.yolda) = (h, 0) } }

    func ac() async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in Self.aygit.async { c.resume(with: Result { try self.kur() }) } }
    }

    private func kur() throws {
        degistir(nil)?.stop()
        let o = AVAudioSession.sharedInstance()
        try o.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker])
        try o.setActive(true)
        let m = AVAudioEngine(), c = AVAudioPlayerNode()
        #if targetEnvironment(simulator)  // buluttaki Mac'in mikrofonu yok: 500 Hz ton
        let t = DispatchSource.makeTimerSource(queue: sira)
        var n = 0
        t.schedule(deadline: .now(), repeating: 0.02)
        t.setEventHandler { [weak self] in
            let b = AVAudioPCMBuffer(pcmFormat: Self.ham, frameCapacity: 960)!
            b.frameLength = 960
            for i in 0..<960 { b.floatChannelData![0][i] = 0.3 * sin(Float(n * 960 + i) * 2 * .pi * 500 / 48000) }
            n = (n + 1) % 50
            self?.yolla(b)
        }
        saat?.cancel()
        saat = t
        t.resume()
        #else
        try m.inputNode.setVoiceProcessingEnabled(true)
        let g = m.inputNode.outputFormat(forBus: 0)
        guard g.sampleRate > 0, g.channelCount > 0, let tek = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: g.sampleRate, channels: 1, interleaved: false) else {
            throw Hata(mesaj: "")
        }
        let al = AVAudioSinkNode { [weak self] _, kare, liste in
            guard let v = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: liste)).first?.mData,
                  let b = AVAudioPCMBuffer(pcmFormat: tek, frameCapacity: kare) else { return noErr }
            b.frameLength = kare
            memcpy(b.floatChannelData![0], v, Int(kare) * 4)
            self?.sira.async { self?.yolla(b) }
            return noErr
        }
        m.attach(al)
        m.connect(m.inputNode, to: al, format: g)
        #endif
        m.attach(c)
        m.connect(c, to: m.mainMixerNode, format: Self.ham)
        m.prepare()
        try m.start()
        c.play()
        _ = degistir(m)
        sira.async { (self.calan, self.sirada) = (c, 0) }
    }

    func kapat() {
        bagla(nil)
        Self.aygit.async { [self] in
            #if targetEnvironment(simulator)
            saat?.cancel()
            #endif
            degistir(nil)?.stop()
            sira.async { self.calan = nil }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func yolla(_ b: AVAudioPCMBuffer) {
        guard let hat else { return }
        for p in kodla(b) where yolda < 25 {  // hat yavaşsa yarım saniyeden eskisi birikmez
            yolda += 1
            hat.send(.data(p)) { [weak self] _ in self?.sira.async { if self?.hat === hat { self?.yolda -= 1 } } }
        }
    }

    func kodla(_ b: AVAudioPCMBuffer) -> [Data] {
        if kod?.inputFormat != b.format {
            kod = AVAudioConverter(from: b.format, to: Self.opus)
            kod?.bitRate = 32000
        }
        guard let kod else { return [] }
        var verildi = false, paketler: [Data] = []
        while true {
            let c = AVAudioCompressedBuffer(format: Self.opus, packetCapacity: 8, maximumPacketSize: max(kod.maximumOutputPacketSize, 1500))
            var h: NSError?
            let s = kod.convert(to: c, error: &h) { _, d in
                d.pointee = verildi ? .noDataNow : .haveData
                defer { verildi = true }
                return verildi ? nil : b
            }
            for i in 0..<Int(c.packetCount) {
                guard let p = c.packetDescriptions?[i], p.mDataByteSize > 0 else { continue }
                paketler.append(Data(bytes: c.data + Int(p.mStartOffset), count: Int(p.mDataByteSize)))
            }
            if s != .haveData { return paketler }
        }
    }

    func cozumle(_ d: Data) -> AVAudioPCMBuffer? {
        guard let coz, !d.isEmpty, let p = AVAudioPCMBuffer(pcmFormat: Self.ham, frameCapacity: 5760) else { return nil }
        let c = AVAudioCompressedBuffer(format: Self.opus, packetCapacity: 1, maximumPacketSize: d.count)
        d.copyBytes(to: c.data.assumingMemoryBound(to: UInt8.self), count: d.count)
        (c.byteLength, c.packetCount) = (UInt32(d.count), 1)
        c.packetDescriptions?[0] = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(d.count))
        var verildi = false, h: NSError?
        let s = coz.convert(to: p, error: &h) { _, d in
            d.pointee = verildi ? .noDataNow : .haveData
            defer { verildi = true }
            return verildi ? nil : c
        }
        return s == .error || p.frameLength == 0 ? nil : p
    }

    func cal(_ d: Data) {
        gelen += 1
        sira.async { [self] in
            guard let p = cozumle(d), let calan, calan.engine?.isRunning == true else { return }
            if sirada >= 15 {  // takılan hat birden boşaldı: eskisi atılır, 300 ms'den çok gecikilmez
                calan.stop()
                calan.play()
                return
            }
            (enAz, sayac) = (min(enAz, sirada), sayac + 1)
            if sayac >= 100 {  // iki saniyedir hep fazladan bekliyorsa bir paket atlanır: gecikme kalıcı olmasın
                defer { (enAz, sayac) = (99, 0) }
                if enAz > 5 { return }
            }
            if sirada == 0, let bos = AVAudioPCMBuffer(pcmFormat: Self.ham, frameCapacity: 2880) {  // boşaldıysa önce 60 ms pay
                bos.frameLength = 2880
                memset(bos.floatChannelData![0], 0, 2880 * 4)
                calan.scheduleBuffer(bos)
            }
            sirada += 1
            calan.scheduleBuffer(p) { [weak self] in self?.sira.async { if self?.calan === calan { self?.sirada -= 1 } } }
        }
    }
}

/// Üstteki düğme ve konuşurken altında görünen şerit
struct KonusmaDugmesi: View {
    @EnvironmentObject private var m: Merkez
    @ObservedObject private var k = Konusma.ortak

    var body: some View {
        Button { m.yap { if k.acik { k.kapat() } else { try await k.ac() } } } label: {
            Image(systemName: k.acik ? "mic.fill" : "mic").font(.system(size: 18, weight: .medium)).foregroundColor(k.acik ? .white : .primary)
                .frame(width: 44, height: 36).background(k.acik ? Color.red : Color(.secondarySystemGroupedBackground), in: Capsule()).frame(minHeight: 44)
        }.accessibilityLabel(k.acik ? "Konuşmayı bitir" : "Bilgisayarda konuş")
    }
}

struct KonusmaSeridi: View {
    @EnvironmentObject private var m: Merkez
    @Environment(\.scenePhase) private var evre
    @ObservedObject private var k = Konusma.ortak

    var body: some View {
        Group {
            if k.acik {
                HStack {
                    Text(k.durum).font(.subheadline).lineLimit(2)
                    Spacer()
                    Button { k.duy.toggle() } label: {
                        Image(systemName: k.duy ? "speaker.wave.2.fill" : "speaker.slash.fill").foregroundColor(k.duy ? .primary : .red).frame(width: 44, height: 44)
                    }.accessibilityLabel(k.duy ? "Telefonda sesi kapat" : "Telefonda sesi aç")
                }.padding(.leading, 16).padding(.trailing, 8).background(Color(.secondarySystemGroupedBackground))
            }
        }
        .onChange(of: evre) { if $0 == .active { k.canlandir() } }
        .onReceive(k.$hata) { if let h = $0 { m.bildir(h) } }
    }
}
