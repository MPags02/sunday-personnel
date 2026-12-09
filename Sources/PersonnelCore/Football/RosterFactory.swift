import Foundation

public enum RosterFactory {
    private static let given = [
        "Eli", "Devon", "Micah", "Jordan", "Rafael", "Nico", "Avery", "Amari", "Silas", "Calvin",
        "Desmond", "Cole", "Mateo", "Nolan", "Tomas", "Ronan", "Isaiah", "Marcel", "Anton", "Felix",
        "Adrian", "Wes", "Ellis", "Troy", "Cyrus", "Jalen", "Darius", "Jonah", "Dante", "Heath",
        "Owen", "Cedric", "Leon", "Terrence", "Kai", "Simon", "Noel", "Rory", "Seth", "Theo",
        "Aaron", "Abel", "Abraham", "Adam", "Ahmad", "Aidan", "Alec", "Alexander", "Alonzo", "Amir",
        "André", "Andrés", "Anthony", "Arjun", "Arthur", "Asa", "Asher", "Austin", "Axel", "Barrett",
        "Beau", "Bennett", "Benjamin", "Blake", "Bradley", "Brandon", "Brennan", "Brett", "Brian", "Bryce",
        "Cameron", "Carlos", "Carson", "Carter", "Casey", "Cecil", "Charles", "Chase", "Chris", "Christian",
        "Clayton", "Clifton", "Cody", "Colby", "Connor", "Corey", "Curtis", "Dallas", "Damian", "Damon",
        "Daniel", "Darnell", "David", "DeAndre", "Devin", "Diego", "Dominic", "Donovan", "Dorian", "Drew",
        "Easton", "Edgar", "Edwin", "Elijah", "Emerson", "Emilio", "Emmanuel", "Eric", "Esteban", "Ethan",
        "Everett", "Ezra", "Fernando", "Finn", "Francisco", "Franklin", "Gabriel", "Garrett", "Gavin", "George",
        "Gideon", "Grant", "Gregory", "Griffin", "Harold", "Hassan", "Hayden", "Henry", "Hugo", "Hunter",
        "Ian", "Isaac", "Jabari", "Jack", "Jackson", "Jacob", "Jamal", "James", "Jared", "Jason",
        "Jay", "Jeremiah", "Jeremy", "Jesse", "Joel", "Jonathan", "José", "Joshua", "Julián", "Julian",
        "Justin", "Kareem", "Keane", "Keith", "Kelvin", "Kendall", "Kenneth", "Kofi", "Kurt", "Kwame",
        "Lance", "Landon", "Laurence", "Leandro", "Leo", "Levi", "Liam", "Lincoln", "Logan", "Lorenzo",
        "Louis", "Luca", "Luis", "Malachi", "Malcolm", "Malik", "Manuel", "Marcus", "Mario", "Mason",
        "Matthew", "Maxwell", "Miles", "Mitchell", "Mohamed", "Morgan", "Nathan", "Nelson", "Noah", "Oliver",
        "Omar", "Orlando", "Osman", "Pablo", "Parker", "Patrick", "Paul", "Pedro", "Quentin", "Quincy",
        "Rashad", "Raymond", "Remy", "René", "Reuben", "Ricardo", "Roman", "Rowan", "Russell", "Ryan",
        "Samir", "Samuel", "Santiago", "Sean", "Sebastian", "Solomon", "Spencer", "Sterling", "Tristan", "Xavier",
        "Tariq", "Taylor", "Thomas", "Trevor", "Tyler", "Victor", "Walter", "Warren", "William", "Zachary"
    ]
    private static let family = [
        "Mercer", "Bellamy", "Adeyemi", "Serrano", "Reed", "Pierce", "Holt", "Vega", "Park", "Finch",
        "Owusu", "Soto", "Clay", "Navarro", "Dunham", "Brooks", "Frost", "Sawyer", "Cross", "Rhodes",
        "Okafor", "Rollins", "Hayes", "Wilder", "Quinn", "Nash", "Caldwell", "Alvarez", "Irving", "Wynn",
        "Malone", "Okoro", "Harlan", "Stokes", "Garza", "Liu", "Walden", "Tanner", "Bryant", "Price",
        "Abbott", "Acosta", "Aguilar", "Ahmed", "Akins", "Albright", "Aldridge", "Alexander", "Allen", "Alston",
        "Anderson", "Andrade", "Archer", "Armstrong", "Atkinson", "Austin", "Avery", "Baker", "Baldwin", "Banks",
        "Baptiste", "Barker", "Barnes", "Barrett", "Bates", "Beasley", "Beck", "Bell", "Bennett", "Benton",
        "Bernard", "Berry", "Bishop", "Blackwell", "Blair", "Blake", "Booker", "Bowen", "Boyd", "Bradford",
        "Briggs", "Brown", "Buchanan", "Buckley", "Burgess", "Burke", "Burns", "Burton", "Butler", "Byrd",
        "Cabrera", "Cameron", "Campbell", "Carey", "Carr", "Carroll", "Carter", "Castillo", "Chandler", "Chang",
        "Chapman", "Chen", "Choi", "Clarke", "Clemons", "Cobb", "Coleman", "Collins", "Conley", "Cook",
        "Cooper", "Corbett", "Cortez", "Craig", "Curtis", "Dalton", "Daniels", "Davenport", "Davis", "Dawson",
        "Delgado", "Dennis", "Diallo", "Dixon", "Douglas", "Duarte", "Duncan", "Durán", "Ellington", "Ellis",
        "Emery", "Esparza", "Evans", "Farley", "Felton", "Ferguson", "Fernández", "Fields", "Fisher", "Fitzgerald",
        "Flores", "Ford", "Foster", "Fowler", "Fox", "Francis", "Freeman", "Fuller", "Gaines", "Gallagher",
        "Gao", "Gates", "Gibbs", "Gibson", "Gilbert", "Gordon", "Graham", "Grant", "Gray", "Greene",
        "Griffin", "Guzmán", "Hale", "Hall", "Hamilton", "Hampton", "Hansen", "Hardy", "Harris", "Hart",
        "Hawkins", "Hayward", "Henderson", "Hernández", "Hill", "Hines", "Holland", "Holmes", "Howard", "Hughes",
        "Ibrahim", "Ingram", "Jackson", "James", "Jefferson", "Jennings", "Johnson", "Jones", "Jordan", "Joseph",
        "Kaur", "Kelley", "Khan", "Kim", "King", "Knight", "Lam", "Lane", "Lawson", "Lee",
        "Lewis", "Lindsey", "Little", "Logan", "López", "Lowe", "Mack", "Marín", "Marshall", "Martin",
        "Mason", "Maxwell", "McBride", "McCall", "McKenzie", "Mensah", "Miller", "Mitchell", "Monroe", "Moore",
        "Morales", "Morgan", "Morris", "Murphy", "Myers", "Nelson", "Nguyen", "Norris", "O'Brien", "O'Neill",
        "Ortiz", "Owens", "Palmer", "Patel", "Patterson", "Perry", "Phillips", "Porter", "Powell", "Ramírez",
        "Reese", "Reid", "Reynolds", "Rhodes-Smith", "Richardson", "Rivera", "Roberts", "Robinson", "Romero", "Ross",
        "Russell", "Salazar", "Sanders", "Scott", "Shah", "Singh", "Smith", "Spencer", "Taylor", "Thompson",
        "Torres", "Tran", "Turner", "Walker", "Ward", "Washington", "Watson", "White", "Williams", "Young"
    ]

