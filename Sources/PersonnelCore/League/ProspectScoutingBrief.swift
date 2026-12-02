import Foundation

public struct ProspectScoutingBrief: Encodable, Equatable {
    public let role: String
    public var takeaway: String
    public var strength, concern, question: String?
    public var source: String
}

private struct ProtectionDrill {
    let strong: Bool
    let projection, drill, detail: String

    init?(rating: ScoutedRating, skill: PersonnelSkill, offset: Double, position: Position) {
        guard let low = rating.low, let high = rating.high else { return nil }
        let benchmark = 66 - Int(offset)
        guard low > benchmark || high < benchmark else { return nil }
        strong = low > benchmark
        if skill == .speed {
            projection = strong ? "Has the feet to mirror a wide rusher." : "Speed off the edge could give him trouble."
            drill = strong ? "Quick feet" : "Slow feet"
        } else {
            if position == .ot {
                projection = strong ? "Can hold his ground against a tight rush." : "A tight rush could drive him back."
            } else {
                projection = strong ? "Can anchor against inside power." : "An inside power rush could move him."
            }
            drill = strong ? "Strong anchor" : "Weak anchor"
        }
        detail = projection + " Workout · \(rating.label.lowercased()) \(low)–\(high)"
    }
}

private extension PlayerRole {
    func quickRead(for skill: PersonnelSkill, strength: Bool) -> String {
        let primary: (String, String), supporting: (String, String)
        switch name {
        case "Vertical passer":
            primary = ("Has the arm to throw deep.", "Deep throws may fall short.")
            supporting = ("Places the deep ball well.", "Deep accuracy is a concern.")
        case "Timing passer":
            primary = ("Spots the early throw.", "Can miss the early throw.")
            supporting = ("Puts quick throws on target.", "Quick throws can miss the mark.")
        case "Field stretcher":
            primary = ("Gets behind the defense.", "May struggle to get behind defenders.")
            supporting = ("Gets a clean release downfield.", "Can get held up at the line.")
        case "Possession receiver":
            primary = ("Has reliable hands underneath.", "His hands are a concern.")
            supporting = ("Gets open underneath.", "May struggle to find space underneath.")
        case "In-line blocker":
            primary = ("Can slow an outside rusher.", "May struggle to slow an outside rusher.")
            supporting = ("Times his blocking help well.", "Can arrive late to help block.")
        case "Receiving tight end":
            primary = ("Gives his quarterback safe hands.", "His hands are a concern.")
            supporting = ("Gets open against linebackers.", "Linebackers can stay with him.")
        case "Zone runner":
            primary = ("Times his cut well.", "Can mistime the cutback.")
            supporting = ("Has the speed to get outside.", "May struggle to reach the edge.")
        case "Power runner":
            primary = ("Runs through contact inside.", "Contact can stop him inside.")
            supporting = ("Hits the first opening inside.", "Can miss the first opening inside.")
        case "Pass protector":
            primary = ("Holds up alone as a pass blocker.", "May need help in pass protection.")
            supporting = ("Spots pressure on his own.", "Can miss an incoming rusher.")
        case "Movement blocker":
            primary = ("Reaches his man on outside runs.", "Can arrive late on outside runs.")
            supporting = ("Keeps the running lane open.", "May struggle to keep the lane open.")
        case "Pass rusher":
            primary = ("Beats blockers without help.", "May struggle against a single blocker.")
            supporting = ("Closes quickly on the quarterback.", "Can be slow to reach the quarterback.")
        case "Run defender":
            primary = ("Holds his ground against the run.", "Can lose his gap against the run.")
            supporting = ("Reads where the run is going.", "Can be late to read the run.")
        case "Man coverage":
            primary = ("Has the speed to stay with receivers.", "Receivers can run away from him.")
            supporting = ("Stays with receivers through turns.", "Can lose receivers through turns.")
        case "Zone coverage":
            primary = ("Spots routes entering his zone.", "Can be late to recognize a route.")
            supporting = ("Passes receivers off cleanly.", "Can lose a receiver between zones.")
        case "Run-fit linebacker":
            primary = ("Meets the runner early.", "Can arrive late to the running lane.")
            supporting = ("Has the strength for first contact.", "May need help finishing tackles.")
        case "Long-range kicker":
            primary = ("Has the leg for long kicks.", "Long kicks may fall short.")
            supporting = ("Keeps long kicks on line.", "Long kicks can drift wide.")
        case "Placement kicker":
            primary = ("Strikes shorter kicks cleanly.", "Can mishit shorter kicks.")
            supporting = ("Adjusts well on shorter kicks.", "May struggle to adjust his approach.")
        case "Distance punter":
            primary = ("Has the leg to punt deep.", "May struggle to punt deep.")
            supporting = ("Strikes deep punts consistently.", "His deep punts can be uneven.")
        case "Directional punter":
            primary = ("Places punts near the sideline.", "Can miss his spot near the sideline.")
            supporting = ("Spots the safer sideline target.", "Can choose a poor sideline target.")
        default:
            return strength ? "Shows promise in this role." : "This role may be a difficult fit."
        }
        let cue = contribution(of: skill) == 0.60 || (chartsRunFits && skill == .awareness) ? primary : supporting
        return strength ? cue.0 : cue.1
    }

