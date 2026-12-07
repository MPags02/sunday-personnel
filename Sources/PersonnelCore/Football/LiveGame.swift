import Foundation

/// One play on the live game screen (#475): what was called, the figure it produced and the player to show.
/// The screen draws these as figures and faces, so nothing here is a sentence.
public struct LivePlay: Identifiable, Equatable {
    public enum Tone: String { case gain, loss, even, score, turnover, kick, flag }

    public let id: Int
    /// "Run", "Pass", "Sack", "Punt" and so on.
    public let call: String
    /// The play's number: signed yards, a kick's distance, or a short code such as "INC".
    public let figure: String
    /// What the figure counts, such as "YDS" or "YD RET". Empty when the figure is a code.
    public let unit: String
    public let tone: Tone
    /// "Touchdown", "First down", "Turnover" or "Safety".
    public let badge: String?
    public let featuredID: Int?
    public let featuredClubID: Int?
    /// The featured player's game figures that this play added to.
    public let columns: [StatColumn]
}

/// The legs of one possession, measured from the away club's goal line (0) to the home club's (100).
/// The away club drives toward 100 and the home club toward 0.
public struct LiveDrive: Identifiable, Equatable {
    public enum Result: String {
        case live = "Live", touchdown = "Touchdown", fieldGoal = "Field goal", missedKick = "Missed kick"
        case punt = "Punt", interception = "Interception", fumble = "Fumble", safety = "Safety", downs = "Downs"
        case returned = "Returned for TD", half = "End of half", regulation = "End of regulation", final = "End of game"
    }

    public struct Leg: Identifiable, Equatable {
        public enum Kind: String { case ground, air, kick, flag, giveaway }
        public let id: Int
        public let from, to: Int
        public let kind: Kind
    }

    public let id: Int
    public let offenseID: Int
    public let quarter, seconds: Int
    public internal(set) var legs: [Leg] = []
    /// Snaps from scrimmage, without kicks and penalties.
    public internal(set) var plays = 0
    /// Net yards the offense moved the ball, penalties included.
    public internal(set) var yards = 0
    public internal(set) var result = Result.live

    /// Where the offense first snapped the ball, or where the drive's kick was fielded.
    public var start: Int { (legs.first { $0.kind != .kick } ?? legs.first)?.from ?? 50 }
    public var end: Int { legs.last?.to ?? start }
}

/// The situation before the next snap.
public struct LiveSituation: Equatable {
    /// "Q1" to "Q4", "OT", or "Final".
    public let period: String
    public let clock: String
    public let final: Bool
    public let kickoff: Bool
    public let possessionID: Int?
    public let down: Int?
    /// "10" or "Goal".
    public let distance: String?
    /// The club whose side of the field the ball is on, nil at midfield, and the yard line.
    public let ballClubID: Int?
    public let ballYard: Int?
    /// The ball and the line to gain, measured from the away club's goal line.
    public let ball: Int
    public let lineToGain: Int?
}

/// One club's team figures through the revealed plays.
public struct LiveTeamLine: Equatable {
    public internal(set) var quarters: [Int] = []
    public internal(set) var points = 0
    public internal(set) var passYards = 0, rushYards = 0, sackYards = 0
    public internal(set) var firstDowns = 0, thirdDowns = 0, thirdDownsMade = 0
    public internal(set) var turnovers = 0, sacksTaken = 0, penalties = 0
    public internal(set) var possession = 0
    public internal(set) var plays = 0

    public var totalYards: Int { passYards + rushYards - sackYards }
    public var possessionClock: String { String(format: "%d:%02d", possession / 60, possession % 60) }
}

public extension GameRecord {
    func opponent(of club: Int) -> Int { club == homeID ? awayID : homeID }

    /// A spot the offense sees as yards from its own goal, measured from the away club's goal line.
    func fieldMark(_ spot: Int, offense: Int) -> Int {
        min(100, max(0, offense == awayID ? spot : 100 - spot))
    }