    public static func name(using random: inout RandomSource) -> String {
        given[random.integer(given.indices.first!...given.indices.last!)] + " " +
            family[random.integer(family.indices.first!...family.indices.last!)]
    }

    public static func athlete(id: Int, position: Position, age: Int, level: Double, random: inout RandomSource) -> Athlete {
        athlete(id: id, position: position, age: age, level: level, unlearned: nil, random: &random)
    }

    /// `unlearned` is what a young player has still to learn in each skill, taken off the level he grows into.
    static func athlete(id: Int, position: Position, age: Int, level: Double, unlearned: Skills?,
                        random: inout RandomSource) -> Athlete {
        let name = name(using: &random)
        func rating(_ draw: Double, _ skill: KeyPath<Skills, Double>, offset: Double = 0) -> Double {
            min(99, max(30, (level - (unlearned?[keyPath: skill] ?? 0) + (draw - 0.5) * 32 + offset).rounded()))
        }
        let skills = Skills(power: rating(random.unit(), \.power),
                            speed: rating(random.unit(), \.speed, offset: position.typicalSpeedAdjustment),
                            technique: rating(random.unit(), \.technique), awareness: rating(random.unit(), \.awareness),
                            hands: rating(random.unit(), \.hands), stamina: rating(random.unit(), \.stamina))
        var style = Tendencies(vertical: random.unit(), risk: random.unit(), patience: random.unit())
        if position == .dt {
            var interior = RandomSource(seed: random.state ^ 0xbfe3d572065abc19)
            style.gapAttack = interior.unit()
        }
        return Athlete(id: id, name: name, position: position, age: age, skills: skills, style: style)
    }

