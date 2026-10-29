import SwiftUI

extension Color {
    /// `Color(hex: 0xFFC857)`, sRGB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Every colour a scene uses, by role. One palette per time of day; the art never names a
/// colour directly, so a time of day is a palette swap, never a redraw.
///
/// Night is authored as a luminance ramp first (design brief §2a): StandBy's red night mode
/// throws hue away and keeps only luminance, so each step is chosen for its grey value and
/// then given a warm "ember" hue for the full-colour render. See docs/decisions/art.md.
struct ScenePalette {
    // Sky (the only fill gradient besides the beam). Top → horizon.
    var sky: [Color]
    var stars: Color?
    var sun: Color?
    var sunHalo: Color?

    // Sea, top (far) → bottom (near).
    var sea: [Color]
    var seaCrest: Color
    var farHeadland: Color

    // Land.
    var cliff: Color
    var cliffLedge: Color
    var grass: Color
    var rock: Color

    // Lighthouse.
    var tower: Color
    var towerShade: Color
    var stripe: Color
    var ironwork: Color
    var glass: Color

    // Light (lamp gold is reserved for these).
    var lampCore: Color
    var lampGlow: Color
    /// A lamp burning low: amber, clearly below `lampCore` and well above the lantern's ironwork,
    /// in colour and in StandBy's red mode (checked by NightContrastAudit).
    var lampLow: Color { Color(hex: 0xFFC27A) }
    /// The warmer, weaker light a low lamp throws.
    var lampLowGlow: Color { Color(hex: 0xF29A4A) }
    var window: Color
    var windowLit: Bool
    var beacon: Color

    // Built things.
    var wall: Color
    var wallShade: Color
    var blueWall: Color
    var roofTerracotta: Color
    var roofOchre: Color
    var roofSlate: Color
    var door: Color
    var timber: Color
    var stone: Color
    var garden: Color

    // Ships.
    var hull: Color
    var hullRed: Color
    var sail: Color
    var sailShade: Color

    // Figures and flourishes.
    var coat: Color
    var skin: Color
    var bunting: [Color]

    // Type drawn into the scene (clock, caption).
    var ink: Color
    var inkSoft: Color

    var isNight: Bool
}

extension ScenePalette {
    // MARK: Night — the ember ramp
    //
    // Grey value (Rec.709 luma of the sRGB value) is what survives StandBy night mode, so the
    // steps are chosen by grey value; contrast below is measured *after* the red filter.
    //   E0 #000000  sky                   grey   0
    //   E2 #62464F  cliff (darkest mass)  grey  77   red 1.36:1 vs sky
    //   E3 #8A6C7A  sea                   grey 115   red 1.33:1 vs cliff, 1.80:1 vs sky
    //   E4 #E8A08A  tower                 grey 179   red 1.62:1 vs sea, 2.15:1 vs cliff
    //   E5 #FFE2D4  caption               grey 231   red 4.6:1
    //   E6 #FFEBDF  clock                 grey 238   red 4.85:1
    //   lamp core #FFF6E2 is the single brightest thing; lamp gold #FFC857 is the lantern's light
    //   (and tonight's ship's running light). The town's lights sit lower, so thirty panes never
    //   outshine the one lamp: window #CE9A5A grey 160 (red 1.33:1 vs walls), beacon #6FA868 grey 151.
    static let night = ScenePalette(
        sky: [Color(hex: 0x000000), Color(hex: 0x000000), Color(hex: 0x1C080C)],
        stars: Color(hex: 0xE8D4C8),
        sun: nil, sunHalo: nil,
        sea: [Color(hex: 0x9C7E8A), Color(hex: 0x8A6C7A), Color(hex: 0x8A6C7A)],
        seaCrest: Color(hex: 0xB8949E),
        farHeadland: Color(hex: 0x4A2632),
        cliff: Color(hex: 0x62464F),
        cliffLedge: Color(hex: 0x523A44),
        grass: Color(hex: 0x62464F),
        rock: Color(hex: 0x5A3442),
        tower: Color(hex: 0xE8A08A),
        towerShade: Color(hex: 0xCC8878),
        stripe: Color(hex: 0xBC6E5C),
        ironwork: Color(hex: 0xA0606A),
        glass: Color(hex: 0xFFC857),
        lampCore: Color(hex: 0xFFF6E2),
        lampGlow: Color(hex: 0xFFC857),
        window: Color(hex: 0xCE9A5A),
        windowLit: true,
        beacon: Color(hex: 0x6FA868),
        wall: Color(hex: 0xB07070),
        wallShade: Color(hex: 0x965C64),
        blueWall: Color(hex: 0xB07070),
        roofTerracotta: Color(hex: 0x8A5260),
        roofOchre: Color(hex: 0x8A5260),
        roofSlate: Color(hex: 0x8A5260),
        door: Color(hex: 0x5A3442),
        timber: Color(hex: 0x8A5260),
        stone: Color(hex: 0x9A6470),
        garden: Color(hex: 0x8A5260),
        hull: Color(hex: 0x4A2834),
        hullRed: Color(hex: 0x4A2834),
        sail: Color(hex: 0xD8A090),
        sailShade: Color(hex: 0xBC8478),
        coat: Color(hex: 0x5A3442),
        skin: Color(hex: 0xD8A090),
        bunting: [Color(hex: 0xA0606A)],
        ink: Color(hex: 0xFFEBDF),
        inkSoft: Color(hex: 0xFFE2D4),
        isNight: true
    )