    func livePlay(_ play: PlayEvent) -> LivePlay {
        let offense = play.offenseID, defense = opponent(of: offense)
        func signed(_ yards: Int) -> String { yards > 0 ? "+\(yards)" : String(yards) }
        func gainTone(_ yards: Int) -> LivePlay.Tone { yards > 0 ? .gain : (yards < 0 ? .loss : .even) }
        var call = "", figure = signed(play.yards), unit = "YDS"
        var tone = gainTone(play.yards)
        var featured: (id: Int?, club: Int) = (nil, offense)
        var columns: [StatColumn] = []
        let passing: [StatColumn] = [.completions, .attempts, .passYards, .passTouchdowns, .interceptions]
        let rushing: [StatColumn] = [.rushes, .rushYards, .yardsPerCarry, .rushTouchdowns]
        let receiving: [StatColumn] = [.receptions, .targets, .receivingYards, .receivingTouchdowns]
        let defending: [StatColumn] = [.tackles, .sacks, .defensiveInterceptions, .passesDefended]

        if play.kind == .offensivePenalty || play.kind == .defensivePenalty {
            call = "Penalty"; tone = .flag
            let offender = play.preSnapFoul?.playerID ?? play.defensiveFoul?.playerID ?? play.offensivePassFoul?.offenderID
                ?? play.offensiveHolding?.block?.blockerID
            featured = (offender, play.kind == .offensivePenalty ? offense : defense)
        } else if play.spike == true {
            call = "Spike"; figure = "0"; tone = .even
            featured = (play.passerID, offense); columns = passing
        } else if let kick = play.onside {
            call = "Onside kick"; figure = String(kick.distance); unit = "YD KICK"; tone = .kick
            featured = (kick.recovererID, kick.recoveringClub)
        } else if let pass = play.pass {
            switch pass.result {
            case .caught:
                call = pass.screen != nil ? "Screen" : ((pass.targetAirYards ?? 0) + (pass.cameBackYards ?? 0) >= 20 ? "Deep pass" : "Pass")
                featured = (play.targetID ?? play.passerID, offense)
                columns = play.targetID == nil ? passing : receiving
            case .incomplete, .thrownAway:
                call = pass.result == .thrownAway ? "Throwaway" : "Pass"
                figure = "INC"; tone = .even
                unit = pass.drop == true ? "DROP" : pass.lineDeflection != nil ? "BATTED" : pass.breakupByID != nil ? "BROKEN UP" : ""
                if let defender = pass.breakupByID { featured = (defender, defense); columns = defending }
                else { featured = (play.passerID, offense); columns = passing }
            case .sacked:
                call = "Sack"; figure = signed(-abs(play.yards)); tone = .loss
                if let defender = play.defenderID { featured = (defender, defense); columns = defending }
                else { featured = (play.passerID, offense); columns = passing }
            case .scrambled:
                call = "Scramble"
                featured = (play.passerID ?? play.carrierID, offense); columns = rushing
            case .intercepted:
                call = "Interception"; figure = "INT"; tone = .turnover
                unit = play.returnYards.map { "\($0) YD RET" } ?? ""
                if let defender = play.returnerID ?? play.defenderID { featured = (defender, defense); columns = defending }
                else { featured = (play.passerID, offense); columns = passing }
            }
        } else {
            switch play.kind {
            case .punt:
                call = "Punt"; figure = String(play.yards); unit = "YD PUNT"; tone = .kick
                if play.returnYards != nil, let returner = play.returnerID {
                    featured = (returner, play.puntChart?.receivingClub ?? defense)
                    columns = [.puntReturns, .puntReturnYards, .puntReturnAverage]
                } else {
                    featured = (play.carrierID, offense); columns = [.punts, .puntAverage, .netPuntAverage]
                }
            case .kickoff:
                call = play.safetyKick == nil ? "Kickoff" : "Safety kick"; tone = .kick
                if let gain = play.returnYards, let returner = play.returnerID {
                    figure = String(gain); unit = "YD RET"
                    featured = (returner, offense); columns = [.kickReturns, .kickReturnYards, .kickReturnAverage]
                } else {
                    // A touchback, a short kick or a kick out of bounds: the receiving club starts here.
                    figure = String(play.spot); unit = "YD LINE"
                    featured = (play.kickoffPlacement?.kickerID ?? play.safetyKick?.kickerID, defense)
                }
            case .fieldGoal, .missedKick:
                call = "Field goal"; figure = String(117 - play.spot)
                unit = play.kind == .fieldGoal ? "YDS GOOD" : (play.fieldGoalBlock == nil ? "NO GOOD" : "BLOCKED")
                tone = play.kind == .fieldGoal ? .score : .loss
                if let blocker = play.fieldGoalBlock?.blockerID { featured = (blocker, defense) }
                else { featured = (play.carrierID, offense); columns = [.fieldGoals, .fieldGoalAttempts, .longestFieldGoal] }
            case .kneel:
                call = "Kneel"; featured = (play.carrierID ?? play.passerID, offense); columns = rushing
            default:
                if play.receiverMotion?.handoff == true { call = "Jet sweep" }
                else if play.sneak != nil { call = "QB sneak" }
                else if let option = play.readOption { call = option.kept ? "Option keep" : "Option" }
                else { call = play.kind == .scramble ? "Scramble" : "Run" }
                featured = (play.carrierID ?? play.passerID, offense); columns = rushing
            }
        }

        var badge: String?
        let lost = play.turnoverLostBy != nil || play.contactFumble?.lost == true
        if play.points >= 6 { badge = "Touchdown"; tone = .score }
        else if play.points == 2 && play.scoringTeam != nil { badge = "Safety"; tone = .score }
        else if lost {
            badge = "Turnover"; tone = .turnover
            if play.kind == .fumble && play.pass == nil { figure = "FUM"; unit = "" }
        } else if play.firstDown && play.kind != .kickoff { badge = "First down" }
        return LivePlay(id: play.id, call: call, figure: figure, unit: unit, tone: tone, badge: badge,
                        featuredID: featured.id, featuredClubID: featured.id == nil ? nil : featured.club, columns: columns)
    }