    static func athlete(id: Int, position: Position, age: Int, level: Double, unlearned: Skills? = nil, random: inout RandomSource,
                        usedNames: inout Set<String>) -> Athlete {
        var player = athlete(id: id, position: position, age: age, level: level, unlearned: unlearned, random: &random)
        guard !usedNames.insert(player.name).inserted else { return player }
        let combinations = given.count * family.count
        let start = Int(random.state % UInt64(combinations))
        for offset in 0..<combinations {
            let index = (start + offset) % combinations
            let candidate = given[index / family.count] + " " + family[index % family.count]
            if usedNames.insert(candidate).inserted {
                player.name = candidate
                break
            }
        }
        return player
    }

    // Active Week 1 NFL running backs and fullbacks, 2014–25, by age on September 1.
    // One draw per player keeps unrelated ratings and teammates stable for a given seed.
    private static let openingBackAgeCounts = [
        3, 51, 159, 212, 241, 215, 169, 137, 105, 72, 51, 35, 19, 12, 7, 4, 2, 1
    ]
    private static let openingBackCount = openingBackAgeCounts.reduce(0, +)

    private static func openingAge(for position: Position, random: inout RandomSource) -> Int {
        guard position == .rb else { return random.integer(21...34) }
        var draw = random.integer(0...(openingBackCount - 1))
        let youngest = 20
        for (offset, count) in openingBackAgeCounts.enumerated() {
            if draw < count { return youngest + offset }
            draw -= count
        }
        preconditionFailure("The running back age sample must cover every draw")
    }

    public static func club(id: Int, name: String, firstPlayerID: Int, random: inout RandomSource) -> GameClub {
        var usedNames = Set<String>()
        return club(id: id, name: name, firstPlayerID: firstPlayerID, random: &random, usedNames: &usedNames)
    }

    static func club(id: Int, name: String, firstPlayerID: Int, random: inout RandomSource, usedNames: inout Set<String>) -> GameClub {
        var players: [Athlete] = []
        for position in Position.allCases {
            let strength = Double(random.integer(60...87))
            var group: [Athlete] = []
            for rank in 0..<position.rosterSize {
                let age = openingAge(for: position, random: &random)
                // The opening league's talent describes primes; young players have not grown into theirs yet.
                let prime = TalentScale.level(strength - Double(rank * 3) + Double(random.integer(-8...8)), at: position)
                // What he has still to learn comes off each skill by its room to grow, so the young open fast and raw.
                group.append(athlete(id: firstPlayerID + players.count + rank, position: position, age: age, level: prime,
                                     unlearned: PlayerCeiling.unlearned(prime: prime, age: age, position: position),
                                     random: &random, usedNames: &usedNames))
            }
            players.append(contentsOf: group.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade })
        }
        let plan = StaffPlan(offense: Attack.allCases[random.integer(0...(Attack.allCases.count - 1))],
                             defense: Coverage.allCases[random.integer(0...(Coverage.allCases.count - 1))],
                             aggression: random.unit())
        return GameClub(id: id, name: name, players: players, plan: plan)
    }
}

/// Talent thins out toward the top of the scale (#251). Past the knee each point of raw talent is worth half a
/// rating point, so an opening league and each draft class hold about one All-Pro level player per club.
enum TalentScale {
    static let knee = 83.0
    static let steep = 0.5

    static func level(_ raw: Double) -> Double {
        raw <= knee ? raw : knee + (raw - knee) * steep
    }

    /// A kicker's or punter's overall averages two skills where other positions average three or four,
    /// so the same talent spreads his overall wider. Narrow his level so each position's tiers fill alike.
    static let specialistSpread = 0.75

    static func level(_ raw: Double, at position: Position) -> Double {
        let scaled = level(raw)
        guard position == .k || position == .p else { return scaled }
        return 70 + (scaled - 70) * specialistSpread
    }
}
