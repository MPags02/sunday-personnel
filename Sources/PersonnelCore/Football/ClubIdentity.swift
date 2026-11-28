import Foundation

public struct ClubUniform: Encodable, Equatable {
    public let body, shadow, stripe: String
    public var colors: [String: String] { ["kit": body, "kitDark": shadow, "trim": stripe] }
}

public struct ClubIdentity: Encodable, Equatable {
    public let id: Int
    public let ground, field, accent, colorNames: String
    public let home, away: ClubUniform

    private init(id: Int, ground: String, body: String, accent: String, colorNames: String) {
        self.id = id
        self.colorNames = colorNames
        self.ground = ground
        self.accent = accent
        field = Self.blend(ground, body, percent: 34)
        home = ClubUniform(body: body, shadow: ground, stripe: accent)
        let road = Self.blend("F5F3EB", accent, percent: 12)
        away = ClubUniform(body: road, shadow: Self.blend(road, ground, percent: 30), stripe: body)
    }

    private static func blend(_ a: String, _ b: String, percent: Int) -> String {
        let first = Int(a, radix: 16)!, second = Int(b, radix: 16)!
        return [16, 8, 0].map { shift in
            let x = (first >> shift) & 255, y = (second >> shift) & 255
            return String(format: "%02X", (x * (100 - percent) + y * percent + 50) / 100)
        }.joined()
    }

    // The crest atlas follows the same permanent club IDs as schedules and saved careers.
    public static let all: [ClubIdentity] = [
        ("152C42","254E73","BCE3EA","Lake blue and ice"), // Lake City Herons
        ("361E2A","852C42","D4DCE5","Burgundy and silver"), // Iron Harbor Riveters
        ("102F29","256048","EDAA73","Evergreen and copper"), // Cedar Falls Elk
        ("1C2647","414E82","A7CEEE","Indigo and sky"), // Fox River Pilots
        ("122C3F","194865","F4A89B","Marine blue and coral"), // Atlantic Reach Sailors
        ("103035","166269","FFD16F","Petrol and amber"), // Port Union Beacons
        ("352820","B64D1B","F5CEAA","Rust and sand"), // Eastgate Foxes
        ("1C3339","17747F","B5DFD6","Granite and aqua"), // Granite Coast Breakers
        ("37283A","684767","CEE0B9","Plum and sage"), // Bayou Port Egrets
        ("163A29","226746","F6D16D","Emerald and gold"), // Cypress City Kings
        ("182C4B","245C91","FFC0A1","Cobalt and coral"), // Gulf Landing Skippers
        ("382333","733E5B","F3C8D1","Mulberry and rose"), // Magnolia Forge
        ("402126","8B3431","EACB9A","Oxblood and sandstone"), // Red Mesa Bighorns
        ("2D2445","664F83","DFDBF2","Violet and silver"), // Silver Basin Comets
        ("33243C","88531D","FFD76A","Aubergine and saffron"), // Sun Valley Kestrels
        ("1D243E","354775","F5C767","Midnight and ochre"), // High Desert Owls
        ("102938","173F50","93DED1","Ink navy and mint"), // North Sound Orcas
        ("12372E","275D50","AFCDDC","Forest teal and blue-grey"), // Rain City Cedars
        ("38212A","702D40","DBE9F3","Claret and ice"), // Cascade Ridge Stags
        ("15332E","246551","95DFD4","Pine and turquoise"), // Columbia Narrows
        ("34251C","785033","F5C67C","Umber and ochre"), // Prairie City Bison
        ("123128","235240","FFA166","Bottle green and copper"), // Flint Hills Copperheads
        ("24282C","434D54","FF7465","Gunmetal and scarlet"), // Big Bend Rooks
        ("202E3A","44647A","FFBE4C","Steel blue and molten gold"), // Mill Creek Foundry
        ("18304D","315B90","FFDC72","Cobalt and yellow"), // Blue Ridge Lanterns
        ("133237","225760","FFAD79","Dark petrol and copper"), // Piedmont Copperwings
        ("172B3B","294A66","B7E1CE","Ocean indigo and seafoam"), // Tidewater Ospreys
        ("352538","70405B","C6E5A9","Berry and laurel"), // Laurel City Swifts
        ("3B251F","894529","FFCA64","Auburn and marigold"), // Golden Gate Seals
        ("112C47","1B5894","9BE9EB","Ocean blue and cyan"), // Pacific Point Terns
        ("3E2425","77362F","F1DABC","Redwood and cream"), // Redwood City Lynx
        ("123239","215C63","FFCCA8","Deep teal and peach")  // Channel Bay Otters
    ].enumerated().map { ClubIdentity(id: $0.offset, ground: $0.element.0, body: $0.element.1, accent: $0.element.2, colorNames: $0.element.3) }

    private static let byName = Dictionary(uniqueKeysWithValues: zip(Career.names, all))
    public static func named(_ affiliation: String) -> ClubIdentity? { byName[affiliation] }
}
