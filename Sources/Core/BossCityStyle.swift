import Foundation

// MARK: - Boss City Style
//
// Pure, deterministic per-city look for the computer-throwing boss: wardrobe,
// projectile, landmark dressing, and effect colours. No SpriteKit dependency so
// the catalog can be unit-tested and consumed by the core boss, the visual
// builders, and the asset manifest alike.

/// 24-bit RGB colour used by the boss style catalog.
public struct BossColor: Hashable, Sendable {
    public let hex: UInt32

    public init(_ hex: UInt32) {
        self.hex = hex & 0xFF_FFFF
    }

    public var red: Double { Double((hex >> 16) & 0xFF) / 255.0 }
    public var green: Double { Double((hex >> 8) & 0xFF) / 255.0 }
    public var blue: Double { Double(hex & 0xFF) / 255.0 }
}

/// What the boss wears on its head.
public enum BossHeadwear: String, CaseIterable, Sendable {
    case slickBack
    case flatCap
    case ushanka
    case bowler
    case baseballCap
    case sunHat
    case fedora
    case hardHat
    case headband
}

/// Neckwear or chest accessory drawn over the shirt.
public enum BossNeckwear: String, CaseIterable, Sendable {
    case necktie
    case bowTie
    case lanyard
    case scarf
    case openCollar
    case boloTie
    case mandarinCollar
    case ascot
    case flowerLei
}

/// Outer layer silhouette.
public enum BossOuterwear: String, CaseIterable, Sendable {
    case suitJacket
    case overcoat
    case pufferVest
    case blazer
    case trenchCoat
    case shortSleeveShirt
    case changshan
    case windbreaker
}

/// Device the boss hurls at the runner.
public enum BossProjectileKind: String, CaseIterable, Sendable {
    case laptop
    case tablet
    case monitor
    case keyboard
    case towerPC
    case calculator
    case smartphone
    case cashRegister
    case abacus
}

/// Landmark silhouette drawn into the skyline dressing behind the boss.
public enum BossLandmarkKind: String, CaseIterable, Sendable {
    case artDecoSpire
    case hillsideSign
    case suspensionBridge
    case latticeTower
    case clockTower
    case basilicaSpires
    case drumTower
    case pearlTower
    case templeSpire
}

/// Rooftop prop placed on the boss chunk.
public enum BossRoofPropKind: String, CaseIterable, Sendable {
    case waterTower
    case palmTree
    case cableCarStop
    case vendingMachine
    case phoneBox
    case mosaicBench
    case paperLanternPole
    case neonBillboard
    case tukTuk
}

/// Ambient particle signature around the boss.
public enum BossAmbientEffect: String, CaseIterable, Sendable {
    case steam
    case dustMotes
    case fogWisps
    case neonSparks
    case drizzle
    case mosaicGlints
    case smogHaze
    case lanternEmbers
    case fireflies
}

/// Boss wardrobe for one city.
public struct BossOutfit: Hashable, Sendable {
    public let headwear: BossHeadwear
    public let neckwear: BossNeckwear
    public let outerwear: BossOuterwear
    public let suit: BossColor
    public let suitShadow: BossColor
    public let shirt: BossColor
    public let accent: BossColor
    public let skin: BossColor
    public let hair: BossColor

    public init(
        headwear: BossHeadwear,
        neckwear: BossNeckwear,
        outerwear: BossOuterwear,
        suit: BossColor,
        suitShadow: BossColor,
        shirt: BossColor,
        accent: BossColor,
        skin: BossColor,
        hair: BossColor
    ) {
        self.headwear = headwear
        self.neckwear = neckwear
        self.outerwear = outerwear
        self.suit = suit
        self.suitShadow = suitShadow
        self.shirt = shirt
        self.accent = accent
        self.skin = skin
        self.hair = hair
    }
}

/// Thrown-device look for one city.
public struct BossProjectileStyle: Hashable, Sendable {
    public let kind: BossProjectileKind
    public let shell: BossColor
    public let shellShadow: BossColor
    public let screen: BossColor
    public let glyph: BossColor
    /// Optional bundled image (city pack or base `images/`) the core may prefer over the vector build.
    public let assetName: String

