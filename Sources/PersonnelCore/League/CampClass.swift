import Foundation

/// The undrafted rookies who fill out training camps. A draft class has about as many prospects as there are picks,
/// so nearly all of them are chosen. An NFL club brings ninety players to camp, and most of the men beyond its
/// draft class are undrafted free agents. This class supplies them. It arrives when the draft ends, so the draft
/// board and its scouting are unchanged.
enum CampClass {
    /// What a rival club carries into camp. The NFL's limit is ninety. Two places stay open for veteran signings.
    static let rivalCampSize = 88
    /// The offseason roster limit.
    static let campLimit = 90
    /// Spare rookies beyond what the clubs have room for, so a club has a choice at each position.
    static let spare = 32
    /// How close to the worst man kept at his position a rival's cut camp rookie must be to stay in the league.
    /// These are the players practice squads and in-season signings draw on.
    static let waiverMargin = 5
    private static let firstID = 100_000_000

    static func isMember(_ player: Int) -> Bool { player >= firstID }

    /// How many players a club wants at a position in camp.
    static func campSize(at position: Position) -> Int {
        [.k, .p].contains(position) ? 2 : Int((Double(position.rosterSize) * Double(rivalCampSize) / 53).rounded())
    }

    /// The room every club has left under the camp roster size, plus the spare.
    static func size(for clubs: [GameClub]) -> Int {
        clubs.reduce(spare) { $0 + max(0, rivalCampSize - $1.players.count) }
    }

    /// Rookies who went undrafted for a reason: on average well below a drafted player, with a rare one who was
    /// missed. Every draw comes from this class's own stream, seeded by the league and the year.
    static func generate(year: Int, count: Int, leagueSeed: UInt64, usedNames: Set<String>) -> [Prospect] {
        guard count > 0 else { return [] }
        var random = RandomSource(seed: leagueSeed ^ 0x51a4_c0de_9b17_e3f5 ^ (UInt64(bitPattern: Int64(year)) &* 0x9e37_79b9_7f4a_7c15))
        let positions = Position.allCases
        let weights = positions.map { Double(campSize(at: $0)) }
        let total = weights.reduce(0, +)
        var names = usedNames
        var players: [Prospect] = []
        for i in 0..<count {
            var draw = random.unit() * total
            let position = positions[weights.indices.first { index in draw -= weights[index]; return draw < 0 } ?? weights.count - 1]
            let school = CollegeProgram.all[random.integer(0...(CollegeProgram.all.count - 1))]
            let level = TalentScale.level(28 + random.unit() * 12 + random.unit() * 14, at: position)
            let age = random.integer(21...24)
            let entry = PlayerCeiling.entryLevel(prime: level, age: age, position: position)
            var player = RosterFactory.athlete(id: firstID + year * 2_000 + i, position: position, age: age, level: entry,
                                               random: &random, usedNames: &names)
            player.ceiling = PlayerCeiling.generate(for: player, leagueSeed: leagueSeed)
            let snaps = random.integer(120...800)
            let tape = school.tape(for: player, snaps: snaps, random: &random)
            players.append(Prospect(athlete: player, school: school.name, collegeSnaps: snaps, collegeNote: tape.note,
                                    collegeProduction: tape.production, collegeAssignments: tape.assignments,
                                    collegeStats: tape.stats))
        }
        return players
    }
}

extension LeagueMarket {
    private static let campCapContractCount = 53

    /// The cap numbers that count in camp. As in the NFL's offseason, only a club's largest contracts count while
    /// its roster is above the regular-season size, so camp players at the bottom of it cost no room until they
    /// make the team. Here the 53 largest count, which is what the club must fit when the season starts.
    func campCapNumbers(_ numbers: [Int]) -> Int {
        guard phase == .camp, numbers.count > Self.campCapContractCount else { return numbers.reduce(0, +) }
        return numbers.sorted(by: >).prefix(Self.campCapContractCount).reduce(0, +)
    }

    /// The salary that starts counting when a higher salary leaves the active payroll.
    func campReplacementCapNumber(_ numbers: [Int]) -> Int {
        guard phase == .camp, numbers.count > Self.campCapContractCount else { return 0 }
        return numbers.sorted(by: >)[Self.campCapContractCount]
    }
}

extension Career {
    /// When the draft ends, the camp class joins the undrafted rookies on the board and in the market.
    mutating func openCampClass() {
        guard var office = draft, !office.board.contains(where: { CampClass.isMember($0.id) }) else { return }
        let names = Set(clubs.flatMap { $0.players.map(\.name) } + office.board.map(\.athlete.name))
        var rookies = CampClass.generate(year: office.year, count: CampClass.size(for: clubs), leagueSeed: leagueSeed,
                                         usedNames: names)
        let grades = Dictionary(uniqueKeysWithValues: rookies.map { ($0.id, Evaluation.grade($0.athlete, observer: 32)) })
        let order = rookies.indices.sorted { a, b in
            let first = grades[rookies[a].id]!, second = grades[rookies[b].id]!
            return first == second ? rookies[a].id < rookies[b].id : first > second
        }
        let ranked = office.board.compactMap(\.publicRank).max() ?? office.board.count
        for (place, index) in order.enumerated() {
            rookies[index].publicRank = ranked + place + 1
            rookies[index].fileSkillRatings(currentClub: userClub)
        }
        office.board.append(contentsOf: rookies)
        draft = office
        market?.freeAgents.append(contentsOf: rookies.map(\.athlete))
    }

