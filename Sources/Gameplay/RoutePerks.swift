/// Values are fixed when the roof is drawn so the offer and the payout agree.
struct RoutePerks {
    let coffeePercent: Int
    let leavePay: Int

    init?(kind: SplitRoute.Kind, modifiers: RunModifiers) {
        switch kind {
        case .gallery, .vent, .canopy: break
        case .wall, .skylight, .stamp: return nil
        }
        coffeePercent = Int((10 * modifiers.energyGainScale).rounded())
        leavePay = Int((4 * modifiers.salaryMultiplier).rounded())
    }

    static func coffee(_ percent: Int) -> String {
        let name = L10n.pick(zh: "冰美式", ja: "アイスコーヒー", ko: "아이스 아메리카노",
                             en: "ICED COFFEE", fr: "CAFÉ GLACÉ", es: "CAFÉ FRÍO")
        if percent == 0 {
            return L10n.pick(zh: "能量已满", ja: "エネルギー満タン", ko: "에너지 가득",
                             en: "ENERGY FULL", fr: "ÉNERGIE MAX", es: "ENERGÍA LLENA")
        }
        return "\(name) ⚡+\(percent)%"
    }

    static func leave(_ pay: Int) -> String {
        let name = L10n.pick(zh: "带薪休假券", ja: "有休券", ko: "유급 휴가권",
                             en: "PAID LEAVE", fr: "CONGÉ PAYÉ", es: "DÍA PAGADO")
        return "\(name) \(L10n.salaryGainText(pay))"
    }

    var slideOffer: String {
        let slide = L10n.pick(zh: "滑铲", ja: "スライド", ko: "슬라이드", en: "SLIDE", fr: "GLISSE", es: "DESLIZA")
        return "↓ \(slide) · \(Self.leave(leavePay))"
    }
}
