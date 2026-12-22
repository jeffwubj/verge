import Foundation

// MARK: - City Cast
//
// Pure, deterministic catalog of the iconic characters that identify each city on the
// rooftops. Seeing one of them should name the city. Every character is a person or an
// animal that belongs to that city, never a building, statue, tree, star, or tower.
// No SpriteKit dependency so the catalog can be
// unit-tested and consumed later by spawning, visuals, and the asset manifest alike.
//
// The computer-throwing boss is a separate encounter (see `BossCityStyle`) and is not
// described here. Daily mode is out of scope for this catalog.

/// The three readable dodges a runner may be asked for. Every cast attack maps to exactly one.
public enum CityDodge: String, CaseIterable, Sendable {
    /// Something is held at standing height across the roof; slide under it.
    case slide
    /// Something sweeps low or blocks the roof; jump over it.
    case jump
    /// Something is about to land on a marked patch of roof; step off the patch.
    case leaveMark
}

/// Where the character reads from: planted on the roof, or a giant looming beside the building.
public enum CityCastStance: String, CaseIterable, Sendable {
    case rooftop
    case giant
    case climbing
}

/// The signature attack a character throws at the runner.
public struct CityCastAttack: Hashable, Sendable {
    /// Stable identifier, e.g. `torchAcrossRoof`.
    public let id: String
    /// One-line English description of the hazard (localisation is the caller's job).
    public let summary: String
    public let dodge: CityDodge
    /// Warning time before the attack lands. Always at least `CityCastRules.minimumTelegraphSeconds`.
    public let telegraphSeconds: Double

    public init(id: String, summary: String, dodge: CityDodge, telegraphSeconds: Double) {
        self.id = id
        self.summary = summary
        self.dodge = dodge
        self.telegraphSeconds = max(telegraphSeconds, CityCastRules.minimumTelegraphSeconds)
    }
}

/// Which of a city's two iconic characters this is.
public enum CityCastBilling: Int, CaseIterable, Sendable, Comparable {
    /// Introduced first, early in the run.
    case lead = 0
    /// Introduced later, once the runner has met the lead and the boss.
    case second = 1

    public static func < (lhs: CityCastBilling, rhs: CityCastBilling) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Distance in meters at which this character may first appear.
    public var introductionMeters: Int {
        switch self {
        case .lead: return CityCastRules.leadIntroductionMeters
        case .second: return CityCastRules.secondIntroductionMeters
        }
    }
}

/// Shared rules for the whole cast.
public enum CityCastRules {
    /// Every attack warns the runner for at least this long.
    public static let minimumTelegraphSeconds: Double = 0.8
    /// The lead character of every city may first appear here, once the first boss is behind the runner.
    public static let leadIntroductionMeters = 1_800
    /// The second character of every city may first appear here.
    public static let secondIntroductionMeters = 2_400
    /// Distance of the existing boss encounter. Kept here only so tests can prove the cast never
    /// claims the boss slot; the boss itself is owned by the boss code.
    public static let bossEncounterMeters = 1_600
    /// How many iconic characters each city fields, not counting the boss.
    public static let charactersPerCity = 2
    /// Shortest run between two characters. Counted in meters so wide roofs and set pieces,
    /// which span many meters per chunk, cannot bunch the cast.
    public static let minimumSpacingMeters = 600
    /// Characters stop this far before a boss roof so the boss approach stays a clean read.
    public static let bossApproachClearance: CGFloat = 600
    /// Clear roof kept after the landing edge before a character's hazard, and past it before the lip.
    public static let landingClearance: CGFloat = 48
    public static let takeoffClearance: CGFloat = 16
    /// Hazard clearance from the roof's other obstacles on an ordinary roof.
    public static let obstacleClearance: CGFloat = 24
    /// Wider obstacle clearance on a set piece roof, where the runner has just landed from the stretch.
    public static let setPieceObstacleClearance: CGFloat = 48
}