    /// Before the first preseason game each rival signs undrafted rookies until its camp is full. Clubs take turns,
    /// and each takes the rookie its own staff reads best at the position where its camp is thinnest. The GM's club
    /// never takes part: he signs his own camp players, and his pending offers have already settled.
    mutating func fillRivalCamps() {
        guard var m = market, m.phase == .camp, var office = draft, office.filledCamps != true else { return }
        office.filledCamps = true
        draft = office
        let rookieIDs = campRookieIDs(in: m)
        var pool = Dictionary(grouping: m.freeAgents.filter { rookieIDs.contains($0.id) && $0.weeksOut == 0 }, by: \.position)
        guard !pool.isEmpty else { return }
        let rivals = clubs.indices.filter { $0 != userClub }
        // Each club's own read of every rookie it could sign, best first.
        var boards: [Int: [Position: [Athlete]]] = [:]
        for club in rivals where clubs[club].players.count < CampClass.rivalCampSize {
            boards[club] = pool.mapValues { group in
                let reads = Dictionary(uniqueKeysWithValues: group.map { ($0.id, staffGrade(of: $0, for: club)) })
                return group.sorted { reads[$0.id]! == reads[$1.id]! ? $0.id < $1.id : reads[$0.id]! > reads[$1.id]! }
            }
        }
        var taken = Set<Int>()
        var signedBy: [Int: Int] = [:]
        // The order turns over each year so no club always chooses first.
        let start = office.year % max(1, rivals.count)
        var active = Array(rivals[start...] + rivals[..<start]).filter { boards[$0] != nil }
        guard let terms = try? Deal(annual: RookieScale.undraftedAnnual, years: RookieScale.undraftedYears, guaranteed: 0, shape: .even) else { return }
        while !active.isEmpty {
            var still: [Int] = []
            for club in active where clubs[club].players.count < CampClass.rivalCampSize {
                let counts = Dictionary(grouping: clubs[club].players, by: \.position).mapValues(\.count)
                // Split for the type checker, which times out on this as one expression under load.
                let shares: [(position: Position, share: Double)] = Position.allCases.map { position in
                    let size = Double(CampClass.campSize(at: position))
                    let held = Double(counts[position, default: 0])
                    return (position: position, share: (size - held) / size)
                }
                let needs = shares.sorted { (a: (position: Position, share: Double), b: (position: Position, share: Double)) -> Bool in
                    if a.share != b.share { return a.share > b.share }
                    return a.position.rawValue < b.position.rawValue
                }
                var choice: Athlete?
                for need in needs {
                    choice = boards[club]?[need.position]?.first { !taken.contains($0.id) }
                    if choice != nil { break }
                }
                guard let rookie = choice else { continue }
                taken.insert(rookie.id)
                clubs[club].players.append(rookie)
                m.contracts[rookie.id] = terms
                signedBy[club, default: 0] += 1
                still.append(club)
            }
            active = still
        }
        pool = [:]
        m.freeAgents.removeAll { taken.contains($0.id) }
        for club in signedBy.keys.sorted() {
            let count = signedBy[club]!
            m.appendNews("\(clubs[club].name) signed \(count) undrafted \(count == 1 ? "rookie" : "rookies") for training camp.", clubs: [club])
        }
        market = m
    }

    /// A rival's cut camp-class rookie goes on waivers when he came close to making the team, and stays available
    /// after he clears. The others go home, and the league keeps no file on them.
    func campRookieNearlyMadeIt(_ player: Athlete, kept: [Athlete], club: Int) -> Bool {
        let rivals = kept.filter { $0.position == player.position }.map { staffGrade(of: $0, for: club) }
        guard let last = rivals.min() else { return true }
        return staffGrade(of: player, for: club) >= last - CampClass.waiverMargin
    }

    /// When the season starts, camp-class rookies no club signed leave football, and so do their files.
    mutating func closeCampClass() {
        guard var m = market else { return }
        let waiting = Set((m.reserves?.waivers ?? []).map(\.id))
        let unsigned = Set(m.freeAgents.filter { CampClass.isMember($0.id) && m.contracts[$0.id] == nil }.map(\.id))
        m.freeAgents.removeAll { unsigned.contains($0.id) }
        m.offers.removeAll { unsigned.contains($0.playerID) }
        market = m
        guard var office = draft else { return }
        var held = Set(clubs.flatMap { $0.players.map(\.id) }).union(waiting).union(m.freeAgents.map(\.id))
        for list in [m.reserves?.practice, m.reserves?.injured] {
            for players in (list ?? [:]).values { held.formUnion(players.map(\.id)) }
        }
        office.board.removeAll { CampClass.isMember($0.id) && !held.contains($0.id) }
        draft = office
    }
}
