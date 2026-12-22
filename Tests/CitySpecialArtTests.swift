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
            let upperFrame = CGRect(x: hallFrame.minX, y: hall.ceilingRect.minY,
                                    width: hallFrame.width, height: hall.ceilingRect.height)
            let midWall = CitySpecialArt.hallMidWall(frame: upperFrame, city: city).calculateAccumulatedFrame()
            XCTAssertGreaterThan(midWall.minY, hall.ceilingRect.minY, city.rawValue)
            XCTAssertLessThan(midWall.maxY, 480, city.rawValue)

            let launch = HallVisualBuilder.buildHallway(
                floorFrame: hallFrame, hallHeight: 72, wallType: 0, windowType: 0,
                theme: theme, isLaunchOffice: true, city: city
            )
            XCTAssertTrue(launch.windows.isEmpty, city.rawValue)
            XCTAssertEqual(launch.ceilingRect, hall.ceilingRect, city.rawValue)

            let roofFrame = CGRect(x: 10, y: 0, width: 448, height: 150)
            let board = BillboardVisualBuilder.buildBillboard(frame: roofFrame, panelHeight: 180, theme: theme, city: city)
            let crane = CraneVisualBuilder.buildCrane(frame: roofFrame, theme: theme, city: city)
            XCTAssertEqual(board.node.name, "billboard.city.\(city.rawValue)")
            XCTAssertGreaterThan(board.node.children.count, 25, city.rawValue)
            let signBounds = board.node.calculateAccumulatedFrame()
            XCTAssertGreaterThanOrEqual(signBounds.minX, roofFrame.minX - 2, city.rawValue)
            XCTAssertLessThanOrEqual(signBounds.maxX, roofFrame.maxX + 2, city.rawValue)
            XCTAssertLessThanOrEqual(signBounds.maxY, roofFrame.maxY + 182, city.rawValue)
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

            // At game scale, show the entire sign silhouette beside a breakable
            // hallway. The glass at both ends must remain visible below the facade.
            let close = SKScene(size: CGSize(width: 960, height: 560))
            close.scaleMode = .resizeFill
            close.backgroundColor = theme.skyBottom
            let nearBoard = BillboardVisualBuilder.buildBillboard(
                frame: CGRect(x: 25, y: 120, width: 390, height: 160),
                panelHeight: 192, theme: theme, city: city
            )
            close.addChild(nearBoard.node)
            let nearHall = HallVisualBuilder.buildHallway(
                floorFrame: CGRect(x: 490, y: 120, width: 430, height: 100),
                hallHeight: 70, wallType: 0, windowType: 0, theme: theme, city: city
            )
            XCTAssertEqual(nearHall.windows.count, 2, city.rawValue)
            close.addChild(nearHall.node)
            let closeView = SKView(frame: CGRect(x: 0, y: 0, width: 960, height: 560))
            closeView.presentScene(close)
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let closeTexture = try XCTUnwrap(closeView.texture(from: close), city.rawValue)
            let closeImage = try XCTUnwrap(closeTexture.cgImage(), city.rawValue)
            let closeData = try XCTUnwrap(UIImage(cgImage: closeImage).pngData())
            try closeData.write(to: output.appendingPathComponent("\(city.rawValue)-close.png"))
        }
    }

    func testActualLaunchCameraForNineCities() throws {
        let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("city-special-art", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for city in GameCity.allCases {
            let scene = SKScene(size: CGSize(width: 960, height: 560))
            scene.backgroundColor = theme.skyBottom
            let world = SKNode(), foreground = SKNode()
            scene.addChild(world)
            scene.addChild(foreground)
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
            builder.reset(theme: theme, seed: 0x996, modifiers: .combine(city: city, theme: .day), mode: .legacy)
            let start = builder.startingPlayerPosition
            let player = SKSpriteNode(color: .black, size: CGSize(width: 12, height: GameConfig.playerHeight))
            player.position = start
            player.zPosition = 30
            world.addChild(player)
            let view = SKView(frame: CGRect(x: 0, y: 0, width: 960, height: 560))
            view.presentScene(scene)
            RunLoop.current.run(until: Date().addingTimeInterval(0.12))
            let texture = try XCTUnwrap(view.texture(from: scene), city.rawValue)
            let image = try XCTUnwrap(texture.cgImage(), city.rawValue)
            let data = try XCTUnwrap(UIImage(cgImage: image).pngData())
            try data.write(to: output.appendingPathComponent("\(city.rawValue)-play.png"))
        }
    }

    private func labels(in node: SKNode) -> [String] {
        let own = (node as? SKLabelNode).flatMap { $0.text }.map { [$0] } ?? []
        return own + node.children.flatMap { labels(in: $0) }
    }
}
