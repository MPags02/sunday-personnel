import Foundation

struct CollegeProgram {
    let name, region: String
    let offense: Attack
    let defense: Coverage

    static let all: [CollegeProgram] = {
        let regions = [
            ("North", ["Great Lakes State","Cedar Valley","North Plains","Flint River","Northstar Tech","Ironwood","Wolf Creek State","Summit Falls","Lake Superior A&M","Stone Harbor","Western Bluff","Silver Pines"]),
            ("West", ["Eastern Mesa","Western Basin","Redwood Tech","Copper Ridge","Pacific Crest","Painted Valley","Canyon Fork","High Sierra Poly","South Sound","Sagebrush State","Golden Inlet","Columbia Heights"]),
            ("South", ["Gulf Coast A&M","Pine Ridge State","Highland College","Red Clay","Bayou Central","Tidewater Tech","Magnolia State","Delta Grove","Palmetto Bay","Blue Cypress","Piedmont A&M","Gulf Landing"]),
            ("East", ["Kingsport","St. Arden","Port Union","Briar Hill","Atlantic Shore","Eastgate State","Granite Harbor","Fox Crossing","Quarry College","Harbor Point","Blackstone Tech","Cape Sound"])
        ]
        return regions.enumerated().flatMap { region, group in
            group.1.enumerated().map { i, name in
                CollegeProgram(name: name, region: group.0, offense: Attack.allCases[(i + region) % Attack.allCases.count],
                               defense: Coverage.allCases[(i + 2 * region) % Coverage.allCases.count])
            }
        }
    }()