    // MARK: Sunrise — design brief §2b
    static let sunrise = ScenePalette(
        sky: [Color(hex: 0x8C6A86), Color(hex: 0xD98B93), Color(hex: 0xF7A07E), Color(hex: 0xFFC58F), Color(hex: 0xFFE29A)],
        stars: nil,
        sun: Color(hex: 0xFFF3C4), sunHalo: Color(hex: 0xFFD36E),
        sea: [Color(hex: 0xF2A98A), Color(hex: 0xC9786F), Color(hex: 0x8A5568)],
        seaCrest: Color(hex: 0xFFD9B0),
        farHeadland: Color(hex: 0xC98A8E),
        cliff: Color(hex: 0x5A3B4A),
        cliffLedge: Color(hex: 0x4A2F3E),
        grass: Color(hex: 0x6E5A50),
        rock: Color(hex: 0x46303C),
        tower: Color(hex: 0xFFF1DE),
        towerShade: Color(hex: 0xE8C4B4),
        stripe: Color(hex: 0xD9574A),
        ironwork: Color(hex: 0x3F2630),
        glass: Color(hex: 0xFFE6A8),
        lampCore: Color(hex: 0xFFF6E2),
        lampGlow: Color(hex: 0xFFC857),
        window: Color(hex: 0x7A5866),
        windowLit: false,
        beacon: Color(hex: 0x8FA98B),
        wall: Color(hex: 0xFFE8D2),
        wallShade: Color(hex: 0xE6C2B0),
        blueWall: Color(hex: 0x9DB3C8),
        roofTerracotta: Color(hex: 0xC8553D),
        roofOchre: Color(hex: 0xE0A458),
        roofSlate: Color(hex: 0x7A5866),
        door: Color(hex: 0xC8403A),
        timber: Color(hex: 0xB07A4F),
        stone: Color(hex: 0x9A7480),
        garden: Color(hex: 0x8FA98B),
        hull: Color(hex: 0x7A3E3A),
        hullRed: Color(hex: 0xC8553D),
        sail: Color(hex: 0xFFF1DE),
        sailShade: Color(hex: 0xF0CDBA),
        coat: Color(hex: 0x3F2630),
        skin: Color(hex: 0xF6C9A8),
        bunting: [Color(hex: 0xD9574A), Color(hex: 0xFFF1DE), Color(hex: 0xE0A458), Color(hex: 0x8FA98B)],
        ink: Color(hex: 0x3F2630),
        inkSoft: Color(hex: 0x5A3B4A),
        isNight: false
    )

