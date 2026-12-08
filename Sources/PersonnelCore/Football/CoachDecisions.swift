import Foundation

/// What a head coach's game management looked like in one game (#489), read from the plays already recorded.
public struct CoachDecisions: Equatable {
    /// Fourth downs the offense faced, and those on which it kept its offense on the field.
    public var fourthDowns = 0, wentForIt = 0, converted = 0
    /// Timeouts spent before an ordinary snap because the play clock was running out.
    public var playClockTimeouts = 0
    public var timeouts = 0
    public var twoPointTries = 0

    public static func + (a: CoachDecisions, b: CoachDecisions) -> CoachDecisions {
        CoachDecisions(fourthDowns: a.fourthDowns + b.fourthDowns, wentForIt: a.wentForIt + b.wentForIt,
                       converted: a.converted + b.converted, playClockTimeouts: a.playClockTimeouts + b.playClockTimeouts,
                       timeouts: a.timeouts + b.timeouts, twoPointTries: a.twoPointTries + b.twoPointTries)
    }

    public var fourthDownLine: String {
        guard wentForIt > 0 else { return "Kicked or punted on all \(fourthDowns) fourth downs" }
        return "Went for \(wentForIt) of \(fourthDowns) fourth downs, converted \(converted)"
    }

    public var timeoutLine: String {
        guard playClockTimeouts > 0 else { return "No timeouts lost to the play clock" }
        return "\(playClockTimeouts) of \(timeouts) timeouts lost to the play clock"
    }

    public var summary: String { fourthDownLine + " · " + timeoutLine }
}

public extension PlayEvent {
    /// The offense stopped the clock before an ordinary snap. A timeout to set up a closing kick comes inside 40 seconds.
    var isPlayClockTimeout: Bool {
        guard let clock = timeoutClock else { return false }
        return timeoutTeam == offenseID && clock > 40
    }

    /// A fourth down on which the offense snapped the ball to gain the line.
    var isFourthDownTry: Bool {
        down == 4 && ![.punt, .fieldGoal, .missedKick, .kickoff, .kneel, .offensivePenalty, .defensivePenalty].contains(kind)
            && spike != true
    }
}

public extension GameRecord {
    func coachDecisions(for club: Int) -> CoachDecisions {
        var decisions = CoachDecisions()
        for play in events {
            if play.timeoutTeam == club {
                decisions.timeouts += 1
                if play.isPlayClockTimeout { decisions.playClockTimeouts += 1 }
            }
            if play.scoringTeam == club, play.tryCall?.goForTwo == true { decisions.twoPointTries += 1 }
            guard play.offenseID == club, play.down == 4, play.kind != .kickoff,
                  play.kind != .offensivePenalty, play.kind != .defensivePenalty else { continue }
            decisions.fourthDowns += 1
            if play.isFourthDownTry {
                decisions.wentForIt += 1
                if play.firstDown || (play.points >= 6 && play.scoringTeam == club) { decisions.converted += 1 }
            }
        }
        return decisions
    }
}