    public init(kind: BossProjectileKind, shell: BossColor, shellShadow: BossColor, screen: BossColor, glyph: BossColor, assetName: String) {
        self.kind = kind
        self.shell = shell
        self.shellShadow = shellShadow
        self.screen = screen
        self.glyph = glyph
        self.assetName = assetName
    }
}

/// Landmark, roof prop, and skyline palette for the boss chunk of one city.
public struct BossSceneDressing: Hashable, Sendable {
    public let landmark: BossLandmarkKind
    public let roofProp: BossRoofPropKind
    public let skyline: BossColor
    public let landmarkFill: BossColor
    public let landmarkLight: BossColor
    public let propPrimary: BossColor
    public let propSecondary: BossColor
    /// Width of one deterministic skyline tile, in world points.
    public let skylineTileWidth: Double
    /// Overall boss silhouette scale (1.0 keeps the shared 70x110 footprint).
    public let bossScale: Double

    public init(
        landmark: BossLandmarkKind,
        roofProp: BossRoofPropKind,
        skyline: BossColor,
        landmarkFill: BossColor,
        landmarkLight: BossColor,
        propPrimary: BossColor,
        propSecondary: BossColor,
        skylineTileWidth: Double,
        bossScale: Double = 1.0
    ) {
        self.landmark = landmark
        self.roofProp = roofProp
        self.skyline = skyline
        self.landmarkFill = landmarkFill
        self.landmarkLight = landmarkLight
        self.propPrimary = propPrimary
        self.propSecondary = propSecondary
        self.skylineTileWidth = skylineTileWidth
        self.bossScale = bossScale
    }
}

/// City-owned colours for boss effects; blended with the active theme at draw time.
public struct BossEffectPalette: Hashable, Sendable {
    public let ambient: BossAmbientEffect
    public let telegraph: BossColor
    public let impact: BossColor
    public let trail: BossColor
    public let ambientParticle: BossColor

    public init(ambient: BossAmbientEffect, telegraph: BossColor, impact: BossColor, trail: BossColor, ambientParticle: BossColor) {
        self.ambient = ambient
        self.telegraph = telegraph
        self.impact = impact
        self.trail = trail
        self.ambientParticle = ambientParticle
    }
}

/// Complete deterministic look for the computer-throwing boss in one city.
public struct BossCityStyle: Hashable, Sendable {
    public let city: GameCity
    /// Short boss title, e.g. "The Landlord" (English; localisation is the caller's job).
    public let title: String
    public let outfit: BossOutfit
    public let projectile: BossProjectileStyle
    public let dressing: BossSceneDressing
    public let effects: BossEffectPalette
    /// Seed mixed into every deterministic placement on the boss chunk.
    public let styleSeed: UInt64
    /// Optional bundled image for the boss silhouette (city pack or base `images/`).
    public let bossAssetName: String

    public init(
        city: GameCity,
        title: String,
        outfit: BossOutfit,
        projectile: BossProjectileStyle,
        dressing: BossSceneDressing,
        effects: BossEffectPalette,
        styleSeed: UInt64,
        bossAssetName: String
    ) {
        self.city = city
        self.title = title
        self.outfit = outfit
        self.projectile = projectile
        self.dressing = dressing
        self.effects = effects
        self.styleSeed = styleSeed
        self.bossAssetName = bossAssetName
    }
}

/// Catalog of the nine city boss styles.
public enum BossCityStyles {
    /// Shared skin and hair defaults; cities override where the look demands it.
    private static let skin = BossColor(0xE8B48C)
    private static let skinTan = BossColor(0xC98C62)
    private static let hairDark = BossColor(0x2A2320)
    private static let hairGrey = BossColor(0x8C8C92)