    static let regions = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0.region) })

    func tape(for p: Athlete, snaps: Int, random: inout RandomSource) -> (note: String, production: String, assignments: [CollegeAssignment], stats: [CollegeStat]) {
        let passing = offense == .spread ? 0.65 : offense == .zone ? 0.42 : 0.55
        let passSnaps = Int(Double(snaps) * (passing + (random.unit() - 0.5) * 0.12))
        let runSnaps = snaps - passSnaps
        let sample = max(6, snaps / 12)
        let noise = (random.unit() - 0.5)
        let roles = PlayerRole.options(at: p.position)
        // Chart the season on a separate stream. Opening this file or adding a
        // new charting detail must never regenerate the league's draft class.
        var film = RandomSource(seed: random.state ^ (UInt64(p.id) &* 91_367 &+ 5_123))
        func assignments(_ first: Int, _ a: String, _ second: Int, _ b: String) -> [CollegeAssignment] {
            [CollegeAssignment.chart(roles[0], for: p, reps: first, unit: a, random: &film),
             CollegeAssignment.chart(roles[1], for: p, reps: second, unit: b, random: &film)]
        }
        switch p.position {
        case .qb:
            let rate = min(0.82, max(0.43, 0.61 + (p.skills.technique - 65) / 180 + noise * 0.14 + (offense == .quick ? 0.04 : 0)))
            let completions = Int(Double(passSnaps) * rate)
            let underPressure = Int(Double(passSnaps) * (0.21 + noise * 0.16 - (offense == .protected ? 0.06 : 0)))
            let deepShare = (offense == .quick ? 0.05 : offense == .spread ? 0.29 : 0.16) + 0.16 * p.style.vertical
            let deep = Int(Double(passSnaps) * deepShare)
            let timing = Int(Double(passSnaps - deep) * (offense == .quick ? 0.85 : 0.52))
            let yards = Int(Double(completions) * (8 + p.style.vertical * 6 + (offense == .spread ? 2 : 0)))
            return ("Ran the \(offense.rawValue.lowercased()) offense. Faced pressure on \(underPressure) of \(passSnaps) attempts.",
                    "\(completions)/\(passSnaps) · \(yards) passing yards",
                    assignments(deep, "downfield throws", timing, "first-window throws"),
                    [CollegeStat("Comp", completions), CollegeStat("Att", passSnaps), CollegeStat("Pass yds", yards)])
        case .wr, .te:
            let blocking = p.position == .te && offense == .protected
            let routes = Int(Double(passSnaps) * (blocking ? 0.53 : 0.91))
            let targets = max(1, Int(Double(routes) * (0.18 + p.skills.technique / 800 + noise * 0.1)))
            let context = blocking ? "Stayed in to block on \(passSnaps - routes) passing downs." :
                offense == .spread ? "Worked against off coverage in spread sets." : "Worked back to the ball on early reads."
            let vertical = Int(Double(routes) * ((offense == .spread ? 0.33 : 0.09) + p.style.vertical * 0.2))
            var jobs = p.position == .te ? assignments(passSnaps - routes, "pass-protection assignments", routes, "pass routes") :
                assignments(vertical, "vertical releases", Int(Double(routes - vertical) * 0.72), "underneath routes")
            let season = CollegeReceivingTape.season(for: p, school: self, routes: routes, roleRoutes: jobs[1].reps, targets: targets)
            jobs[1].receiving = season.role
            let catches = season.totalCatches
            let yards = Int(Double(catches) * (9 + 6 * p.style.vertical + noise * 3))
            return ("\(context) Drew \(targets) targets on \(routes) routes.",
                    "\(catches) catches · \(yards) receiving yards", jobs,
                    [CollegeStat("Routes", routes), CollegeStat("Targets", targets), CollegeStat("Catches", catches), CollegeStat("Rec yds", yards)])
        case .rb:
            let carries = max(1, Int(Double(runSnaps) * (0.55 + noise * 0.35)))
            let yards = Double(carries) * (4.1 + (p.skills.speed + p.skills.power - 130) / 50 + noise * 1.4)
            let job = offense == .zone ? "Pressed the edge before choosing a cutback" : "Read the first crease between the tackles"
            let zone = Int(Double(carries) * ((offense == .zone ? 0.81 : 0.21) + noise * 0.23))
            var jobs = assignments(zone, "zone carries", carries - zone, "gap-scheme carries")
            jobs.append(BackfieldProtectionTape.chart(p, school: self, passingSnaps: passSnaps))
            return ("\(job). Shared the backfield on \(runSnaps - carries) other running downs.",
                    "\(carries) carries · \(Int(yards)) yards", jobs,
                    [CollegeStat("Carries", carries), CollegeStat("Rush yds", Int(yards))])
        case .ot, .og, .c:
            let help = Int(Double(passSnaps) * ((offense == .protected ? 0.77 : 0.16) + noise * 0.26))
            let reach = Int(Double(runSnaps) * ((offense == .zone ? 0.70 : 0.17) + noise * 0.20))
            let rate = max(0.015, 0.085 - (p.skills.technique - 65) / 400 + noise * 0.03 - Double(help) / Double(passSnaps) * 0.05)
            return ("Had protection help on \(help) of \(passSnaps) pass sets. \(offense == .zone ? "Reached defenders laterally in the run game." : "Worked inside combinations in the run game.")",
                    "\(Int(Double(passSnaps) * rate)) pressures allowed · \(runSnaps) run-blocking snaps",
                    assignments(passSnaps - help, "unassisted pass sets", reach, "reach blocks"),
                    [CollegeStat("Pass sets", passSnaps), CollegeStat("Pres allowed", Int(Double(passSnaps) * rate)),
                     CollegeStat("Run blocks", runSnaps)])
        case .edge, .dt:
            let rushes = snaps / 2
            let singles = Int(Double(rushes) * ((defense == .press ? 0.77 : 0.52) + noise * 0.22))
            let rate = max(0.04, 0.10 + (p.skills.technique - 65) / 350 + Double(singles) / Double(rushes) * 0.03 + noise * 0.04)
            return ("Drew a single blocker on \(singles) of \(rushes) pass rushes in a \(defense.rawValue.lowercased()) front.",
                    "\(Int(Double(rushes) * rate)) pressures · \(rushes) rushes",
                    assignments(singles, "isolated pass rushes", snaps - rushes, "run fits"),
                    [CollegeStat("Pass rushes", rushes), CollegeStat("Pressures", Int(Double(rushes) * rate))])
        case .lb, .cb, .s:
            let man = Int(Double(sample) * ((defense == .press ? 0.74 : 0.24) + noise * 0.25))
            let targets = max(3, snaps / random.integer(12...22))
            let allowed = Int(Double(targets) * max(0.3, min(0.86, 0.62 - (p.skills.technique - 65) / 170 + noise * 0.18)))
            var jobs = assignments(man, "charted man snaps", sample - man, "charted zone snaps")
            if p.position == .lb { jobs.append(LinebackerRunTape.assignment(for: p, school: self, snaps: snaps)) }
            // Drawn here, where the production line used to draw it, so the class stream is unchanged.
            let interceptions = random.integer(0...4)
            return ("Matched a receiver in man on \(man) of \(sample) charted coverage snaps. Played zone on the rest.",
                    "\(allowed) catches on \(targets) targets against · \(interceptions) interceptions", jobs,
                    [CollegeStat("Targets", targets), CollegeStat("Allowed", allowed), CollegeStat("INT", interceptions)])
        case .k:
            let attempts = random.integer(10...32), long = random.integer(0...min(8,attempts))
            let jobs = assignments(long, "attempts from 48+ yards", attempts - long, "attempts inside 48 yards")
            return ("Tried \(long) field goals from 48 yards or farther.", "\(jobs[0].wins + jobs[1].wins)/\(attempts) field goals", jobs,
                    [CollegeStat("FG made", jobs[0].wins + jobs[1].wins), CollegeStat("FG att", attempts), CollegeStat("48+ att", long)])
        case .p:
            let punts = random.integer(30...67), directional = random.integer(5...min(28,punts))
            let net = Int(39 + (p.skills.power - 65) / 9 + noise * 5)
            return ("Aimed \(directional) of \(punts) punts toward the boundary.", "\(punts) punts · \(net) net yards per punt",
                    assignments(punts - directional, "open-field punts", directional, "directional punts"),
                    [CollegeStat("Punts", punts), CollegeStat("Directional", directional), CollegeStat("Net avg", net)])
        }
    }
}