    /// Translate measured role skills into the projected assignment, not an uncharted play result.
    func projectedJob(for skill: PersonnelSkill) -> String {
        let cues: (String, String)
        switch name {
        case "Vertical passer": cues = ("drive the ball downfield", "place the ball on deep throws")
        case "Timing passer": cues = ("find the first throwing window", "locate a throw on the first break")
        case "Field stretcher": cues = ("separate downfield with speed", "win the release on vertical routes")
        case "Possession receiver": cues = ("finish catches underneath", "find space beneath the coverage")
        case "In-line blocker": cues = ("hold the edge on a chip", "time the chip before releasing")
        case "Receiving tight end": cues = ("finish outlet catches", "separate from underneath coverage")
        case "Zone runner": cues = ("time the cut behind a zone block", "reach the edge on outside zone")
        case "Power runner": cues = ("run through contact inside", "hit the first inside crease")
        case "Pass protector": cues = ("hold up alone in pass protection", "identify pressure without help")
        case "Movement blocker": cues = ("reach the defender on a stretch run", "seal the lane after the reach")
        case "Pass rusher": cues = ("beat a single pass blocker", "close the distance to the quarterback")
        case "Run defender": cues = ("hold the gap against the run", "read where the run is headed")
        case "Man coverage": cues = ("carry a receiver in man coverage", "stay in phase through the break")
        case "Zone coverage": cues = ("recognize routes entering his zone", "pass off a receiver in zone")
        case "Run-fit linebacker": return skill == .awareness ? "meet the runner at the expected depth" : "finish first contact in the run fit"
        case "Long-range kicker": cues = ("reach the uprights from 48+ yards", "control the kick from distance")
        case "Placement kicker": cues = ("repeat his strike inside 48 yards", "adjust his approach on placement kicks")
        case "Distance punter": cues = ("drive an open-field punt", "repeat his strike on distance punts")
        case "Directional punter": cues = ("place a punt near the sideline", "choose a boundary target")
        default:
            let text = assignment.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return text.prefix(1).lowercased() + String(text.dropFirst())
        }
        return contribution(of: skill) == 0.60 ? cues.0 : cues.1
    }
}

public extension Prospect {
    /// Film study covers one role. Name the missing role when the staff has studied him in another.
    private func missingFilmNote(for role: PlayerRole) -> String {
        visits.contains { $0.method == .film } ? "No \(role.name) film study yet." : "No film study yet."
    }

