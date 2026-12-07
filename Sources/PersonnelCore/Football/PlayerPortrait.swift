import Foundation

/// Version-one appearance. Its private random stream only depends on permanent identity.
/// Keep the draw order and existing part indices stable when adding future art.
public struct PlayerPortrait: Encodable {
    public struct Layer: Encodable {
        public let part: String
        public let sx, sy, dx, dy: Double
        public let clip: String?
    }
    public let colors: [String: String]
    public let layers: [Layer]
    public let ground, field, accent: String
    public let clubID: Int?

    public init(career: UUID, player: Int, affiliation: String, away: Bool = false) {
        func hash(_ string: String) -> UInt64 {
            string.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        }
        var rng = RandomSource(seed: hash("portrait1/\(career.uuidString)/\(player)"))
        // Base, lit plane, shadow plane, deepest shadow, lip.
        let skins = [
            ["F0C7A1","FFDBB8","D2A07F","9E6E5D","B97670"],
            ["E8B48E","FBD0A5","C88D6C","98674F","AC6960"],
            ["D9AB80","F1C69A","BE8968","8B624E","A46C61"],
            ["D09970","E9B38A","AB7453","80533D","9D6054"],
            ["BE875C","DAA779","9D6848","754A35","925A50"],
            ["B77B59","D19874","985E46","694334","8C554C"],
            ["A7704E","C39168","865639","623D2F","844E46"],
            ["965C40","B8805D","78472F","573429","79483F"],
            ["80503C","A67152","633C2C","492D25","70443E"],
            ["714737","93644B","563529","402A24","65413A"],
            ["654132","855A46","503126","39261F","5E3C36"],
            ["54382D","78533F","422C24","31231E","573832"]
        ]
        let hair = [["261F20","443637"],["302727","52403B"],["443028","694D3D"],
                    ["59372A","895D45"],["795742","A47D5D"],["937A58","BB9E73"],["693F2E","9C6245"]]
        let jerseys = [
            ["12332F","245952","B8E495"], ["1C3047","355877","E6B765"], ["412B36","724054","F1BD89"],
            ["242D48","434D76","BBC7F0"], ["2D3430","475A4D","E8C86F"], ["343043","645172","D5B8E2"],
            ["163947","246070","AADBD2"], ["49332D","784B39","F1CF82"], ["25313B","44596A","DDDDD0"],
            ["32273A","634568","EAB08B"], ["26382B","41674E","D7DF96"], ["272F48","3F5C88","F2A880"]
        ]
        let skin = skins[rng.integer(0...11)]
        let hairColors = [0,0,1,1,1,2,2,2,3,3,4,5,6]
        let h = hair[hairColors[rng.integer(0...(hairColors.count - 1))]]
        let iris = ["392B24","4C382F","564335","5F6250","58696E"][rng.integer(0...4)]
        let jaw = "jaw\(rng.integer(0...5))"
        let hairStyle = rng.integer(0...11), beard = rng.integer(0...8)
        let eyes = rng.integer(0...3), brow = rng.integer(0...3), nose = rng.integer(0...3), mouth = rng.integer(0...3)
        let detail = rng.integer(0...7)
        let headX = Double(rng.integer(93...107)) / 100, headY = Double(rng.integer(96...105)) / 100
        let build = Double(rng.integer(87...118)) / 100, eyeY = Double(rng.integer(-2...2))
        let noseX = Double(rng.integer(91...112)) / 100, mouthX = Double(rng.integer(91...110)) / 100
        let kit = jerseys[Int(hash(affiliation) % UInt64(jerseys.count))]
        let club = ClubIdentity.named(affiliation)
        clubID = club?.id
        ground = club?.ground ?? kit[0]; field = club?.field ?? kit[1]; accent = club?.accent ?? kit[2]
        let shirt = away ? club?.away : club?.home
        colors = ["skin":skin[0],"light":skin[1],"shade":skin[2],"deep":skin[3],"lip":skin[4],
                  "hair":h[0],"strand":h[1],"iris":iris,"ink":"252428","white":"F0E6D6",
                  "kit":shirt?.body ?? kit[1],"kitDark":shirt?.shadow ?? kit[0],"trim":shirt?.stripe ?? kit[2],"seam":"9AA99F"]
        var result: [Layer] = []
        func add(_ part: String, _ sx: Double = 1, _ sy: Double = 1, _ y: Double = 0, clipped: Bool = false) {
            result.append(Layer(part: part, sx: sx, sy: sy, dx: 90 * (1 - sx), dy: 132 * (1 - sy) + y, clip: clipped ? jaw : nil))
        }
        func face(_ part: String, _ x: Double = 1, _ y: Double = 0) { add(part,headX*x,headY,y) }
        add("jersey",build)
        if hairStyle == 7 || hairStyle == 10 { face("back\(hairStyle)") }
        add("neck",headX)
        add("collar",build)
        face("ears")
        face(jaw)
        add("planes",headX,headY,clipped:true)
        if beard >= 3 { add("beard\(beard)",headX,headY,clipped:true) }
        face("eyes\(eyes)",1,eyeY)
        face("brow\(brow)",1,eyeY)
        face("nose\(nose)",noseX)
        face("mouth\(mouth)",mouthX)
        if beard == 2 || beard == 4 || beard == 6 || beard == 8 { face("moustache",mouthX) }
        if detail <= 2 { face("detail\(detail)") }
        face("hair\(hairStyle)")
        layers = result
    }
}

public struct PlayerCardFace: Encodable {
    public let name, position, affiliation, edition: String
    public let age: Int
    public let grade, gradeLabel, context, contextLabel: String
    public let portrait: PlayerPortrait

    public init(_ athlete: Athlete, career: UUID, affiliation: String, edition: String,
                grade: String, gradeLabel: String, context: String, contextLabel: String, away: Bool = false) {
        self.init(id: athlete.id, name: athlete.name, position: athlete.position, age: athlete.age, career: career,
                  affiliation: affiliation, edition: edition, grade: grade, gradeLabel: gradeLabel,
                  context: context, contextLabel: contextLabel, away: away)
    }

    private init(id: Int, name: String, position: Position, age: Int, career: UUID, affiliation: String, edition: String,
                 grade: String, gradeLabel: String, context: String, contextLabel: String, away: Bool) {
        self.name = name; self.position = position.rawValue; self.age = age
        self.affiliation = affiliation; self.edition = edition
        self.grade = grade; self.gradeLabel = gradeLabel; self.context = context; self.contextLabel = contextLabel
        portrait = PlayerPortrait(career: career, player: id, affiliation: affiliation, away: away)
    }

    public init?(archived player: GameBook.Player, career: UUID, club: String, entry: any GameBookFixture, away: Bool,
                 regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) {
        guard let age = player.age, let position = player.position else { return nil }
        self.init(id: player.id, name: player.name, position: position, age: age, career: career,
                  affiliation: club, edition: "\(entry.year) game book", grade: String(player.line.snaps),
                  gradeLabel: "Game snaps", context: Career.weekName(entry.week, regularSeasonWeeks: regularSeasonWeeks),
                  contextLabel: "Game", away: away)
    }

    public init(prospect p: Prospect, career: Career, observer: Int, draftYear: Int) {
        let estimate = career.prospectEstimate(for: p, observer: observer)
        self.init(p.athlete, career: career.id, affiliation: p.school, edition: "\(draftYear) draft class",
                  grade: "\(estimate.low)–\(estimate.high)", gradeLabel: "Overall estimate",
                  context: p.projectedRound, contextLabel: "Draft")
    }
}