enum CollegeClass {
    /// A league replaces its backs faster than any other position: a back's prime runs about five years, from 22
    /// to his aging onset at 27 (`Aging.profile`), against about seven elsewhere. Each class carries that many
    /// more backs for their roster spots, so the league's backs hold their level as a career goes on (#330).
    static let backTurnover = 7.0 / 5.0

    static func generate(year: Int, random: inout RandomSource) -> [Prospect] {
        let positions = Position.allCases
        let weights = positions.map { Double($0.rosterSize) * (0.58 + random.unit() * 0.90) * ($0 == .rb ? backTurnover : 1) }
        let strength = positions.map { _ in (random.unit() - 0.5) * 15 }
        var pool = positions.indices.flatMap { i in Array(repeating: i, count: positions[i].startingJobs + 1) }
        let total = weights.reduce(0,+)
        while pool.count < 272 {
            var draw = random.unit() * total
            let index = weights.indices.first { i in draw -= weights[i]; return draw < 0 } ?? weights.count - 1
            pool.append(index)
        }
        var counts = Array(repeating: [Position: Int](), count: CollegeProgram.all.count)
        var totals = Array(repeating: 0, count: counts.count)
        var players: [Prospect] = []
        var usedNames = Set<String>()
        for (i, group) in pool.enumerated() {
            let position = positions[group]
            let choices = counts.indices.filter { totals[$0] < 10 && counts[$0][position, default: 0] < position.startingJobs }
            let candidates = choices.isEmpty ? counts.indices.filter { totals[$0] == totals.min() } : choices
            let index = candidates[random.integer(0...(candidates.count - 1))], school = CollegeProgram.all[index]
            counts[index][position, default: 0] += 1
            totals[index] += 1
            let level = TalentScale.level(38 + random.unit() * 19 + random.unit() * 27 + strength[group], at: position)
            let age = random.integer(20...24)
            // Prospects arrive below the prime that players of their age usually grow into.
            let entry = PlayerCeiling.entryLevel(prime: level, age: age, position: position)
            let player = RosterFactory.athlete(id: 1_000_000 + year * 1000 + i, position: position, age: age, level: entry,
                                               random: &random, usedNames: &usedNames)
            let snaps = random.integer(160...950)
            let tape = school.tape(for: player, snaps: snaps, random: &random)
            players.append(Prospect(athlete: player, school: school.name, collegeSnaps: snaps, collegeNote: tape.note,
                                    collegeProduction: tape.production, collegeAssignments: tape.assignments,
                                    collegeStats: tape.stats))
        }
        return players
    }
}
