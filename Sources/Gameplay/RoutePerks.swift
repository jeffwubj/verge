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
}
