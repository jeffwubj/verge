import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CitySpecialArtTests: XCTestCase {
    private let theme = GameTheme.day.palette

    func testEveryCityBuildsAllFourSpecialPiecesAndKeepsGlassContacts() {
        for city in GameCity.allCases {
            let hallFrame = CGRect(x: 10, y: 30, width: 320, height: 100)
            let hall = HallVisualBuilder.buildHallway(
                floorFrame: hallFrame, hallHeight: 72, wallType: 0, windowType: 0,
                theme: theme, city: city
            )
            XCTAssertEqual(hall.windows.count, 2, city.rawValue)
            XCTAssertEqual(hall.ceilingRect.minY, hallFrame.maxY + 72, city.rawValue)
            XCTAssertTrue(hall.node.children.contains { $0.children.count > 4 }, city.rawValue)

            let launch = HallVisualBuilder.buildHallway(
                floorFrame: hallFrame, hallHeight: 72, wallType: 0, windowType: 0,
                theme: theme, isLaunchOffice: true, city: city
            )
            XCTAssertTrue(launch.windows.isEmpty, city.rawValue)
            XCTAssertEqual(launch.ceilingRect, hall.ceilingRect, city.rawValue)

            let roofFrame = CGRect(x: 10, y: 0, width: 448, height: 150)
            let board = BillboardVisualBuilder.buildBillboard(frame: roofFrame, panelHeight: 180, theme: theme, city: city)
            let crane = CraneVisualBuilder.buildCrane(frame: roofFrame, theme: theme, city: city)
            XCTAssertTrue(board.node.children.contains { $0.children.count > 4 }, city.rawValue)
            XCTAssertTrue(crane.node.children.contains { $0.children.count > 4 }, city.rawValue)
            XCTAssertTrue(labels(in: board.node).contains("DDL"), city.rawValue)
            XCTAssertTrue(labels(in: board.node).contains("996"), city.rawValue)
        }
    }

    func testRealRenderNineCities() throws {
        let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("city-special-art", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for city in GameCity.allCases {
            let scene = SKScene(size: CGSize(width: 960, height: 560))
            scene.scaleMode = .resizeFill
            scene.backgroundColor = theme.skyBottom
            let hall = HallVisualBuilder.buildHallway(
                floorFrame: CGRect(x: 10, y: 60, width: 220, height: 100), hallHeight: 70,
                wallType: 0, windowType: 0, theme: theme, isLaunchOffice: true, city: city
            )
            scene.addChild(hall.node)
            scene.addChild(BillboardVisualBuilder.buildBillboard(
                frame: CGRect(x: 250, y: 60, width: 210, height: 120), panelHeight: 180, theme: theme, city: city
            ).node)
            scene.addChild(CraneVisualBuilder.buildCrane(
                frame: CGRect(x: 480, y: 60, width: 220, height: 150), theme: theme, city: city
            ).node)
            scene.addChild(CitySceneBuilders.buildCityFacade(
                frame: CGRect(x: 720, y: 60, width: 220, height: 300), city: city, theme: theme, seed: 1
            ).rootNode)
            let view = SKView(frame: CGRect(x: 0, y: 0, width: 960, height: 560))
            view.presentScene(scene)
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let texture = try XCTUnwrap(view.texture(from: scene), city.rawValue)
            let cgImage = try XCTUnwrap(texture.cgImage(), city.rawValue)
            let data = try XCTUnwrap(UIImage(cgImage: cgImage).pngData())
            try data.write(to: output.appendingPathComponent("\(city.rawValue).png"))
        }
    }

    private func labels(in node: SKNode) -> [String] {
        let own = (node as? SKLabelNode).flatMap { $0.text }.map { [$0] } ?? []
        return own + node.children.flatMap { labels(in: $0) }
    }
}