    // MARK: Day — warm and calm (a hazy summer afternoon, sea-glass sea)
    static let day = ScenePalette(
        sky: [Color(hex: 0xA9CFD3), Color(hex: 0xCFE2D9), Color(hex: 0xF5EBD4)],
        stars: nil,
        sun: nil, sunHalo: nil,
        sea: [Color(hex: 0x9CC4BE), Color(hex: 0x76A7A6), Color(hex: 0x5D8C92)],
        seaCrest: Color(hex: 0xE6F0E4),
        farHeadland: Color(hex: 0xB4CBC4),
        cliff: Color(hex: 0xA47C66),
        cliffLedge: Color(hex: 0x8C6654),
        grass: Color(hex: 0x8FA98B),
        rock: Color(hex: 0x8A6E5E),
        tower: Color(hex: 0xFFF6EA),
        towerShade: Color(hex: 0xEAD9C8),
        stripe: Color(hex: 0xD9574A),
        ironwork: Color(hex: 0x3F2630),
        glass: Color(hex: 0xD8E8E4),
        lampCore: Color(hex: 0xFFF6E2),
        lampGlow: Color(hex: 0xFFC857),
        window: Color(hex: 0x5E7680),
        windowLit: false,
        beacon: Color(hex: 0x6E9A6A),
        wall: Color(hex: 0xFFF1DE),
        wallShade: Color(hex: 0xE8D6C2),
        blueWall: Color(hex: 0x8EAAC6),
        roofTerracotta: Color(hex: 0xC8553D),
        roofOchre: Color(hex: 0xE0A458),
        roofSlate: Color(hex: 0x6F7F86),
        door: Color(hex: 0xC8403A),
        timber: Color(hex: 0xB07A4F),
        stone: Color(hex: 0xA8968A),
        garden: Color(hex: 0x8FA98B),
        hull: Color(hex: 0x7A3E3A),
        hullRed: Color(hex: 0xC8553D),
        sail: Color(hex: 0xFFF6EA),
        sailShade: Color(hex: 0xE8DCCB),
        coat: Color(hex: 0x3F2630),
        skin: Color(hex: 0xF6C9A8),
        bunting: [Color(hex: 0xD9574A), Color(hex: 0xFFF1DE), Color(hex: 0xE0A458), Color(hex: 0x8EAAC6)],
        ink: Color(hex: 0x3F2630),
        inkSoft: Color(hex: 0x5A4A50),
        isNight: false
    )