    /// The featured player's figures, read from this record. Reveal the record through the play first.
    func liveFigures(for play: LivePlay) -> [(label: String, value: String)] {
        guard let id = play.featuredID, let line = players[id] else { return [] }
        return play.columns.map { ($0.short, $0.text(line)) }
    }

    /// Every possession among the first `count` plays. Later plays only tell where a revealed play ended.
    func liveDrives(through count: Int) -> [LiveDrive] {
        let shown = min(max(0, count), events.count)
        var drives: [LiveDrive] = []
        for index in 0..<shown {
            let play = events[index]
            if play.kind == .kickoff || drives.last?.offenseID != play.offenseID {
                drives.append(LiveDrive(id: play.id, offenseID: play.offenseID, quarter: play.quarter, seconds: play.seconds))
            }
            let next = index + 1 < events.count ? events[index + 1] : nil
            let leg = liveLeg(play, next: next)
            var drive = drives.removeLast()
            drive.legs.append(leg)
            if leg.kind != .kick && leg.kind != .flag { drive.plays += 1 }
            if leg.kind != .kick && leg.kind != .giveaway {
                drive.yards += (leg.to - leg.from) * (play.offenseID == awayID ? 1 : -1)
            }
            drive.result = liveResult(play, next: next)
            drives.append(drive)
        }
        return drives
    }

    private func liveLeg(_ play: PlayEvent, next: PlayEvent?) -> LiveDrive.Leg {
        let offense = play.offenseID
        let from = fieldMark(play.spot, offense: offense)
        let kind: LiveDrive.Leg.Kind
        switch play.kind {
        case .kickoff, .punt, .fieldGoal, .missedKick: kind = .kick
        case .offensivePenalty, .defensivePenalty: kind = .flag
        case .interception: kind = .giveaway
        default:
            if play.turnoverLostBy != nil { kind = .giveaway }
            else { kind = play.pass != nil && [.completion, .incompletion].contains(play.kind) ? .air : .ground }
        }
        let to: Int
        if play.points >= 6, let scorer = play.scoringTeam {
            to = scorer == awayID ? 100 : 0
        } else if play.kind == .fieldGoal {
            to = offense == awayID ? 100 : 0
        } else if play.points == 2, play.scoringTeam != nil, play.scoringTeam != offense {
            to = offense == awayID ? 0 : 100
        } else if let next, next.kind != .kickoff {
            to = fieldMark(next.spot, offense: next.offenseID)
        } else {
            to = fieldMark(play.spot + play.yards, offense: offense)
        }
        return LiveDrive.Leg(id: play.id, from: from, to: to, kind: kind)
    }

    private func liveResult(_ play: PlayEvent, next: PlayEvent?) -> LiveDrive.Result {
        let offense = play.offenseID
        if play.points >= 6 { return play.scoringTeam == offense ? .touchdown : .returned }
        switch play.kind {
        case .fieldGoal: return .fieldGoal
        case .missedKick: return .missedKick
        case .punt: return .punt
        case .interception: return .interception
        default: break
        }
        if play.turnoverLostBy == offense { return .fumble }
        if play.points == 2, play.scoringTeam != nil, play.scoringTeam != offense { return .safety }
        guard let next else { return .final }
        if next.kind == .kickoff { return play.quarter >= 4 ? .regulation : .half }
        return next.offenseID == offense ? .live : .downs
    }

