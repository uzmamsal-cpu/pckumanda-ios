import AppIntents
import Foundation

// Kapatma, uyutma, yeniden başlatma bilerek yok: Siri yanlış anlarsa kaydedilmemiş iş gider.

struct Ulasilamadi: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "Bilgisayara ulaşılamadı" }
}

func gonder(_ uc: String, _ govde: [String: String]) async throws {
    var istek = URLRequest(url: adres.appendingPathComponent("api/" + uc), timeoutInterval: 12)
    istek.httpMethod = "POST"
    istek.setValue("1", forHTTPHeaderField: "X-Aktar")
    istek.httpBody = try JSONEncoder().encode(govde)
    guard let (_, cevap) = try? await URLSession.shared.data(for: istek), (cevap as? HTTPURLResponse)?.statusCode == 200 else { throw Ulasilamadi() }
}

struct Kilitle: AppIntent {
    static var title: LocalizedStringResource = "Bilgisayarı kilitle"
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await gonder("guc", ["is": "kilitle"])
        return .result(dialog: "Bilgisayar kilitlendi")
    }
}

struct Karart: AppIntent {
    static var title: LocalizedStringResource = "Ekranları karart"
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await gonder("guc", ["is": "karart"])
        return .result(dialog: "Ekranlar karardı")
    }
}

struct Muzik: AppIntent {
    static var title: LocalizedStringResource = "Müziği durdur ya da sürdür"
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await gonder("tus", ["tus": "oynat"])
        return .result(dialog: "Tamam")
    }
}

struct Komutlar: AppShortcutsProvider {  // Siri'ye söylenecek sözde uygulamanın adı geçmek zorunda
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: Kilitle(), phrases: ["\(.applicationName) kilitle", "\(.applicationName) ile bilgisayarı kilitle"],
                    shortTitle: "Kilitle", systemImageName: "lock")
        AppShortcut(intent: Karart(), phrases: ["\(.applicationName) ekranları karart", "\(.applicationName) ile ekranları karart"],
                    shortTitle: "Ekranları karart", systemImageName: "moon")
        AppShortcut(intent: Muzik(), phrases: ["\(.applicationName) müziği durdur", "\(.applicationName) müziği sürdür"],
                    shortTitle: "Müzik", systemImageName: "playpause")
    }
}
