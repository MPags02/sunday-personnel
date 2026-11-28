import Foundation

public enum RosterFactory {
    private static let given = [
        "Eli", "Devon", "Micah", "Jordan", "Rafael", "Nico", "Avery", "Amari", "Silas", "Calvin",
        "Desmond", "Cole", "Mateo", "Nolan", "Tomas", "Ronan", "Isaiah", "Marcel", "Anton", "Felix",
        "Adrian", "Wes", "Ellis", "Troy", "Cyrus", "Jalen", "Darius", "Jonah", "Dante", "Heath",
        "Owen", "Cedric", "Leon", "Terrence", "Kai", "Simon", "Noel", "Rory", "Seth", "Theo"
    ]
    private static let family = [
        "Mercer", "Bellamy", "Adeyemi", "Serrano", "Reed", "Pierce", "Holt", "Vega", "Park", "Finch",
        "Owusu", "Soto", "Clay", "Navarro", "Dunham", "Brooks", "Frost", "Sawyer", "Cross", "Rhodes",
        "Okafor", "Rollins", "Hayes", "Wilder", "Quinn", "Nash", "Caldwell", "Alvarez", "Irving", "Wynn",
        "Malone", "Okoro", "Harlan", "Stokes", "Garza", "Liu", "Walden", "Tanner", "Bryant", "Price"
    ]

    public static func name(using random: inout RandomSource) -> String {
        given[random.integer(given.indices.first!...given.indices.last!)] + " " +
            family[random.integer(family.indices.first!...family.indices.last!)]
    }

    public static func athlete(id: Int, position: Position, age: Int, level: Double, random: inout RandomSource) -> Athlete {
        let name = name(using: &random)
        func rating(_ draw: Double, offset: Double = 0) -> Double {
            min(99, max(30, (level + (draw - 0.5) * 32 + offset).rounded()))
        }
        let speedOffset: Double = [.ot, .og, .c, .dt].contains(position) ? -15 : 0
        let skills = Skills(power: rating(random.unit()), speed: rating(random.unit(), offset: speedOffset),
                            technique: rating(random.unit()), awareness: rating(random.unit()),
                            hands: rating(random.unit()), stamina: rating(random.unit()))
        let style = Tendencies(vertical: random.unit(), risk: random.unit(), patience: random.unit())
        return Athlete(id: id, name: name, position: position, age: age, skills: skills, style: style)
    }

    public static func club(id: Int, name: String, firstPlayerID: Int, random: inout RandomSource) -> GameClub {
        var players: [Athlete] = []
        for position in Position.allCases {
            let strength = Double(random.integer(60...87))
            var group: [Athlete] = []
            for rank in 0..<position.rosterSize {
                let age = random.integer(21...34)
                let level = strength - Double(rank * 3) + Double(random.integer(-8...8))
                group.append(athlete(id: firstPlayerID + players.count + rank, position: position,
                                     age: age, level: level, random: &random))
            }
            players.append(contentsOf: group.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade })
        }
        let plan = StaffPlan(offense: Attack.allCases[random.integer(0...(Attack.allCases.count - 1))],
                             defense: Coverage.allCases[random.integer(0...(Coverage.allCases.count - 1))],
                             aggression: random.unit())
        return GameClub(id: id, name: name, players: players, plan: plan)
    }
}