    /// The situation before play number `count`, or the final whistle.
    func liveSituation(through count: Int) -> LiveSituation {
        let shown = min(max(0, count), events.count)
        guard shown < events.count else {
            let ball = liveDrives(through: shown).last?.end ?? 50
            return LiveSituation(period: "Final", clock: "0:00", final: true, kickoff: false, possessionID: nil, down: nil,
                                 distance: nil, ballClubID: nil, ballYard: nil, ball: ball, lineToGain: nil)
        }
        let next = events[shown]
        let period = next.quarter > 4 ? "OT" : "Q\(next.quarter)"
        let clock = String(format: "%d:%02d", next.seconds / 60, next.seconds % 60)
        if next.kind == .kickoff {
            let kicking = next.onside?.kickingClub ?? next.safetyKick?.kickingClub ?? opponent(of: next.offenseID)
            let tee = next.safetyKick == nil ? 35 : 20
            return LiveSituation(period: period, clock: clock, final: false, kickoff: true, possessionID: kicking, down: nil,
                                 distance: nil, ballClubID: kicking, ballYard: tee,
                                 ball: fieldMark(tee, offense: kicking), lineToGain: nil)
        }
        let goalToGo = next.spot + next.toGo >= 100
        let side: Int? = next.spot == 50 ? nil : (next.spot < 50 ? next.offenseID : opponent(of: next.offenseID))
        return LiveSituation(period: period, clock: clock, final: false, kickoff: false, possessionID: next.offenseID,
                             down: next.down, distance: goalToGo ? "Goal" : String(next.toGo),
                             ballClubID: side, ballYard: next.spot <= 50 ? next.spot : 100 - next.spot,
                             ball: fieldMark(next.spot, offense: next.offenseID),
                             lineToGain: goalToGo ? nil : fieldMark(next.spot + next.toGo, offense: next.offenseID))
    }

    /// Timeouts a club has left before play number `count`: three a half, two in overtime.
    func liveTimeouts(for club: Int, through count: Int) -> Int {
        let shown = min(max(0, count), events.count)
        guard let quarter = (shown < events.count ? events[shown] : events.last)?.quarter else { return 3 }
        func half(_ quarter: Int) -> Int { quarter <= 2 ? 1 : (quarter <= 4 ? 2 : 3) }
        let used = events.prefix(shown).filter { half($0.quarter) == half(quarter) && $0.timeoutTeam == club }.count
        return max(0, (quarter > 4 ? 2 : 3) - used)
    }

    /// A club's team figures over the first `count` plays, from the same plays the box score counts.
    func liveTeamLine(for club: Int, through count: Int) -> LiveTeamLine {
        let shown = min(max(0, count), events.count)
        var line = LiveTeamLine()
        for index in 0..<shown {
            let play = events[index]
            let scored = play.points(for: club)
            if scored > 0 {
                let slot = min(play.quarter, 5) - 1
                while line.quarters.count <= slot { line.quarters.append(0) }
                line.quarters[slot] += scored
                line.points += scored
            }
            line.turnovers += BoxStat.turnovers.contribution(play, for: club) ?? 0
            line.penalties += BoxStat.penalties.contribution(play, for: club) ?? 0
            guard play.offenseID == club else { continue }
            line.passYards += BoxStat.passing.contribution(play, for: club) ?? 0
            line.rushYards += BoxStat.rushing.contribution(play, for: club) ?? 0
            line.firstDowns += BoxStat.firstDowns.contribution(play, for: club) ?? 0
            if play.kind == .sack { line.sacksTaken += 1; line.sackYards += abs(play.yards) }
            let snap = [PlayKind.run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel].contains(play.kind)
            if snap {
                line.plays += 1
                if play.down == 3 {
                    line.thirdDowns += 1
                    if BoxStat.firstDowns.contribution(play, for: club) != nil { line.thirdDownsMade += 1 }
                }
            }
            if index + 1 < events.count, events[index + 1].quarter == play.quarter {
                line.possession += max(0, play.seconds - events[index + 1].seconds)
            } else {
                line.possession += play.seconds
            }
        }
        let periods = shown < events.count ? events[shown].quarter : (events.last?.quarter ?? 4)
        while line.quarters.count < min(max(periods, 4), 5) { line.quarters.append(0) }
        return line
    }

    /// A club's leader in each stat group so far, most productive first within a group. Reveal the record first.
    func liveLeaders(for club: Int) -> [(group: StatGroup, playerID: Int)] {
        let ids = participants(for: club)
        func leader(_ group: StatGroup, _ score: (PlayerLine) -> Int) -> (group: StatGroup, playerID: Int)? {
            let filed = ids.filter { players[$0].map(group.includes) == true }
            guard let best = filed.max(by: { a, b in
                let first = score(players[a]!), second = score(players[b]!)
                return first == second ? a > b : first < second
            }) else { return nil }
            return (group, best)
        }
        return [leader(.passing) { $0.passYards * 100 + $0.attempts },
                leader(.rushing) { $0.rushYards * 100 + $0.rushes },
                leader(.receiving) { $0.receivingYards * 100 + $0.catches },
                leader(.defense) { $0.tackleCount * 100 + Int($0.defensiveSacks * 200) + ($0.interceptionsMade ?? 0) * 300 }]
            .compactMap { $0 }
    }
}