    // MARK: Dusk — the hour the lamp is lit (plum sky, last apricot light)
    static let dusk = ScenePalette(
        sky: [Color(hex: 0x2E2546), Color(hex: 0x6A4A6C), Color(hex: 0xC2717A), Color(hex: 0xF2A27C)],
        stars: Color(hex: 0xF6DCCB),
        sun: nil, sunHalo: nil,
        sea: [Color(hex: 0xB57478), Color(hex: 0x7A5272), Color(hex: 0x4C3858)],
        seaCrest: Color(hex: 0xF0B08E),
        farHeadland: Color(hex: 0x8A5A74),
        cliff: Color(hex: 0x3E2C46),
        cliffLedge: Color(hex: 0x33243C),
        grass: Color(hex: 0x4A3650),
        rock: Color(hex: 0x2E2238),
        tower: Color(hex: 0xE9CFC6),
        towerShade: Color(hex: 0xBFA0A6),
        stripe: Color(hex: 0xB5564F),
        ironwork: Color(hex: 0x2A1E30),
        glass: Color(hex: 0x6E5E80),
        lampCore: Color(hex: 0xFFF6E2),
        lampGlow: Color(hex: 0xFFC857),
        window: Color(hex: 0xFFC857),
        windowLit: true,
        beacon: Color(hex: 0xB8EBA8),
        wall: Color(hex: 0x9C7E8E),
        wallShade: Color(hex: 0x7E6274),
        blueWall: Color(hex: 0x6E7898),
        roofTerracotta: Color(hex: 0x8A4A52),
        roofOchre: Color(hex: 0x9A6A5E),
        roofSlate: Color(hex: 0x4E3C56),
        door: Color(hex: 0x8A3C46),
        timber: Color(hex: 0x6E4A50),
        stone: Color(hex: 0x6A5266),
        garden: Color(hex: 0x5E5E62),
        hull: Color(hex: 0x3A2838),
        hullRed: Color(hex: 0x7A3A44),
        sail: Color(hex: 0xE9CFC6),
        sailShade: Color(hex: 0xBFA0A6),
        coat: Color(hex: 0x2A1E30),
        skin: Color(hex: 0xD9A894),
        bunting: [Color(hex: 0xB5564F), Color(hex: 0xE9CFC6), Color(hex: 0x9A6A5E)],
        ink: Color(hex: 0xFFF1DE),
        inkSoft: Color(hex: 0xF2D6C8),
        isNight: false
    )

    // MARK: Dawn — before sunrise (diorama): the night thinning, lamp still burning
    static let dawn = ScenePalette(
        sky: [Color(hex: 0x34365C), Color(hex: 0x76638A), Color(hex: 0xD09498), Color(hex: 0xF8C8A2)],
        stars: Color(hex: 0xF6DCCB),
        sun: nil, sunHalo: nil,
        sea: [Color(hex: 0xDCA8A2), Color(hex: 0x9A7290), Color(hex: 0x5E4C70)],
        seaCrest: Color(hex: 0xF6C2A0),
        farHeadland: Color(hex: 0x9A6E86),
        cliff: Color(hex: 0x4A3450),
        cliffLedge: Color(hex: 0x3C2A44),
        grass: Color(hex: 0x56405A),
        rock: Color(hex: 0x382A42),
        tower: Color(hex: 0xEFD8CE),
        towerShade: Color(hex: 0xC8A8AE),
        stripe: Color(hex: 0xC05E54),
        ironwork: Color(hex: 0x2E2234),
        glass: Color(hex: 0x86789A),
        lampCore: Color(hex: 0xFFF6E2),
        lampGlow: Color(hex: 0xFFC857),
        window: Color(hex: 0xFFC857),
        windowLit: true,
        beacon: Color(hex: 0xB8EBA8),
        wall: Color(hex: 0xA88A98),
        wallShade: Color(hex: 0x8A6E80),
        blueWall: Color(hex: 0x7684A2),
        roofTerracotta: Color(hex: 0x965058),
        roofOchre: Color(hex: 0xA87664),
        roofSlate: Color(hex: 0x56445E),
        door: Color(hex: 0x964450),
        timber: Color(hex: 0x7A5458),
        stone: Color(hex: 0x76607A),
        garden: Color(hex: 0x6A6A6E),
        hull: Color(hex: 0x42303E),
        hullRed: Color(hex: 0x86404A),
        sail: Color(hex: 0xEFD8CE),
        sailShade: Color(hex: 0xC8A8AE),
        coat: Color(hex: 0x2E2234),
        skin: Color(hex: 0xE0B09C),
        bunting: [Color(hex: 0xC05E54), Color(hex: 0xEFD8CE), Color(hex: 0xA87664)],
        ink: Color(hex: 0xFFF1DE),
        inkSoft: Color(hex: 0xF2D6C8),
        isNight: false
    )

    static func diorama(_ sky: SkyTime) -> ScenePalette {
        switch sky {
        case .day: .day
        case .dusk: .dusk
        case .night: .night
        case .dawn: .dawn
        }
    }
}