/// One iconic character for one city.
public struct CityCastCharacter: Hashable, Sendable, Identifiable {
    /// Stable identifier, unique across the catalog, e.g. `newYork.harborApe`.
    public let id: String
    public let city: GameCity
    public let billing: CityCastBilling
    /// Display title, unique across every city.
    public let title: String
    /// What makes the silhouette read as this city at a glance.
    public let silhouette: String
    public let stance: CityCastStance
    public let attack: CityCastAttack

    public init(
        id: String,
        city: GameCity,
        billing: CityCastBilling,
        title: String,
        silhouette: String,
        stance: CityCastStance,
        attack: CityCastAttack
    ) {
        self.id = id
        self.city = city
        self.billing = billing
        self.title = title
        self.silhouette = silhouette
        self.stance = stance
        self.attack = attack
    }

    public var dodge: CityDodge { attack.dodge }
    public var introductionMeters: Int { billing.introductionMeters }

    /// True once the run has reached this character's introduction distance.
    public func isIntroduced(atMeters meters: Int) -> Bool {
        meters >= introductionMeters
    }
}

/// Catalog of the eighteen iconic city characters and the rules for picking one.
public enum CityCast {
    // MARK: Catalog

    /// The lead and second character for one city, in billing order.
    public static func characters(for city: GameCity) -> [CityCastCharacter] {
        switch city {
        case .newYork:
            return [
                CityCastCharacter(
                    id: "newYork.liberty", city: city, billing: .lead,
                    title: "Lady Liberty",
                    silhouette: "Robed figure with a seven-spike crown, torch raised",
                    stance: .giant,
                    attack: CityCastAttack(
                        id: "torchAcrossRoof", summary: "Torch held across the roof at standing height",
                        dodge: .slide, telegraphSeconds: 0.9
                    )
                ),
                CityCastCharacter(
                    id: "newYork.harborApe", city: city, billing: .second,
                    title: "Harbor Ape",
                    silhouette: "Original giant ape climbing the building side, one arm free",
                    stance: .climbing,
                    attack: CityCastAttack(
                        id: "armSweepLow", summary: "Arm sweep low across the roof",
                        dodge: .jump, telegraphSeconds: 0.9
                    )
                ),
            ]
        case .losAngeles:
            return [
                CityCastCharacter(
                    id: "losAngeles.filmStar", city: city, billing: .lead,
                    title: "Film Premiere Star",
                    silhouette: "Star in dark sunglasses, wide-brim hat and long gown, camera flash in hand, no real person's face",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "cameraFlashPatch", summary: "Camera flash burst lights a patch of roof",
                        dodge: .leaveMark, telegraphSeconds: 1.0
                    )
                ),
                CityCastCharacter(
                    id: "losAngeles.coyote", city: city, billing: .second,
                    title: "Hollywood Hills Coyote",
                    silhouette: "Lean coyote with pointed ears, narrow muzzle and a bushy tail held low",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "coyotePounceLow", summary: "Coyote pounces low across the roof",
                        dodge: .jump, telegraphSeconds: 0.9
                    )
                ),
            ]
        case .sanFrancisco:
            return [
                CityCastCharacter(
                    id: "sanFrancisco.pierSeaLion", city: city, billing: .lead,
                    title: "Pier 39 Sea Lion",
                    silhouette: "Sea lion propped on its flippers, whiskered muzzle",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "seaLionRears", summary: "Sea lion rears up and blocks the roof",
                        dodge: .jump, telegraphSeconds: 0.85
                    )
                ),
                CityCastCharacter(
                    id: "sanFrancisco.gripman", city: city, billing: .second,
                    title: "Cable Car Gripman",
                    silhouette: "Gripman in a flat cap and waistcoat, both hands on the tall grip lever",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "gripLeverAtStandingHeight", summary: "Grip lever swung out at standing height",
                        dodge: .slide, telegraphSeconds: 0.9
                    )
                ),
            ]
        case .tokyo:
            return [
                CityCastCharacter(
                    id: "tokyo.panelHero", city: city, billing: .lead,
                    title: "Panel Hero",
                    silhouette: "Original manga hero: tall, large hair silhouette, long coat, comic panel behind",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "speedLineAcrossRoof", summary: "Wide speed-line drawn across the roof at standing height",
                        dodge: .slide, telegraphSeconds: 0.85
                    )
                ),
                CityCastCharacter(
                    id: "tokyo.panelRival", city: city, billing: .second,
                    title: "Panel Rival",
                    silhouette: "Original manga rival: broad shoulders, hair spreading outward, clearly unlike the hero",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "speechBalloonDrop", summary: "Huge speech balloon lands on a marked patch",
                        dodge: .leaveMark, telegraphSeconds: 1.0
                    )
                ),
            ]
        case .london:
            return [
                CityCastCharacter(
                    id: "london.royalGuard", city: city, billing: .lead,
                    title: "Royal Guard",
                    silhouette: "Tall bearskin hat and red coat",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "staffAtStandingHeight", summary: "Long staff held at standing height",
                        dodge: .slide, telegraphSeconds: 0.9
                    )
                ),
                CityCastCharacter(
                    id: "london.ravenKeeper", city: city, billing: .second,
                    title: "Tower Raven Keeper",
                    silhouette: "Yeoman Warder in a dark red tunic and Tudor bonnet, a black raven on the forearm",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "ravenSweepLow", summary: "Raven flies low across the roof",
                        dodge: .jump, telegraphSeconds: 0.95
                    )
                ),
            ]
        case .barcelona:
            return [
                CityCastCharacter(
                    id: "barcelona.mosaicDragon", city: city, billing: .lead,
                    title: "Park Guell Mosaic Dragon",
                    silhouette: "Trencadis mosaic dragon, tiled in bright broken colour",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "tailSweepLow", summary: "Tail sweep low across the roof",
                        dodge: .jump, telegraphSeconds: 0.9
                    )
                ),
                CityCastCharacter(
                    id: "barcelona.casteller", city: city, billing: .second,
                    title: "Casteller Tower",
                    silhouette: "Human tower in red shirts, white trousers and black waist sashes, a small child at the top",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "sashDrop", summary: "Black sash dropped from the top of the tower onto a marked patch",
                        dodge: .leaveMark, telegraphSeconds: 1.05
                    )
                ),
            ]
        case .beijing:
            return [
                CityCastCharacter(
                    id: "beijing.giantPanda", city: city, billing: .lead,
                    title: "Giant Panda",
                    silhouette: "Round panda with black eye patches and ears",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "pandaSits", summary: "Panda sits down and blocks the roof",
                        dodge: .jump, telegraphSeconds: 0.85
                    )
                ),
                CityCastCharacter(
                    id: "beijing.hutongLocal", city: city, billing: .second,
                    title: "Hutong Local",
                    silhouette: "Hutong neighbour in a padded cotton jacket and flat cap, shoulder pole with two baskets",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "shoulderPoleAtStandingHeight", summary: "Shoulder pole swung out at standing height",
                        dodge: .slide, telegraphSeconds: 0.95
                    )
                ),
            ]
        case .shanghai:
            return [
                CityCastCharacter(
                    id: "shanghai.bundQipao", city: city, billing: .lead,
                    title: "Bund Qipao Lady",
                    silhouette: "Woman in a qipao with the Bund and pearl-tower outline behind her",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "fanAtStandingHeight", summary: "Open fan held at standing height",
                        dodge: .slide, telegraphSeconds: 0.9
                    )
                ),
                CityCastCharacter(
                    id: "shanghai.dockWorker", city: city, billing: .second,
                    title: "Huangpu Dock Worker",
                    silhouette: "Dock worker in a blue work jacket, flat cap and gloves, cargo crate on the shoulder",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "crateDrop", summary: "Cargo crate dropped onto a marked patch",
                        dodge: .leaveMark, telegraphSeconds: 1.0
                    )
                ),
            ]
        case .bangkok:
            return [
                CityCastCharacter(
                    id: "bangkok.elephant", city: city, billing: .lead,
                    title: "Bangkok Elephant",
                    silhouette: "Elephant with a raised trunk and wide ears",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "trunkSweepLow", summary: "Trunk sweep low across the roof",
                        dodge: .jump, telegraphSeconds: 0.9
                    )
                ),
                CityCastCharacter(
                    id: "bangkok.tukTukDriver", city: city, billing: .second,
                    title: "Tuk-Tuk Driver",
                    silhouette: "Driver in a bright shirt and cap holding the tuk-tuk's striped canopy frame",
                    stance: .rooftop,
                    attack: CityCastAttack(
                        id: "canopyFrameAtStandingHeight", summary: "Canopy frame swung out at standing height",
                        dodge: .slide, telegraphSeconds: 1.0
                    )
                ),
            ]
        }
    }

    /// Every character in every city, in `GameCity.allCases` order and billing order.
    public static var all: [CityCastCharacter] {
        GameCity.allCases.flatMap { characters(for: $0) }
    }

    /// Looks a character up by its stable identifier.
    public static func character(id: String) -> CityCastCharacter? {
        all.first { $0.id == id }
    }

    /// Characters of `city` whose introduction distance the run has reached.
    public static func available(in city: GameCity, atMeters meters: Int) -> [CityCastCharacter] {
        characters(for: city).filter { $0.isIntroduced(atMeters: meters) }
    }

    // MARK: Selection

    /// Picks the next character for a city deterministically.
    ///
    /// - Parameters:
    ///   - city: City being run.
    ///   - distanceMeters: Run distance; decides which characters have been introduced.
    ///   - previous: The character shown last, if any. Never repeated while another is available.
    ///   - seed: Run seed. The same inputs always give the same answer.
    /// - Returns: The chosen character, or `nil` before the lead character is introduced.
    public static func select(
        city: GameCity,
        distanceMeters: Int,
        previous: CityCastCharacter?,
        seed: UInt64
    ) -> CityCastCharacter? {
        let pool = available(in: city, atMeters: distanceMeters)
        guard !pool.isEmpty else { return nil }

        // Drop the previous character when an alternative exists; otherwise the only choice stands.
        var candidates = pool
        if let previous, pool.count > 1 {
            candidates = pool.filter { $0.id != previous.id }
        }
        guard candidates.count > 1 else { return candidates[0] }

        let draw = selectionSeed(city: city, distanceMeters: distanceMeters, previous: previous, seed: seed)
        return candidates[Int(draw % UInt64(candidates.count))]
    }

    /// Mixed seed behind `select`. Exposed so tests can check stability without depending on draw order.
    public static func selectionSeed(
        city: GameCity,
        distanceMeters: Int,
        previous: CityCastCharacter?,
        seed: UInt64
    ) -> UInt64 {
        var z = seed ^ citySalt(for: city)
        z ^= UInt64(bitPattern: Int64(distanceMeters)) &* 0x9E37_79B9_7F4A_7C15
        if let previous {
            for byte in previous.id.utf8 {
                z ^= UInt64(byte)
                z &*= 0x0000_0100_0000_01B3
            }
        }
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Stable per-city salt so two cities with the same seed and distance do not share a draw.
    private static func citySalt(for city: GameCity) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325 ^ 0x4341_5354_0000_0000
        for byte in city.rawValue.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return hash
    }
}

extension GameCity {
    /// The two iconic characters of this city, lead first. The boss is not included.
    public var cast: [CityCastCharacter] { CityCast.characters(for: self) }
}
