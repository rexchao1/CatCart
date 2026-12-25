import SwiftUI

// What the phone remembers: how far she has got, her stars, which cat keeps her
// company, and the settings. Saved in UserDefaults on every change.

enum Lang: String, CaseIterable {
    case hans, hant, en

    var label: String {
        switch self {
        case .hans: return "简体中文"
        case .hant: return "繁體中文"
        case .en: return "English"
        }
    }

    /// The voice that reads the praise out loud.
    var voice: String {
        switch self {
        case .hans: return "zh-CN"
        case .hant: return "zh-TW"
        case .en: return "en-US"
        }
    }

    /// Simplified Chinese unless the phone is set to Traditional Chinese or English.
    static var fromPhone: Lang {
        let id = Locale.preferredLanguages.first ?? "zh-Hans"
        if id.hasPrefix("zh-Hant") || id.hasPrefix("zh-TW") || id.hasPrefix("zh-HK") || id.hasPrefix("zh-MO") { return .hant }
        if id.hasPrefix("zh") { return .hans }
        return .hans
    }
}

/// The cats she can pick. Each is a model in CatCart/Models.
enum CatChoice: String, CaseIterable {
    case lilac, bean, ginger, tux, siamese, fluffy

    var modelName: String { self == .lilac ? "cat_kitten" : "cat_\(rawValue)" }

    var name: String {
        switch self {
        case .lilac: return tr("灰灰", "灰灰", "Lilac")
        case .bean: return tr("豆豆", "豆豆", "Bean")
        case .ginger: return tr("橘子", "橘子", "Ginger")
        case .tux: return tr("警长", "警長", "Tux")
        case .siamese: return tr("咪咪", "咪咪", "Miso")
        case .fluffy: return tr("毛毛", "毛毛", "Fluffy")
        }
    }
}

final class Store: ObservableObject {
    static let shared = Store()
    private let d = UserDefaults.standard

    /// The next level to play (the highest one reached).
    @Published var level: Int { didSet { d.set(level, forKey: "level") } }
    /// Best stars per level, keyed by level number.
    @Published var stars: [Int: Int] { didSet { d.set(Dictionary(uniqueKeysWithValues: stars.map { (String($0.key), $0.value) }), forKey: "stars") } }
    @Published var lang: Lang { didSet { d.set(lang.rawValue, forKey: "lang") } }
    @Published var cat: CatChoice { didSet { d.set(cat.rawValue, forKey: "cat") } }
    @Published var music: Bool { didSet { d.set(music, forKey: "music"); Sound.shared.musicOn(music) } }
    @Published var sfx: Bool { didSet { d.set(sfx, forKey: "sfx") } }
    @Published var voice: Bool { didSet { d.set(voice, forKey: "voice") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }

    private init() {
        level = max(1, d.integer(forKey: "level"))
        let raw = d.dictionary(forKey: "stars") as? [String: Int] ?? [:]
        stars = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Int(k).map { ($0, v) } })
        lang = d.string(forKey: "lang").flatMap(Lang.init) ?? Lang.fromPhone
        cat = d.string(forKey: "cat").flatMap(CatChoice.init) ?? .lilac
        music = d.object(forKey: "music") as? Bool ?? true
        sfx = d.object(forKey: "sfx") as? Bool ?? true
        voice = d.object(forKey: "voice") as? Bool ?? true
        haptics = d.object(forKey: "haptics") as? Bool ?? true
        // Screenshots and testing: CATCART_LEVEL=n starts at level n.
        if let n = Dev.number("CATCART_LEVEL") { level = n }
    }

    var totalStars: Int { stars.values.reduce(0, +) }

    func finished(level n: Int, stars s: Int) {
        stars[n] = max(stars[n] ?? 0, s)
        if n >= level { level = n + 1 }
    }
}

/// Picks the text for the language in use: simplified, traditional, English.
func tr(_ hans: String, _ hant: String, _ en: String) -> String {
    switch Store.shared.lang {
    case .hans: return hans
    case .hant: return hant
    case .en: return en
    }
}

/// Switches for testing and screenshots, read from the environment
/// (CATCART_PLAY=1) or from the app's defaults
/// (`defaults write com.rexchao.catcart CATCART_PLAY -bool YES`).
enum Dev {
    static func flag(_ name: String) -> Bool {
        ProcessInfo.processInfo.environment[name] != nil || UserDefaults.standard.bool(forKey: name)
    }

    static func number(_ name: String) -> Int? {
        if let v = ProcessInfo.processInfo.environment[name].flatMap(Int.init) { return v }
        let v = UserDefaults.standard.integer(forKey: name)
        return v > 0 ? v : nil
    }
}
