import XCTest
@testable import Verge

final class CityPackTests: XCTestCase {
    private let pack = CityPack.productID

    func testNoEntitlementsMeansNoPack() {
        XCTAssertFalse(CityPackEntitlements.ownsPack([]))
    }

    func testVerifiedUnrevokedPackUnlocks() {
        XCTAssertTrue(CityPackEntitlements.ownsPack([CityPackEntitlement(productID: pack, revocationDate: nil)]))
    }

    func testRefundedPackDoesNotUnlock() {
        let refunded = CityPackEntitlement(productID: pack, revocationDate: Date(timeIntervalSince1970: 0))
        XCTAssertFalse(CityPackEntitlements.ownsPack([refunded]))
    }

    func testOtherProductsDoNotUnlock() {
        let other = CityPackEntitlement(productID: "net.hyperpurity.offtheclock.city.tokyo", revocationDate: nil)
        XCTAssertFalse(CityPackEntitlements.ownsPack([other]))
    }

    func testARepurchaseAfterARefundUnlocks() {
        let refunded = CityPackEntitlement(productID: pack, revocationDate: Date(timeIntervalSince1970: 0))
        let current = CityPackEntitlement(productID: pack, revocationDate: nil)
        XCTAssertTrue(CityPackEntitlements.ownsPack([refunded, current]))
    }
}
