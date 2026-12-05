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

    func tape(for p: Athlete, snaps: Int, random: inout RandomSource) -> (note: String, production: String, assignments: [CollegeAssignment]) {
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
            return ("Ran the \(offense.rawValue.lowercased()) offense. Faced pressure on \(underPressure) of \(passSnaps) attempts.",
                    "\(completions)/\(passSnaps) · \(Int(Double(completions) * (8 + p.style.vertical * 6 + (offense == .spread ? 2 : 0)))) passing yards",
                    assignments(deep, "downfield throws", timing, "first-window throws"))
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
            return ("\(context) Drew \(targets) targets on \(routes) routes.",
                    "\(catches) catches · \(Int(Double(catches) * (9 + 6 * p.style.vertical + noise * 3))) receiving yards", jobs)
        case .rb:
            let carries = max(1, Int(Double(runSnaps) * (0.55 + noise * 0.35)))
            let yards = Double(carries) * (4.1 + (p.skills.speed + p.skills.power - 130) / 50 + noise * 1.4)
            let job = offense == .zone ? "Pressed the edge before choosing a cutback" : "Read the first crease between the tackles"
            let zone = Int(Double(carries) * ((offense == .zone ? 0.81 : 0.21) + noise * 0.23))
            var jobs = assignments(zone, "zone carries", carries - zone, "gap-scheme carries")
            jobs.append(BackfieldProtectionTape.chart(p, school: self, passingSnaps: passSnaps))
            return ("\(job). Shared the backfield on \(runSnaps - carries) other running downs.",
                    "\(carries) carries · \(Int(yards)) yards", jobs)
        case .ot, .og, .c:
            let help = Int(Double(passSnaps) * ((offense == .protected ? 0.77 : 0.16) + noise * 0.26))
            let reach = Int(Double(runSnaps) * ((offense == .zone ? 0.70 : 0.17) + noise * 0.20))
            let rate = max(0.015, 0.085 - (p.skills.technique - 65) / 400 + noise * 0.03 - Double(help) / Double(passSnaps) * 0.05)
            return ("Had protection help on \(help) of \(passSnaps) pass sets. \(offense == .zone ? "Reached defenders laterally in the run game." : "Worked inside combinations in the run game.")",
                    "\(Int(Double(passSnaps) * rate)) pressures allowed · \(runSnaps) run-blocking snaps",
                    assignments(passSnaps - help, "unassisted pass sets", reach, "reach blocks"))
        case .edge, .dt:
            let rushes = snaps / 2
            let singles = Int(Double(rushes) * ((defense == .press ? 0.77 : 0.52) + noise * 0.22))
            let rate = max(0.04, 0.10 + (p.skills.technique - 65) / 350 + Double(singles) / Double(rushes) * 0.03 + noise * 0.04)
            return ("Drew a single blocker on \(singles) of \(rushes) pass rushes in a \(defense.rawValue.lowercased()) front.",
                    "\(Int(Double(rushes) * rate)) pressures · \(rushes) rushes",
                    assignments(singles, "isolated pass rushes", snaps - rushes, "run fits"))
        case .lb, .cb, .s:
            let man = Int(Double(sample) * ((defense == .press ? 0.74 : 0.24) + noise * 0.25))
            let targets = max(3, snaps / random.integer(12...22))
            let allowed = Int(Double(targets) * max(0.3, min(0.86, 0.62 - (p.skills.technique - 65) / 170 + noise * 0.18)))
            var jobs = assignments(man, "charted man snaps", sample - man, "charted zone snaps")
            if p.position == .lb { jobs.append(LinebackerRunTape.assignment(for: p, school: self, snaps: snaps)) }
            return ("Matched a receiver in man on \(man) of \(sample) charted coverage snaps. Played zone on the rest.",
                    "\(allowed) catches on \(targets) targets against · \(random.integer(0...4)) interceptions", jobs)
        case .k:
            let attempts = random.integer(10...32), long = random.integer(0...min(8,attempts))
            let jobs = assignments(long, "attempts from 48+ yards", attempts - long, "attempts inside 48 yards")
            return ("Tried \(long) field goals from 48 yards or farther.", "\(jobs[0].wins + jobs[1].wins)/\(attempts) field goals", jobs)
        case .p:
            let punts = random.integer(30...67), directional = random.integer(5...min(28,punts))
            return ("Aimed \(directional) of \(punts) punts toward the boundary.", "\(punts) punts · \(Int(39 + (p.skills.power - 65) / 9 + noise * 5)) net yards per punt",
                    assignments(punts - directional, "open-field punts", directional, "directional punts"))
        }
    }
}

