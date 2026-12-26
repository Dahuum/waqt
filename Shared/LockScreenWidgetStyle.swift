import Foundation

enum LockScreenWidgetStyle: String, CaseIterable, Codable, Identifiable {
    case prayerWave        // rectangular
    case ringCountdown     // circular
    case countdownCard     // rectangular
    case currentAndNext    // rectangular
    case allPrayersList    // rectangular
    case currentProgress   // circular
    case compactGrid       // rectangular
    case nextPrayerDetail  // rectangular

    var title: String { String(displayName.prefix { $0 != "·" }).trimmingCharacters(in: .whitespaces) }
    var widgetKind: String { "AwdahPrayer." + rawValue }

    var id: String { rawValue }

    /// The accessory family this style is designed for.
    enum Family { case circular, rectangular }

    var naturalFamily: Family {
        switch self {
        case .ringCountdown, .currentProgress:
            return .circular
        case .prayerWave, .countdownCard, .currentAndNext,
             .allPrayersList, .compactGrid, .nextPrayerDetail:
            return .rectangular
        }
    }

    /// Label shown in the Settings picker, annotated with its family.
    var displayName: String {
        switch self {
        case .prayerWave:       return "Prayer Wave · Rectangular"
        case .ringCountdown:    return "Ring Countdown · Circular"
        case .countdownCard:    return "Countdown Card · Rectangular"
        case .currentAndNext:   return "Current & Next · Rectangular"
        case .allPrayersList:   return "All Prayers List · Rectangular"
        case .currentProgress:  return "Current Progress · Circular"
        case .compactGrid:      return "Compact Grid · Rectangular"
        case .nextPrayerDetail: return "Next Prayer Detail · Rectangular"
        }
    }
}

/// Per-family defaults for the original Salat kind. Named kinds ignore these.
struct SalatDesigns: Codable, Equatable {
    private var circular: LockScreenWidgetStyle?
    private var rectangular: LockScreenWidgetStyle?
    private var small: LockScreenWidgetStyle?
    private var medium: LockScreenWidgetStyle?

    init(legacy: LockScreenWidgetStyle) {
        choose(legacy, lock: true)
    }

    func chosen(lock: Bool, round: Bool) -> LockScreenWidgetStyle? {
        let saved = lock ? (round ? circular : rectangular) : (round ? small : medium)
        if let saved, (saved.naturalFamily == .circular) == round { return saved }
        guard lock else { return nil }
        return round ? .ringCountdown : .countdownCard
    }

    mutating func choose(_ style: LockScreenWidgetStyle, lock: Bool) {
        if style.naturalFamily == .circular {
            if lock { circular = style } else { small = style }
        } else {
            if lock { rectangular = style } else { medium = style }
        }
    }

    mutating func resetHome(small isSmall: Bool) {
        if isSmall { small = nil } else { medium = nil }
    }
}

// Gallery search is independent of the device language and of the Quran text index.
enum GalleryItem: Hashable, Identifiable {
    case review, opening, shortcuts, minimal
    case design(LockScreenWidgetStyle)

    enum Size: String, CaseIterable {
        case small = "Small", medium = "Medium", large = "Large"
        case rectangle = "Rectangular", circle = "Circular", inline = "Inline"
        var lock: Bool { self == .rectangle || self == .circle || self == .inline }
    }

    var id: String {
        switch self {
        case .review: return "AwdahReview"
        case .opening: return "AwdahOpening"
        case .shortcuts: return "AwdahShortcuts"
        case .minimal: return "SalatWidget"
        case .design(let style): return style.widgetKind
        }
    }

    var name: String {
        switch self {
        case .review: return "Daily review"
        case .opening: return "Finish the ayah"
        case .shortcuts: return "Quran shortcuts"
        case .minimal: return "Minimal Card"
        case .design(let style): return style.title
        }
    }

    var quran: Bool {
        switch self {
        case .review, .opening, .shortcuts: return true
        default: return false
        }
    }

    func supports(_ size: Size) -> Bool {
        switch self {
        case .review, .opening: return [.small, .medium, .rectangle].contains(size)
        case .shortcuts: return size.lock || size == .medium
        case .minimal: return !size.lock
        case .design(let style):
            return style.naturalFamily == .circular
                ? [.small, .circle].contains(size) : [.medium, .rectangle].contains(size)
        }
    }

    static let all: [GalleryItem] = [.review, .opening, .shortcuts, .minimal]
        + LockScreenWidgetStyle.allCases.map { .design($0) }

    private var terms: String {
        switch self {
        case .review: return "مراجعة يومية مراجعه حفظ تثبيت حزب ثمن ورد تقدم حِفظ murajaa morajaa hifz progress daily revision révision quotidienne"
        case .opening: return "أكمل الآية اية آيات بداية اختبار تحدي كلمات حفظ ayat verse challenge words complete verset complétez"
        case .shortcuts: return "اختصارات القرآن قراءة متابعة علامة المرجعية مصحف استئناف bookmark resume read signet lecture raccourcis"
        case .minimal: return "بطاقة بسيطة أوقات مواقيت اليوم مواعيد قائمة timetable schedule times horaires simple"
        case .design(let style):
            switch style {
            case .ringCountdown: return "حلقة العد التنازلي المتبقي timer remaining anneau décompte"
            case .currentProgress: return "تقدم الصلاة الحالية حلقة الوقت الحالي now ring progression actuelle"
            case .prayerWave: return "موجة الصلاة منحنى أوقات curve vague courbe"
            case .countdownCard: return "بطاقة العد التنازلي الوقت المتبقي timer remaining carte décompte"
            case .currentAndNext: return "الصلاة الحالية والقادمة التالية الآن now suivante actuelle"
            case .allPrayersList: return "جميع الصلوات قائمة أوقات مواقيت مواعيد schedule times horaires liste"
            case .compactGrid: return "شبكة مصغرة مختصرة أوقات مواقيت مواعيد times grille compacte"
            case .nextPrayerDetail: return "تفاصيل الصلاة القادمة التالية وقت remaining prochaine détails"
            }
        }
    }

    func matches(_ query: String) -> Bool {
        func normalize(_ text: String) -> String {
            text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
                .replacingOccurrences(of: "[ً-ٰٟ]", with: "", options: .regularExpression)
                .replacingOccurrences(of: "[أإآٱ]", with: "ا", options: .regularExpression)
                .replacingOccurrences(of: "ة", with: "ه")
                .replacingOccurrences(of: "ـ", with: "")
        }
        let category = quran ? "quran coran warsh قرآن ورش مصحف" :
            "salat salah prayer prière صلاة صلوات فجر ظهر عصر مغرب عشاء fajr dhuhr asr maghrib isha"
        let text = normalize(name + " " + terms + " " + category)
        return normalize(query).split(whereSeparator: \.isWhitespace).allSatisfy { term in
            text.contains(term) || (term.hasPrefix("ال") && term.count > 3 && text.contains(term.dropFirst(2)))
        }
    }
}