    public static func style(for city: GameCity) -> BossCityStyle {
        switch city {
        case .newYork:
            return BossCityStyle(
                city: city,
                title: "The Landlord",
                outfit: BossOutfit(
                    headwear: .fedora, neckwear: .necktie, outerwear: .overcoat,
                    suit: BossColor(0x2E3440), suitShadow: BossColor(0x1C2029), shirt: BossColor(0xF2F2F0),
                    accent: BossColor(0xF5C542), skin: skin, hair: hairGrey
                ),
                projectile: BossProjectileStyle(
                    kind: .laptop, shell: BossColor(0xB8BCC4), shellShadow: BossColor(0x6E737C),
                    screen: BossColor(0x3FA9F5), glyph: BossColor(0xFFFFFF), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .artDecoSpire, roofProp: .waterTower,
                    skyline: BossColor(0x3A4050), landmarkFill: BossColor(0x5A6272), landmarkLight: BossColor(0xF5A623),
                    propPrimary: BossColor(0x6E4B35), propSecondary: BossColor(0x282B33),
                    skylineTileWidth: 192
                ),
                effects: BossEffectPalette(
                    ambient: .steam, telegraph: BossColor(0xF5A623), impact: BossColor(0xFFD27A),
                    trail: BossColor(0xE8ECF2), ambientParticle: BossColor(0xD8DEE8)
                ),
                styleSeed: 0x4E59_4301,
                bossAssetName: "boss"
            )
        case .losAngeles:
            return BossCityStyle(
                city: city,
                title: "The Producer",
                outfit: BossOutfit(
                    headwear: .baseballCap, neckwear: .openCollar, outerwear: .blazer,
                    suit: BossColor(0xE6D3B3), suitShadow: BossColor(0xB79F7C), shirt: BossColor(0x1F6F8B),
                    accent: BossColor(0xFF7849), skin: skinTan, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .tablet, shell: BossColor(0x2A2D34), shellShadow: BossColor(0x14161B),
                    screen: BossColor(0xFF9F5A), glyph: BossColor(0xFFF3D6), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .hillsideSign, roofProp: .palmTree,
                    skyline: BossColor(0x6B5A6E), landmarkFill: BossColor(0x8A7566), landmarkLight: BossColor(0xFFFFFF),
                    propPrimary: BossColor(0x3E7A45), propSecondary: BossColor(0x7A5230),
                    skylineTileWidth: 224
                ),
                effects: BossEffectPalette(
                    ambient: .dustMotes, telegraph: BossColor(0xFF7849), impact: BossColor(0xFFC08A),
                    trail: BossColor(0xFFE2B8), ambientParticle: BossColor(0xF2D6A2)
                ),
                styleSeed: 0x4C41_5802,
                bossAssetName: "boss"
            )
        case .sanFrancisco:
            return BossCityStyle(
                city: city,
                title: "The Founder",
                outfit: BossOutfit(
                    headwear: .slickBack, neckwear: .openCollar, outerwear: .pufferVest,
                    suit: BossColor(0x3C4A5C), suitShadow: BossColor(0x26323F), shirt: BossColor(0xDDE3EA),
                    accent: BossColor(0x6BB6D9), skin: skin, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .monitor, shell: BossColor(0xD8D2C4), shellShadow: BossColor(0x9A948A),
                    screen: BossColor(0x1E3A5F), glyph: BossColor(0x7FE3FF), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .suspensionBridge, roofProp: .cableCarStop,
                    skyline: BossColor(0x5C6E7E), landmarkFill: BossColor(0xC4432F), landmarkLight: BossColor(0xFFE9B0),
                    propPrimary: BossColor(0x8B3A2E), propSecondary: BossColor(0xE8D9B8),
                    skylineTileWidth: 208
                ),
                effects: BossEffectPalette(
                    ambient: .fogWisps, telegraph: BossColor(0x6BB6D9), impact: BossColor(0xC9EEFF),
                    trail: BossColor(0xE6F4FB), ambientParticle: BossColor(0xF4F8FB)
                ),
                styleSeed: 0x5346_5F03,
                bossAssetName: "boss"
            )
        case .tokyo:
            return BossCityStyle(
                city: city,
                title: "The Bucho",
                outfit: BossOutfit(
                    headwear: .slickBack, neckwear: .lanyard, outerwear: .suitJacket,
                    suit: BossColor(0x222E4A), suitShadow: BossColor(0x161E32), shirt: BossColor(0xEEF2F8),
                    accent: BossColor(0x2E62B2), skin: skin, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .smartphone, shell: BossColor(0x1A1C22), shellShadow: BossColor(0x0B0C10),
                    screen: BossColor(0xFF5C8A), glyph: BossColor(0xFFFFFF), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .latticeTower, roofProp: .vendingMachine,
                    skyline: BossColor(0x2A2440), landmarkFill: BossColor(0xD94A3A), landmarkLight: BossColor(0xFFF1C9),
                    propPrimary: BossColor(0xD8302E), propSecondary: BossColor(0xF6F7F9),
                    skylineTileWidth: 176
                ),
                effects: BossEffectPalette(
                    ambient: .neonSparks, telegraph: BossColor(0xFF5C8A), impact: BossColor(0x00F0FF),
                    trail: BossColor(0xFF9EC4), ambientParticle: BossColor(0x9FF6FF)
                ),
                styleSeed: 0x5459_4F04,
                bossAssetName: "boss"
            )
        case .london:
            return BossCityStyle(
                city: city,
                title: "The Director",
                outfit: BossOutfit(
                    headwear: .bowler, neckwear: .bowTie, outerwear: .trenchCoat,
                    suit: BossColor(0x4A433C), suitShadow: BossColor(0x302B27), shirt: BossColor(0xF4F1EA),
                    accent: BossColor(0x8C2F39), skin: skin, hair: hairGrey
                ),
                projectile: BossProjectileStyle(
                    kind: .keyboard, shell: BossColor(0x3A3D45), shellShadow: BossColor(0x22242A),
                    screen: BossColor(0x5B7B9A), glyph: BossColor(0xE6EAF0), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .clockTower, roofProp: .phoneBox,
                    skyline: BossColor(0x4A5160), landmarkFill: BossColor(0xB8A98A), landmarkLight: BossColor(0xF4E7B8),
                    propPrimary: BossColor(0xB3262E), propSecondary: BossColor(0xF2E6C8),
                    skylineTileWidth: 200
                ),
                effects: BossEffectPalette(
                    ambient: .drizzle, telegraph: BossColor(0x5B7B9A), impact: BossColor(0xB8E4FF),
                    trail: BossColor(0xD6E6F2), ambientParticle: BossColor(0xA8C4DA)
                ),
                styleSeed: 0x4C44_4E05,
                bossAssetName: "boss"
            )
        case .barcelona:
            return BossCityStyle(
                city: city,
                title: "The Patron",
                outfit: BossOutfit(
                    headwear: .sunHat, neckwear: .ascot, outerwear: .shortSleeveShirt,
                    suit: BossColor(0xE9DCC3), suitShadow: BossColor(0xC4B394), shirt: BossColor(0xE9DCC3),
                    accent: BossColor(0x2FD3B2), skin: skinTan, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .calculator, shell: BossColor(0x2E3A45), shellShadow: BossColor(0x1A222A),
                    screen: BossColor(0x9BE8C8), glyph: BossColor(0x1A222A), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .basilicaSpires, roofProp: .mosaicBench,
                    skyline: BossColor(0x7A6A62), landmarkFill: BossColor(0xC9B28E), landmarkLight: BossColor(0xFFE2A0),
                    propPrimary: BossColor(0x2F7FBF), propSecondary: BossColor(0xF2C14E),
                    skylineTileWidth: 216
                ),
                effects: BossEffectPalette(
                    ambient: .mosaicGlints, telegraph: BossColor(0x2FD3B2), impact: BossColor(0xF2C14E),
                    trail: BossColor(0xBDF3E6), ambientParticle: BossColor(0xFFE08A)
                ),
                styleSeed: 0x4243_4E06,
                bossAssetName: "boss"
            )
        case .beijing:
            return BossCityStyle(
                city: city,
                title: "The Zongjian",
                outfit: BossOutfit(
                    headwear: .ushanka, neckwear: .mandarinCollar, outerwear: .changshan,
                    suit: BossColor(0x2B3A55), suitShadow: BossColor(0x1B2537), shirt: BossColor(0x2B3A55),
                    accent: BossColor(0xC83E37), skin: skin, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .abacus, shell: BossColor(0x6B3A22), shellShadow: BossColor(0x3E2114),
                    screen: BossColor(0xC83E37), glyph: BossColor(0xFFD98A), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .drumTower, roofProp: .paperLanternPole,
                    skyline: BossColor(0x4E4A52), landmarkFill: BossColor(0x8E2F2A), landmarkLight: BossColor(0xFFC46B),
                    propPrimary: BossColor(0xC8322B), propSecondary: BossColor(0xF2C14E),
                    skylineTileWidth: 200
                ),
                effects: BossEffectPalette(
                    ambient: .smogHaze, telegraph: BossColor(0xC83E37), impact: BossColor(0xFFC46B),
                    trail: BossColor(0xE8D9C4), ambientParticle: BossColor(0xB8B2A8)
                ),
                styleSeed: 0x424A_5F07,
                bossAssetName: "boss"
            )
        case .shanghai:
            return BossCityStyle(
                city: city,
                title: "The VP",
                outfit: BossOutfit(
                    headwear: .flatCap, neckwear: .scarf, outerwear: .windbreaker,
                    suit: BossColor(0x2C3E50), suitShadow: BossColor(0x1B2733), shirt: BossColor(0xE8ECF0),
                    accent: BossColor(0x00D4FF), skin: skin, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .towerPC, shell: BossColor(0x8A8F98), shellShadow: BossColor(0x555A62),
                    screen: BossColor(0x00D4FF), glyph: BossColor(0x0A1A24), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .pearlTower, roofProp: .neonBillboard,
                    skyline: BossColor(0x2A3A52), landmarkFill: BossColor(0xB04A8C), landmarkLight: BossColor(0xFFD060),
                    propPrimary: BossColor(0x0F2B3D), propSecondary: BossColor(0xFF5FA2),
                    skylineTileWidth: 184
                ),
                effects: BossEffectPalette(
                    ambient: .lanternEmbers, telegraph: BossColor(0x00D4FF), impact: BossColor(0xFF5FA2),
                    trail: BossColor(0xA6F1FF), ambientParticle: BossColor(0xFFB36B)
                ),
                styleSeed: 0x5348_5F08,
                bossAssetName: "boss"
            )
        case .bangkok:
            return BossCityStyle(
                city: city,
                title: "The Boss",
                outfit: BossOutfit(
                    headwear: .headband, neckwear: .flowerLei, outerwear: .shortSleeveShirt,
                    suit: BossColor(0xF2B33D), suitShadow: BossColor(0xC48A22), shirt: BossColor(0xF2B33D),
                    accent: BossColor(0xFF4757), skin: skinTan, hair: hairDark
                ),
                projectile: BossProjectileStyle(
                    kind: .cashRegister, shell: BossColor(0x6E3F22), shellShadow: BossColor(0x452614),
                    screen: BossColor(0xFF4757), glyph: BossColor(0xF6E2B8), assetName: "boss-projectile"
                ),
                dressing: BossSceneDressing(
                    landmark: .templeSpire, roofProp: .tukTuk,
                    skyline: BossColor(0x3C3450), landmarkFill: BossColor(0xD9A441), landmarkLight: BossColor(0xFFF0B8),
                    propPrimary: BossColor(0x2E8B57), propSecondary: BossColor(0xF2C14E),
                    skylineTileWidth: 208
                ),
                effects: BossEffectPalette(
                    ambient: .fireflies, telegraph: BossColor(0xFF4757), impact: BossColor(0xFFD166),
                    trail: BossColor(0xFFE9A8), ambientParticle: BossColor(0xC8FF7A)
                ),
                styleSeed: 0x424B_4B09,
                bossAssetName: "boss"
            )
        }
    }

    /// Every city style in `GameCity.allCases` order.
    public static var all: [BossCityStyle] {
        GameCity.allCases.map { style(for: $0) }
    }

    /// Deterministic seed for one placement on a boss chunk. Mixes the run seed, the chunk
    /// index, the city style seed, and a caller-chosen salt so each dressing element draws
    /// from its own stream without disturbing the level RNG.
    public static func placementSeed(runSeed: UInt64, chunkIndex: Int, city: GameCity, salt: UInt64) -> UInt64 {
        var z = runSeed ^ style(for: city).styleSeed ^ salt
        z &+= UInt64(bitPattern: Int64(chunkIndex)) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension GameCity {
    /// Deterministic visual style for the computer-throwing boss in this city.
    public var bossStyle: BossCityStyle { BossCityStyles.style(for: self) }
}