/// How a prospect's college play shows his pro ability (#343). Every club watches the same games against the same
/// college opposition, so the gap is shared league-wide; each club's own read error comes on top of it. Timed and
/// measured traits show close to the truth. Technique, awareness and hands against college players can mislead.
enum CollegeTranslation {
    /// The standard deviation of the shared gap in football skills, in rating points.
    static let spread = 6.0
    static let footballSkills: Set<PersonnelSkill> = [.technique, .awareness, .hands]

    static func showing(_ skills: Skills, random: inout RandomSource) -> Skills {
        func normal() -> Double {
            let u = max(1e-12, random.unit()), v = random.unit()
            return sqrt(-2 * log(u)) * cos(2 * .pi * v)
        }
        let shared = normal() * spread
        var shown = skills
        for skill in PersonnelSkill.allSkills {
            let gap = footballSkills.contains(skill) ? shared + normal() * spread * 0.5 : shared * 0.3 + normal() * spread * 0.25
            shown[keyPath: skill.key] = min(99, max(25, skills[keyPath: skill.key] + gap))
        }
        return shown
    }
}

enum CollegeClass {
    /// The prospects clubs track each year: the combine group plus the pro-day prospects (#342). A class of about 250
    /// picks drawn from only 272 left day three to the bottom of the class.
    static let trackedProspects = 448
    static let coreProspects = 272
    /// The median prospect level before position strength. The combine group spans the whole class; the pro-day
    /// prospects beyond it come from below this line, so a deeper class adds depth, not more top talent.
    static let proDayLevelCeiling = 61.0

    static func generate(year: Int, random: inout RandomSource) -> [Prospect] {
        // The deeper class and every prospect's college showing come from their own streams, seeded from the shared
        // state without drawing from it, so the shared stream advances exactly as it did for the original class.
        var translation = RandomSource(seed: random.state ^ 0x5be0_cd19_137e_2179)
        var depth = RandomSource(seed: random.state ^ 0x1f83_d9ab_fb41_bd6b)
        let positions = Position.allCases
        let weights = positions.map { Double($0.rosterSize) * (0.58 + random.unit() * 0.90) }
        let strength = positions.map { _ in (random.unit() - 0.5) * 15 }
        var pool = positions.indices.flatMap { i in Array(repeating: i, count: positions[i].startingJobs + 1) }
        let total = weights.reduce(0,+)
        func drawPosition(_ random: inout RandomSource) -> Int {
            var draw = random.unit() * total
            return weights.indices.first { i in draw -= weights[i]; return draw < 0 } ?? weights.count - 1
        }
        while pool.count < coreProspects { pool.append(drawPosition(&random)) }
        var counts = Array(repeating: [Position: Int](), count: CollegeProgram.all.count)
        var totals = Array(repeating: 0, count: counts.count)
        var players: [Prospect] = []
        var usedNames = Set<String>()
        func prospect(_ i: Int, group: Int, proDay: Bool = false, random: inout RandomSource) -> Prospect {
            let position = positions[group]
            let choices = counts.indices.filter { totals[$0] < 10 && counts[$0][position, default: 0] < position.startingJobs }
            let candidates = choices.isEmpty ? counts.indices.filter { totals[$0] == totals.min() } : choices
            let index = candidates[random.integer(0...(candidates.count - 1))], school = CollegeProgram.all[index]
            counts[index][position, default: 0] += 1
            totals[index] += 1
            var raw = 38 + random.unit() * 19 + random.unit() * 27 + strength[group]
            // A pro-day prospect is one the combine passed over: he comes from the lower half of the class (#343).
            while proDay && raw - strength[group] > Self.proDayLevelCeiling {
                raw = 38 + random.unit() * 19 + random.unit() * 27 + strength[group]
            }
            let level = TalentScale.level(raw, at: position)
            let age = random.integer(20...24)
            // Prospects arrive below the prime that players of their age usually grow into.
            let entry = PlayerCeiling.entryLevel(prime: level, age: age, position: position)
            let player = RosterFactory.athlete(id: 1_000_000 + year * 1000 + i, position: position, age: age, level: entry,
                                               random: &random, usedNames: &usedNames)
            var shown = player
            shown.skills = CollegeTranslation.showing(player.skills, random: &translation)
            let snaps = random.integer(160...950)
            // His college production comes from how he played there, so it carries the same gap as every read.
            let tape = school.tape(for: shown, snaps: snaps, random: &random)
            var prospect = Prospect(athlete: player, school: school.name, collegeSnaps: snaps, collegeNote: tape.note,
                                    collegeProduction: tape.production, collegeAssignments: tape.assignments)
            prospect.collegeShowing = shown.skills
            return prospect
        }
        for (i, group) in pool.enumerated() { players.append(prospect(i, group: group, random: &random)) }
        for i in coreProspects..<trackedProspects {
            players.append(prospect(i, group: drawPosition(&depth), proDay: true, random: &depth))
        }
        return players
    }
}
