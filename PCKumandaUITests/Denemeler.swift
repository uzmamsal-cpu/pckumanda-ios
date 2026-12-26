import XCTest

/// Uydurma bilgisayarla (araclar/deneme_sunucu.py) bütün sekmeler
final class Denemeler: XCTestCase {
    let app = XCUIApplication()
    let ana = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = true
        await MainActor.run { app.launchArguments = ["-rehberGoruldu", "YES"] }
        try await sunucu("sifirla")
    }

    @discardableResult
    func sunucu(_ yol: String) async throws -> String {
        String(decoding: try await URLSession.shared.data(from: URL(string: "http://localhost:8898/" + yol)!).0, as: UTF8.self)
    }

    func hiz() async throws -> [String: Int] { try JSONDecoder().decode([String: Int].self, from: Data(try await sunucu("hiz").utf8)) }
    func bekle(_ s: Double) async throws { try await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

    func gitti(_ parca: String, satir: UInt = #line) async throws {
        let o = try await sunucu("olay")
        XCTAssertTrue(o.contains(parca), "\(parca) gelmedi: \(o)", line: satir)
    }

    @MainActor func cek(_ ad: String) {
        let e = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        e.name = ad
        e.lifetime = .keepAlways
        add(e)
    }

    @MainActor func gor(_ e: XCUIElement, _ sure: TimeInterval = 15, satir: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: sure), "yok: \(e)", line: satir)
    }

    /// Tam ekranın arkasında kalan sayfada da aynı adlı düğme var: basılabilen
    @MainActor func onde(_ ad: String) -> XCUIElement {
        let hepsi = app.buttons.matching(identifier: ad).allElementsBoundByIndex
        return hepsi.last { $0.isHittable } ?? app.buttons[ad]
    }

    /// Açılan menüdeki düğme; yavaş makinede menü yerine oturmadan basılamıyor
    @MainActor func menudan(_ ad: String, satir: UInt = #line) {
        let d = app.collectionViews.buttons[ad]
        gor(d, satir: satir)
        var yer = CGRect.null
        for _ in 0..<20 {  // isHittable canlandırma sürerken hata sayılıyor: yeri değişmez olunca basılır
            Thread.sleep(forTimeInterval: 0.5)
            let simdi = d.frame
            if simdi == yer, simdi.width > 0, !simdi.isInfinite { break }
            yer = simdi
        }
        d.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()  // yavaş makinede tap() basılacak yeri bulamıyor
    }

    @MainActor func sekme(_ ad: String) {
        gor(app.tabBars.buttons[ad], 60)
        app.tabBars.buttons[ad].tap()
    }

    @MainActor func onayla(_ dugme: String, satir: UInt = #line) {
        gor(app.alerts.buttons[dugme], satir: satir)
        app.alerts.buttons[dugme].tap()
    }

    @MainActor var ekran1: XCUIElement { app.buttons["1. ekran, büyütmek için dokun"] }

    @MainActor func test1Ekran() async throws {
        app.launch()
        gor(ekran1, 60)
        try await bekle(5)
        cek("10-ekran")
    }

    @MainActor func test2BuyukVideo() async throws {
        app.launch()
        gor(ekran1, 60)
        ekran1.tap()
        gor(app.buttons["Küçült"])
        XCTAssertLessThan(app.frame.width, app.frame.height, "kendiliğinden yan döndü")
        app.buttons["Çevir"].tap()
        try await bekle(4)
        let a = try await hiz()
        cek("20-buyuk")
        try await bekle(5)
        let b = try await hiz()
        cek("21-buyuk")
        print("HIZ", a, b)
        XCTAssertGreaterThan(b["son"]! - a["son"]!, 100, "5 saniyede gösterilen kare")
        XCTAssertLessThan(b["giden"]! - b["son"]!, 45, "geride kalan kare")  // Intel Mac'te sanal iPhone yarım hızda çalışır
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "yan dönmedi")
        let orta = app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
        orta.doubleTap()
        try await bekle(2)
        cek("22-yakin")
        orta.doubleTap()
        onde("Öteki ekran").tap()
        try await bekle(3)
        let c = try await hiz()
        XCTAssertTrue((20...140).contains(c["son"]!), "öteki ekranın yayını başlamadı: \(c)")
        app.buttons["Kaydet"].tap()
        let izin = ana.alerts.buttons.element(boundBy: 1)
        let tamam = app.staticTexts["Fotoğraflar'a kaydedildi"]
        if !tamam.waitForExistence(timeout: 3) {
            gor(izin)
            cek("23-izin")
            izin.tap()
            gor(tamam)
        }
        cek("24-kaydedildi")
        XCUIDevice.shared.press(.home)
        try await bekle(4)
        app.activate()
        try await bekle(4)
        let g = try await hiz()
        XCTAssertGreaterThan(g["son"]!, 30, "geri dönünce video sürmüyor")
        cek("25-geri")
        app.buttons["Küçült"].tap()
        gor(app.buttons["2. ekran, büyütmek için dokun"])  // büyük ekranda seçilen ekran küçükte de kalır
        try await bekle(3)
        XCTAssertLessThan(app.frame.width, app.frame.height, "dikeye dönmedi")
        cek("26-kucuk")
    }

    @MainActor func test3Uygulama() async throws {
        app.launch()
        gor(app.buttons["Not Defteri kapat"])
        try await bekle(2)
        cek("30-uygulama")
        app.buttons["Not Defteri kapat"].tap()
        onayla("Kapat")
        gor(app.alerts.buttons["Zorla kapat"])
        cek("31-zorla")
        onayla("Zorla kapat")
        XCTAssertTrue(app.buttons["Not Defteri kapat"].waitForNonExistence(timeout: 20))
        app.buttons["Oyun, Oyun"].tap()
        app.swipeUp()
        app.buttons["Hazır düzen oluştur"].tap()
        gor(app.navigationBars["Hazır düzen"])
        menudan("Steam")
        menudan("TeamSpeak")
        cek("32-duzen")
        app.navigationBars.buttons["Kaydet"].tap()
        gor(app.buttons["Oyun düzenini aç"])
        XCUIDevice.shared.appearance = .dark
        try await bekle(2)
        cek("33-koyu")
        XCUIDevice.shared.appearance = .light
        app.buttons["Oyun düzenini aç"].tap()
        gor(app.staticTexts["Oyun açıldı"])
        try await gitti(#"["ac", {"ad": "Steam"}], ["ac", {"ad": "TeamSpeak"}]"#)
        try await gitti(#"["one", "#)
        app.terminate()
        app.launch()
        gor(app.buttons["Oyun düzenini sil"])  // telefonda kalıcı
        app.buttons["Oyun düzenini sil"].tap()
        onayla("Sil")
        try await bekle(1)
        XCTAssertFalse(app.buttons["Oyun düzenini aç"].exists)
    }

    @MainActor func test3Arama() async throws {
        app.launch()
        gor(app.buttons["Not Defteri kapat"], 60)
        app.swipeUp()
        let ara = app.textFields["Program ara"]
        gor(ara)
        ara.tap()
        ara.typeText("blen")
        gor(app.buttons["Blender"])
        XCTAssertFalse(app.buttons["Steam"].exists, "arama süzmedi")
        cek("34-arama")
        app.buttons["Blender"].tap()
        try await bekle(2)
        try await gitti(#"["ac", {"ad": "Blender"}]"#)
        XCTAssertFalse(app.buttons["Hesap Makinesi"].exists)
        gor(ara)
        ara.tap()
        ara.typeText("hesap")
        gor(app.buttons["Hesap Makinesi"])  // masaüstünde değil, Başlat menüsünde
        cek("35-arama")
        app.buttons["Hesap Makinesi"].tap()
        try await bekle(2)
        try await gitti(#"["ac", {"ad": "Hesap Makinesi"}]"#)
    }

    @MainActor func kaydir(_ s: XCUIElement) {
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).press(forDuration: 0.1, thenDragTo: s.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    }

    @MainActor func test4SesPanoGuc() async throws {
        app.launch()
        sekme("Ses")
        let s = app.sliders["Bilgisayar sesi"]
        gor(s)
        try await bekle(1)
        cek("40-ses")
        kaydir(s)
        try await bekle(1)
        try await gitti(#"["ses", {"ad": null, "seviye": "#)
        app.buttons["Bilgisayar sessiz"].tap()
        try await bekle(1)
        cek("41-sessiz")
        try await gitti(#""sessiz": true"#)
        app.buttons["Google Chrome konuşurken duyulsun"].tap()
        gor(app.staticTexts["Konuşurken yalnız kulaklığı mavi olanları duyarsınız."])
        try await gitti(#"["duy", {"ac": true, "ad": "Google Chrome"}]"#)
        cek("41-kulaklik")
        app.buttons["Ses çıkışı"].tap()
        gor(app.buttons["Monitör"])
        cek("42-cikis")
        app.buttons["Monitör"].tap()
        app.buttons["Oynat ya da durdur"].tap()
        try await bekle(1)
        try await gitti(#"["cikis", {"id": "b"}]"#)
        try await gitti(#"["tus", {"tus": "oynat"}]"#)
        app.buttons["Pano"].tap()
        gor(app.buttons["Favoriler"])
        app.buttons["Favoriler"].tap()
        gor(app.buttons["Alkış"])
        cek("43-pano")
        app.buttons["Alkış"].tap()
        app.buttons["Efekt"].tap()
        gor(app.buttons["Zil"])
        try await gitti("Alkış.mp3")
        try await sunucu("durum/panosuz")
        gor(app.staticTexts["Ses Değiştirici kapalı."])
        cek("44-pano-kapali")
        sekme("Güç")
        gor(app.buttons["Kilitle"])
        try await bekle(1)
        cek("45-guc")
        app.buttons["Yeniden başlat"].tap()
        gor(app.alerts.firstMatch)
        cek("46-soru")
        onayla("Vazgeç")
        app.buttons["1 saat"].tap()
        onayla("Kur")
        gor(app.buttons["Kapanış 23:59 · Vazgeç"])
        cek("47-sureli")
        app.buttons["Kapanış 23:59 · Vazgeç"].tap()
        gor(app.buttons["1 saat"])
        app.buttons["Kilitle"].tap()
        try await bekle(1)
        try await gitti(#"["guc", {"is": "kilitle"}]"#)
        let o = try await sunucu("olay")
        XCTAssertFalse(o.contains("yeniden"), "Vazgeç denince de yeniden başlattı")
    }

    @MainActor func test5KilitliVeKopuk() async throws {
        try await sunucu("durum/kilitli")
        app.launch()
        gor(app.staticTexts["Bilgisayar kilitli ya da yönetici izni soruyor"], 60)
        cek("50-kilitli")
        try await sunucu("sifirla")
        gor(ekran1)
        ekran1.tap()
        gor(app.buttons["Küçült"])
        try await bekle(2)
        try await sunucu("durum/kopuk")
        gor(app.staticTexts["Bilgisayara ulaşılamıyor"])
        cek("51-kopuk-buyuk")
        app.buttons["Küçült"].tap()
        sekme("Güç")
        app.buttons["Kilitle"].tap()
        gor(app.staticTexts["Bilgisayara ulaşılamıyor"])
        cek("52-kopuk")
        try await sunucu("sifirla")
        try await bekle(6)
        XCTAssertFalse(app.staticTexts["Bilgisayara ulaşılamıyor"].exists, "bağlantı gelince uyarı kalkmadı")
        sekme("Ekran")
        try await bekle(4)
        let h = try await hiz()
        XCTAssertGreaterThan(h["son"]!, 30, "bağlantı gelince video başlamadı")
        cek("53-geri-geldi")
    }

    @MainActor func test6EskiCevapCubuguGeriAtmaz() async throws {
        app.launch()
        sekme("Ses")
        let s = app.sliders["Bilgisayar sesi"]
        gor(s)
        try await sunucu("durum/yavas")
        try await bekle(4)  // eski düzeyi söyleyecek cevap yolda
        kaydir(s)
        for _ in 0..<6 {
            try await bekle(0.7)
            XCTAssertFalse(app.staticTexts["35"].exists, "eski düzeye döndü")
        }
        cek("60-cubuk")
    }

    @MainActor func test0KareKodlaBaglanir() async throws {
        guard #available(iOS 16.4, *) else { return }
        app.launchEnvironment["BAGSIZ"] = "1"
        app.launch()
        gor(app.staticTexts["Cihaz bağla"], 60)
        let izin = ana.alerts.buttons.element(boundBy: 1)
        if izin.waitForExistence(timeout: 5) { izin.tap() }  // kamera
        cek("00-bagsiz")
        func ac(_ kod: String) { app.open(URL(string: "pckumanda://bagla?adres=http%3A%2F%2Flocalhost%3A8898&kod=" + kod)!) }
        ac("yanlis")
        onayla("Bağlan")
        gor(app.staticTexts["Kodun süresi geçmiş"])
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        ac("dogru")
        gor(app.alerts.buttons["Bağlan"])
        cek("01-soru")
        onayla("Bağlan")
        gor(ekran1, 30)
        cek("02-bagli")
        app.terminate()
        app.launch()  // anahtar kasada kaldı
        gor(ekran1, 60)
        app.open(URL(string: "pckumanda://bagla?adres=https%3A%2F%2Fkotu.ornek.ts.net&kod=x")!)
        gor(app.alerts["BAŞKA bir bilgisayar!"])
        cek("03-baska")
        onayla("Vazgeç")
        try await bekle(2)
        gor(ekran1)
        // Android de bağlanır, bildirimi şifreli gelir
        app.open(URL(string: "pckumanda://bagla?adres=http%3A%2F%2Flocalhost%3A8899&kod=dogru&parmak=" + String(repeating: "A", count: 43))!)
        onayla("Bağlan")
        gor(app.otherElements["Android ekranı"], 30)
        if izin.waitForExistence(timeout: 5) { izin.tap() }  // bildirim izni
        try await bekle(3)
        cek("04-android")
        try await gitti(#"["bildirim", {"cihaz": "deneme"}]"#)
        app.terminate()
        // simctl bildirim ekini çalıştırmıyor: burada yalnız ulaştığı görülür. Yazının açılışı testSifreliBildirim'de, ekin anahtar hakkı testflight.py'de denetlenir
        let gelen = ana.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'WhatsApp'")).firstMatch
        for _ in 0..<3 where !gelen.exists {
            try await sunucu("androidhaber")
            _ = gelen.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(gelen.exists, "Android'in bildirimi gelmedi")
        cek("05-android-bildirimi")
        app.launchEnvironment["BAGSIZ"] = nil
        app.launch()  // sonraki denemeler bilgisayarla başlar
        gor(app.buttons["Cihaz: Android"], 60)
        app.buttons["Cihaz: Android"].tap()
        menudan("Bilgisayar")
        gor(app.buttons["Cihaz: Bilgisayar"])
    }

    /// Telefonla konuşma: arka planda da sürer, bitince durur
    @MainActor func test9Konusma() async throws {
        app.launch()
        gor(app.buttons["Bilgisayarda konuş"], 60)
        app.buttons["Bilgisayarda konuş"].tap()
        let izin = ana.alerts.buttons.element(boundBy: 1)
        if izin.waitForExistence(timeout: 8) { izin.tap() }
        gor(app.staticTexts["Sesini alan: Kanki"], 20)
        cek("95-konusma")
        try await gitti(#"["konus/dinle", {}]"#)
        app.buttons["Telefonda sesi kapat"].tap()
        try await bekle(1)
        try await gitti(#"["konus", {"yazi": "sus"}]"#)
        XCUIDevice.shared.press(.home)
        try await bekle(3)
        let once = try await hiz()["konus"]!
        try await bekle(20)
        let sonra = try await hiz()["konus"]!
        print("HIZ arka planda saniyede \((sonra - once) / 20) ses paketi")
        XCTAssertGreaterThan(sonra - once, 600, "arka planda ses durdu")
        app.activate()
        try await sunucu("durum/kopuk")  // hat kopunca kendisi yeniden bağlanır
        try await bekle(3)
        try await sunucu("sifirla")
        try await bekle(4)
        try await sunucu("ornek")
        gor(app.staticTexts["Sesini alan: Kanki"], 30)
        app.buttons["Konuşmayı bitir"].tap()
        try await bekle(2)
        let bitti = try await hiz()["konus"]!
        try await bekle(2)
        let en = try await hiz()["konus"]!
        XCTAssertEqual(bitti, en, "bitince de ses gidiyor")
        XCTAssertFalse(app.staticTexts["Sesini alan: Kanki"].exists)
    }

    @MainActor func test9AndroidDokunma() async throws {
        app.launchEnvironment["ANDROID"] = "1"
        app.launch()
        gor(app.buttons["Cihaz: Bilgisayar"], 60)
        app.buttons["Cihaz: Bilgisayar"].tap()
        menudan("Android")
        let e = app.otherElements["Android ekranı"]
        gor(e)
        try await bekle(5)
        e.swipeUp()
        try await bekle(2)
        for parca in [#"{"ekran": 0, "is": "bas""#, #"{"birak": true, "noktalar": [["#] { try await gitti(#"["dokun", "# + parca) }
        cek("93-dokunma")
    }

    @MainActor func test9Android() async throws {
        app.launchEnvironment["ANDROID"] = "1"
        app.launch()
        gor(app.buttons["Cihaz: Bilgisayar"], 60)
        app.buttons["Cihaz: Bilgisayar"].tap()
        cek("90-menu")
        menudan("Android")
        let e = app.otherElements["Android ekranı"]
        gor(e)
        try await bekle(5)
        cek("91-android")
        let h = try await hiz()
        XCTAssertGreaterThan(h["son"]!, 30, "Android videosu gelmiyor")
        app.buttons["Ana ekran"].tap()
        app.buttons["Yazı yaz"].tap()
        gor(app.alerts.textFields.firstMatch)
        app.alerts.textFields.firstMatch.typeText("merhaba")
        onayla("Yaz")
        try await sunucu("durum/akilitli")
        gor(app.staticTexts["Android kilitli"])
        app.buttons["7"].tap()
        app.buttons["Tamam"].tap()
        cek("92-kilitli")
        try await bekle(1)
        for parca in [#"["tus", {"tus": "ana"}]"#, #"["yazi", {"metin": "merhaba"}]"#, #"["tus", {"tus": "7"}], ["tus", {"tus": "tamam"}]"#] { try await gitti(parca) }
        try await sunucu("sifirla")
        try await sunucu("durum/ariyor")
        gor(app.buttons["Reddet"])
        cek("92-ariyor")
        app.buttons["Reddet"].tap()
        app.buttons["Diğer"].tap()
        menudan("Android'i çaldır")
        try await bekle(1)
        try await sunucu("sifirla")
        sekme("Bildirimler")
        gor(app.buttons["Cevapla"])
        app.buttons["Cevapla"].tap()
        gor(app.alerts.textFields.firstMatch)
        app.alerts.textFields.firstMatch.typeText("tamam")
        onayla("Gönder")
        try await bekle(2)
        try await gitti(#"["cevap", {"metin": "tamam", "no": 2}]"#)
        cek("93-bildirimler")
        app.buttons["Cihaz: Android"].tap()
        menudan("Bağlı cihazlar")
        let ikili = app.buttons["Bilgisayar ve Android bağlantısını kes"]
        gor(ikili)
        cek("94-cihazlar")
        ikili.tap()
        onayla("Kes")
        try await bekle(2)
        XCTAssertFalse(ikili.exists, "ayrıldıktan sonra da bağlı görünüyor")
        try await gitti(#"["cihazlar", {"kes": "android"}], ["cihazlar", {"kes": "pc"}]"#)
        try await sunucu("durum/kopuk")
        app.buttons["Android bağlantısını kes"].tap()  // ulaşılamazken de kesilir
        onayla("Kes")
        try await bekle(2)
        XCTAssertFalse(app.buttons["Android bağlantısını kes"].exists)
        try await sunucu("sifirla")
        XCUIDevice.shared.press(.home)
        try await bekle(2)
        app.activate()
        try await bekle(3)
        try await gitti(#"["cihazlar", {"kes": "iphone"}]"#)  // sonradan söylendi
        app.buttons["Bitti"].tap()
        gor(app.buttons["Cihaz: Bilgisayar"])
    }

    /// Dosyalar: bakma, alma, bilgisayardan gelen; Android'de aynı ekran
    @MainActor func testDosyalar() async throws {
        try await sunucu("gelen")
        app.launchEnvironment["ANDROID"] = "1"
        app.launch()
        let izin = ana.alerts.buttons.element(boundBy: 1)
        if izin.waitForExistence(timeout: 20) { izin.tap() }  // bildirim izni
        gor(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cihaz: '")).firstMatch, 60)
        if app.buttons["Cihaz: Android"].exists {  // önceki deneme Android'de bırakmış
            app.buttons["Cihaz: Android"].tap()
            menudan("Bilgisayar")
        }
        sekme("Dosyalar")
        gor(app.staticTexts["gelen.txt geldi"], 60)
        gor(app.staticTexts["Deneme"])
        cek("95-dosyalar")
        app.staticTexts["Deneme"].tap()
        gor(app.staticTexts["not.txt"])
        cek("96-klasor")
        app.staticTexts["not.txt"].tap()
        gor(app.staticTexts["Deneme notu ğüş"])
        cek("97-belge")
        app.buttons["iPhone'a al"].tap()
        gor(app.staticTexts["not.txt geldi"], 60)
        gor(app.buttons["iPhone'dan gönder"])
        app.buttons["iPhone'dan gönder"].tap()
        gor(app.buttons["Yeni çekilenler"])
        cek("98-gonder")
        app.buttons["Dosyalar'dan"].tap()
        try await bekle(3)
        cek("99-secici")
        app.terminate()
        app.launch()
        gor(app.buttons["Cihaz: Bilgisayar"], 60)
        app.buttons["Cihaz: Bilgisayar"].tap()
        menudan("Android")
        sekme("Dosyalar")
        gor(app.staticTexts["Kamera"])
        cek("100-android-dosyalar")
        app.buttons["Cihaz: Android"].tap()
        menudan("Bilgisayar")
        gor(app.buttons["Cihaz: Bilgisayar"])
    }

    @MainActor func test7BildirimUygulamaKapaliyken() async throws {
        app.launch()
        let anahtar = app.buttons["Oyun kapanınca bildir"]
        gor(anahtar, 60)
        XCTAssertEqual(anahtar.value as? String, "Kapalı")  // bilgisayarda seçili ama telefonda izin yok
        anahtar.tap()
        let izin = ana.alerts.buttons.element(boundBy: 1)
        let ilk = ana.staticTexts["Bildirimler açık"]
        if izin.waitForExistence(timeout: 5) {  // izin önceki denemede verilmişse sorulmaz
            cek("70-izin")
            izin.tap()
        }
        _ = ilk.waitForExistence(timeout: 30)  // birkaç saniye durup kayboluyor, yavaş Mac kaçırabiliyor; asıl deneme aşağıda uygulama kapalıyken
        cek("71-deneme")
        try await bekle(2)
        XCTAssertEqual(anahtar.value as? String, "Açık")
        try await gitti(#"["haberli", {"ac": true, "pid": 3}]"#)
        try await gitti(#"["bildirim", {"cihaz": "deneme"}]"#)
        app.terminate()
        try await bekle(8)  // önceki bildirim ekrandan çekilsin
        try await sunucu("haberver")
        gor(ana.staticTexts["Oyun kapandı"], 10)
        cek("72-kapaliyken")
        app.launch()
        gor(anahtar)
        XCTAssertEqual(anahtar.value as? String, "Açık", "ayar kalıcı değil")
        anahtar.tap()
        try await bekle(2)
        XCTAssertEqual(anahtar.value as? String, "Kapalı")
        cek("73-kapali")
    }

    @MainActor func test11Bildirimler() async throws {
        app.launch()
        sekme("Bildirimler")
        gor(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Oyun kapandı'")).firstMatch)
        cek("95-bildirimler")
        sekme("Ses")
        try await bekle(3)
        cek("96-ses-pano")
    }

    @MainActor func test10Klavye() async throws {
        app.launch()
        gor(ekran1, 60)
        app.buttons["Klavye"].tap()
        gor(app.keyboards.firstMatch)
        let tanitim = app.buttons["Continue"]  // yeni sanal iPhone'un klavye tanıtımı
        if tanitim.waitForExistence(timeout: 5) { tanitim.tap() }
        try await bekle(2)
        cek("86-klavye")
        app.buttons["Klavyeyi kapat"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Dokun"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        try await bekle(2)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "yazı kutusu değilken klavye açıldı")
        app.buttons["Büyüt"].tap()
        gor(app.buttons["Küçült"])
        try await sunucu("durum/yazi")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        gor(app.keyboards.firstMatch)
        app.typeText("selam")
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        app.typeText("\n")
        try await bekle(2)
        let ham = try JSONSerialization.jsonObject(with: Data(try await sunucu("olay").utf8)) as? [[Any]] ?? []
        XCTAssertEqual(ham.compactMap { ($0.last as? [String: Any])?["metin"] as? String }.joined(), "selam\u{8}\n")
        cek("87-klavye-dikey")
        app.buttons["Klavyeyi kapat"].tap()
        gor(app.buttons["Çevir"])
        app.buttons["Çevir"].tap()
        try await bekle(3)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.8)).tap()
        gor(app.keyboards.firstMatch)
        try await bekle(2)
        cek("88-klavye-yatay")
        app.buttons["Klavyeyi kapat"].tap()
        gor(app.buttons["Küçült"])
        cek("89-klavye-kapandi")
    }

    @MainActor func test8YakinlasmaFareDokunmatik() async throws {
        app.launch()
        gor(ekran1, 60)
        try await bekle(2)
        ekran1.pinch(withScale: 3, velocity: 3)
        try await bekle(3)
        cek("80-dikey-yakin")
        let yakin = try await hiz()
        XCTAssertEqual(yakin["buyuk"], 1, "yakından bakınca net yayına geçmedi")
        XCTAssertFalse(app.buttons["Küçült"].exists)
        app.buttons["Dokun"].tap()
        let g = app.buttons["1. ekran"]
        gor(g)
        let orta = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        orta.tap()
        try await bekle(1)
        try await gitti(#"["fare", {"ekran": 0, "is": "tikla", "tus": "sol", "x": 0."#)
        orta.press(forDuration: 1)
        try await bekle(1)
        try await gitti(#""is": "tikla", "tus": "sag", "x": 0."#)
        let alt = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.25))
        orta.press(forDuration: 0.05, thenDragTo: alt)
        try await bekle(1)
        try await gitti(#""is": "teker""#)
        orta.press(forDuration: 1, thenDragTo: alt)
        try await bekle(1)
        try await gitti(#""is": "bas", "tus": "sol", "x": 0."#)
        try await gitti(#""is": "birak""#)
        cek("81-dokunmatik")
        try await sunucu("sifirla")
        app.buttons["Fare"].tap()
        try await bekle(1)
        try await gitti(#"["fare", {"ekran": 0, "is": "kay", "tus": "sol", "x": 0, "y": 0}]"#)
        orta.press(forDuration: 0.05, thenDragTo: alt)
        orta.tap()
        try await bekle(1)
        try await gitti(#"["fare", {"ekran": 0, "is": "tikla", "tus": "sol"}]"#)
        cek("82-fare")
        app.buttons["Büyüt"].tap()
        gor(app.buttons["Küçült"])
        app.buttons["Dokununca: Fare"].tap()
        try await bekle(1)
        cek("83-menu")
        menudan("Bak")  // açılan menüdeki, arkadaki sayfadaki değil
        try await bekle(1)
        cek("85-buyuk-dikey")
        app.buttons["Çevir"].tap()
        try await bekle(3)
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        cek("84-buyuk-yatay")
        app.buttons["Küçült"].tap()
        gor(ekran1)
    }

    @MainActor func test12RehberOnizlemeKucultme() async throws {
        app.launchArguments = []
        app.launch()
        gor(app.buttons["Anladım"], 60)
        cek("90-rehber")
        app.buttons["Anladım"].tap()
        let onizle = app.buttons["Not Defteri önizle"]
        gor(onizle, 30)
        try await bekle(4)
        cek("91-kucuk-resimler")
        onizle.tap()
        gor(app.images["Not Defteri önizlemesi"])
        cek("92-onizleme")
        app.buttons["Öne getir"].tap()
        try await bekle(1)
        try await gitti(#"["one", {"ad": "Not Defteri""#)
        app.buttons["Not Defteri küçült"].tap()
        try await bekle(1)
        try await gitti(#"["kucult", {"ad": "Not Defteri""#)
        onizle.tap()
        gor(app.staticTexts["Pencere küçültülmüş ya da kapanmış"])
        app.buttons["Kapat"].tap()
        app.buttons["Cihazlar nasıl bağlanır?"].tap()
        gor(app.buttons["Anladım"])
        app.buttons["Anladım"].tap()
        XCTAssertTrue(app.buttons["Anladım"].waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        gor(onizle, 60)  // rehber bir kez gösterilir
    }

    @MainActor func test13EkranKaydi() async throws {
        app.launch()
        gor(app.buttons["Ekranı kaydet"], 60)
        app.buttons["Ekranı kaydet"].tap()
        gor(app.buttons["Kaydı bitir"])
        try await gitti(#"["kayit", {"ekran": 0}]"#)
        try await bekle(3)
        cek("95-kayit")
        gor(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "\\d+ ms · RAM %44 · CPU %18 · GPU %43")).firstMatch)
        app.buttons["Büyüt"].tap()
        gor(app.buttons["Küçült"])
        let bitir = app.buttons.matching(identifier: "Kaydı bitir").allElementsBoundByIndex.last { $0.isHittable }
        XCTAssertNotNil(bitir)
        cek("96-kayit-buyuk")
        bitir?.tap()
        gor(app.staticTexts["Kaydedildi: Videolar → Ekran kayıtları → Ekran.mp4"])
    }
}