    func scoutingBrief(for role: PlayerRole, observer: Int) -> ProspectScoutingBrief {
        let file = assignment(for: role)
        if role.chartsBackfieldProtection {
            let visit = visits.last { $0.method == .film && $0.roleName == role.name }
            guard let tape = file?.backfieldProtection, tape.assignments > 0, let visit else {
                let available = file?.backfieldProtection?.assignments
                let source = available.map { "\(school) · \($0) assigned pickups on film" }
                    ?? "\(school) · No college protection chart on file"
                return .init(role: role.name,
                             takeaway: (available ?? 0) > 0 ? missingFilmNote(for: role) : "No college pickups to evaluate.",
                             question: "Can he get in front of the rusher?", source: source)
            }
            let detail = "\(tape.finding) \(tape.protectionSnaps) pass-protection snaps."
            let read = tape.assessment
            return .init(role: role.name, takeaway: read.rawValue,
                         strength: read == .strong ? "Met more assigned rushers than expected against this competition." : nil,
                         concern: read == .concern ? "Missed more assigned rushers than expected against this competition." : nil,
                         question: read == .mixed || read == .sparse ? "Can he handle a larger protection role?" : nil,
                         source: "\(detail) · \(visit.source) · \(visit.dateLabel)")
        }
        let measurements = PersonnelSkill.report(at: athlete.position).filter { role.contribution(of: $0.0) > 0 }
        let relevant = visits.filter { visit in
            if visit.method == .film { return visit.roleName == role.name }
            return measurements.contains { visit.method.evidenceWeight(for: $0.0) > 0 }
        }
        let studied = relevant.last { $0.method == .film }
        let inventory = file.map { "\($0.reps) \($0.unit) available" } ?? "No assignment sample filed"
        let assignment = role.assignment.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let roleQuestion = "Can he " + assignment.prefix(1).lowercased() + String(assignment.dropFirst()) + "?"
        var brief = ProspectScoutingBrief(role: role.name, takeaway: missingFilmNote(for: role), question: roleQuestion, source: "\(school) · \(inventory)")
        let generalVisit = visits.last { $0.method != .film }
        if studied == nil, let visit = generalVisit {
            if visit.method == .workout {
                brief.takeaway = "Workout · " + visit.finding
            } else {
                brief.takeaway = ScoutInterviewResponse(rawValue: visit.finding)?.takeaway ?? "Interview filed. Check his game film."
            }
            brief.source = "\(visit.method.rawValue) · \(visit.source) · \(visit.dateLabel)"
        }
        guard !relevant.isEmpty else { return brief }

        let ratings = individualRatings(observer: observer, using: relevant)
        // A workout or interview can tip the projection even when the film alone is inconclusive.
        let checks = relevant.filter { $0.method != .film }
        let filmRatings = studied.flatMap { checks.isEmpty ? nil : individualRatings(observer: observer, using: [$0]) }
        let testingRatings = filmRatings == nil ? [] : individualRatings(observer: observer, using: checks)
        typealias Finding = (bound: Int, text: String, takeaway: String, short: String, skill: PersonnelSkill, observedOnFilm: Bool)
        var best: Finding?, risk: Finding?
        var unmeasured: String?, unresolved: String?
        for (skill, label) in measurements {
            guard let rating = ratings.first(where: { $0.id == skill.rawValue }),
                  let low = rating.low, let high = rating.high else {
                if unmeasured == nil { unmeasured = label }
                continue
            }
            let job = role.projectedJob(for: skill)
            var evidence = "\(label.lowercased()) \(low)–\(high)"
            var enoughFilm = true
            if studied != nil, let file, file.reps > 0 {
                if skill == .hands, file.chartsReceivingHands {
                    evidence = file.receiving?.finding ?? "catchable throws uncharted"
                    enoughFilm = (file.receiving?.catchable ?? 0) >= 8
                } else if let tape = file.linebackerRuns, skill == .awareness, tape.contacts > 0 {
                    evidence = "\(tape.early)/\(tape.contacts) contacts by the expected depth"
                    enoughFilm = tape.contacts >= 8
                } else if file.linebackerRuns == nil {
                    let wins = role.contribution(of: skill) == 0.60 ? file.primaryWins : file.supportingWins
                    evidence = "\(wins)/\(file.reps) \(file.unit) graded positively for \(label.lowercased())"
                    enoughFilm = file.reps >= 8
                }
            }
            // A range that crosses the neutral role benchmark cannot support a directional label.
            func finding(strength: Bool) -> Finding {
                let bound = strength ? low : high
                let claim = strength ? "Projects to \(job)" : "May struggle to \(job)"
                let observed = role.quickRead(for: skill, strength: strength)
                let filmClaim = (bound, "\(claim) · \(evidence)", observed, observed, skill, true)
                guard let filmRatings,
                      let check = checks.first(where: { $0.method.evidenceWeight(for: skill) > 0 }),
                      let test = testingRatings.first(where: { $0.id == skill.rawValue }),
                      let testLow = test.low, let testHigh = test.high else { return filmClaim }
                let tape = filmRatings.first { $0.id == skill.rawValue }
                let confirmed = strength ? (tape?.low ?? 66) > 66 : (tape?.high ?? 66) < 66
                if confirmed { return filmClaim }
                let method = check.method == .interview ? "interview" : "workout"
                let detail = "\(claim) · \(method) \(label.lowercased()) \(testLow)–\(testHigh)"
                    + (tape?.low == nil ? "" : " · \(evidence)")
                let opposed = strength ? (tape?.high ?? 66) < 66 : (tape?.low ?? 66) > 66
                let read, short: String
                if opposed {
                    read = "Film and \(method) disagree on his \(label.lowercased())."
                    short = "Scouts disagree on his \(label.lowercased())."
                } else if strength && testLow > 66 {
                    read = "His \(method) suggests he can \(job)."
                    short = "\(method.capitalized) favors his \(label.lowercased())."
                } else if strength {
                    read = "Scouts project him to \(job)."
                    short = "Scouts like his \(label.lowercased())."
                } else {
                    read = "Can he \(job)?"
                    short = "Check his \(label.lowercased())."
                }
                return (bound, detail, read, short, skill, false)
            }
            if enoughFilm, low > max(66, best?.bound ?? 66) { best = finding(strength: true) }
            if enoughFilm, high < min(66, risk?.bound ?? 66) { risk = finding(strength: false) }
            if unresolved == nil, !enoughFilm || (low <= 66 && high >= 66) { unresolved = "Can he \(job)? \(evidence)." }
        }
        if studied != nil {
            if let best, let risk { brief.takeaway = best.short + " " + risk.short }
            else if let point = best ?? risk { brief.takeaway = point.takeaway }
            else {
                switch role.name {
                case "Long-range kicker": brief.takeaway = "Can he make long field goals?"
                case "Placement kicker": brief.takeaway = "Can he make the shorter kicks reliably?"
                case "Run-fit linebacker": brief.takeaway = "Can he meet the runner in time?"
                default:
                    let primary = measurements.max { role.contribution(of: $0.0) < role.contribution(of: $1.0) }
                    brief.takeaway = primary.map { "Can he \(role.projectedJob(for: $0.0))?" } ?? "What will his next game show?"
                }
            }
        }
        brief.strength = best?.text
        brief.concern = risk?.text
        if studied == nil {
            brief.question = roleQuestion
        } else if role.chartsRunFits, unmeasured != nil {
            brief.question = "Can he wrap up the runner when he fills the gap?"
        } else if let unmeasured {
            brief.question = "How does his \(unmeasured.lowercased()) hold up in this role?"
        } else if [.ot, .og, .c].contains(athlete.position), role.name == "Pass protector" {
            brief.question = "How often did a lost set lead to a sack?"
        } else if risk != nil {
            brief.question = nil
        } else if let unresolved {
            brief.question = unresolved
        }
        // Workout and interview may have contributed to the ranges even when film is available.
        var protectionWorkout: ScoutVisit?
        let traits = role.protectionWorkout(at: athlete.position)
        if studied != nil, !traits.isEmpty, let workout = visits.last(where: { $0.method == .workout }) {
            let testing = individualRatings(observer: observer, using: [workout])
            let drills = traits.compactMap { trait -> ProtectionDrill? in
                guard let rating = testing.first(where: { $0.id == trait.skill.rawValue }) else { return nil }
                return ProtectionDrill(rating: rating, skill: trait.skill, offset: trait.offset, position: athlete.position)
            }
            if let first = drills.first {
                protectionWorkout = workout
                let opposing = drills.first { $0.strong != first.strong }
                let findings = [first, opposing].compactMap { $0 }
                if file?.limitedSoloSets == true {
                    let drill = first.drill + (opposing.map { " but " + $0.drill.lowercased() } ?? "")
                    brief.takeaway = drill + " in drills. Few solo pass sets on film."
                    brief.question = "How does he hold up on more solo sets?"
                } else if opposing != nil {
                    brief.takeaway = findings.map(\.projection).joined(separator: " ")
                } else {
                    // Prefer the contrasting cue when his film and workout point in different directions.
                    let useStrength = best != nil && (!first.strong || risk == nil)
                    let film = useStrength ? best : risk
                    let cue = film.map { cue in
                        cue.skill == .technique && cue.observedOnFilm ?
                            (useStrength ? "Uses his hands well." : "His hands need work.") : cue.short
                    }
                    brief.takeaway = [cue, first.projection].compactMap { $0 }.joined(separator: " ")
                }
                for finding in findings {
                    if finding.strong { brief.strength = finding.detail } else { brief.concern = finding.detail }
                }
            }
        }
        if studied != nil, protectionWorkout == nil, file?.limitedSoloSets == true {
            brief.takeaway = "Few solo pass sets on film."
        }
        let sources = visits.filter { visit in
            relevant.contains(visit) || visit == protectionWorkout || (studied == nil && visit == generalVisit)
        }
        brief.source = sources.map { "\($0.method.rawValue) · \($0.source) · \($0.dateLabel)" }.joined(separator: "\n")
        return brief
    }
}
