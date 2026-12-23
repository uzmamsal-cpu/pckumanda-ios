import XCTest

final class Denemeler: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        try await sunucu("ac")
    }

    func sunucu(_ is_: String) async throws {
        _ = try await URLSession.shared.data(from: URL(string: "http://localhost:8898/\(is_)")!)
    }

    @MainActor func gor(_ yazi: String, _ sure: TimeInterval = 20) {
        XCTAssertTrue(app.staticTexts[yazi].waitForExistence(timeout: sure), "\(yazi) görünmedi:\n\(app.debugDescription)")
    }

    @MainActor func cek(_ ad: String) {
        let e = XCTAttachment(screenshot: app.screenshot())
        e.name = ad
        e.lifetime = .keepAlways
        add(e)
    }

    @MainActor func testSorularVePaylasma() async throws {
        app.launch()
        gor("Deneme sayfası", 60)
        app.buttons["Sor"].tap()
        XCTAssertTrue(app.alerts["Kapansın mı?"].waitForExistence(timeout: 10))
        cek("soru")
        app.alerts.buttons["Vazgeç"].tap()
        gor("soru:false")
        app.buttons["Sor"].tap()
        app.alerts.buttons["Tamam"].tap()
        gor("soru:true")
        app.buttons["Ad"].tap()
        let kutu = app.alerts.textFields.firstMatch
        XCTAssertTrue(kutu.waitForExistence(timeout: 10))
        kutu.typeText("2")
        app.alerts.buttons["Tamam"].tap()
        gor("ad:Oyun2")
        app.buttons["Dışarı"].tap()  // başka siteye gidemez
        gor("Deneme sayfası")
        app.buttons["Paylaş"].tap()
        gor("paylaşılıyor")
        try await Task.sleep(nanoseconds: 5_000_000_000)
        cek("paylasma")
    }

    @MainActor func testKopukkenSonraYenidenAcilir() async throws {
        try await sunucu("kapat")
        app.launch()
        gor("Bilgisayara ulaşılamıyor", 60)
        cek("kopuk")
        try await sunucu("ac")
        gor("Deneme sayfası", 90)  // düğmeye basmadan kendisi toparlanır
        cek("acik")
        // telefonda saklananlar (hazır düzenler) kapanınca kaybolmaz
        let onceki = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'açılış:'")).firstMatch.label
        try await Task.sleep(nanoseconds: 9_000_000_000)  // WebKit saklamayı gecikmeli yazar; bu arada sayfa kendi kendine yenilenmemeli
        XCTAssertTrue(app.staticTexts[onceki].exists)
        app.terminate()
        app.launch()
        gor("Deneme sayfası")
        gor("açılış:\(Int(onceki.dropFirst(7))! + 1)")
    }
}
