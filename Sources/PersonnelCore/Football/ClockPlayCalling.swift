import Foundation

extension StaffPlan {
    /// The receiving coach can buy a possession before halftime if there is enough time to use it.
    func stopBeforePunt(secondsAtWhistle: Int, expectedStart: Double, kicker: Placekicking,
                        margin: Int, opponentTimeouts: Int) -> Bool {
        let yardsToKick = max(0, 117 - Double(kicker.range) - expectedStart)
        let timeForPunt = 8.0
        let timeForDrive = 5 + yardsToKick * 0.29 + (1 - aggression) * 6
        // When protecting a lead, a short possession pinned deep can leave the opponent one more drive.
        let secondPuntRisk = min(1, Double(max(0, margin)) / 10) * max(0, 28 - expectedStart)
            * (0.30 + 0.20 * Double(opponentTimeouts))
        return Double(secondsAtWhistle) >= timeForPunt + timeForDrive + secondPuntRisk
    }

    /// A field goal while down four to six only helps if a defensive stop leaves time for another kick.
    func needsTouchdownOnThisDrive(quarter: Int, seconds: Int, margin: Int, down: Int, toGo: Int, timeouts: Int) -> Bool {
        guard quarter >= 4, seconds <= 120, (-8 ... -4).contains(margin) else { return false }
        guard quarter == 4, margin >= -6, down == 4, seconds > 70,
              toGo >= 15 + Int(aggression * 5) else { return true }
        return OnsideKick.shouldDeclare(quarter: quarter, seconds: seconds - 7, deficit: -margin - 3,
                                         timeouts: timeouts, aggression: aggression)
    }

    /// Down nine through eleven, either scoring order can still tie or win the game.
    func kickBeforeLastPossession(quarter: Int, seconds: Int, margin: Int, down: Int, toGo: Int, spot: Int,
                                  timeouts: Int, kicker: Athlete, draw: Double) -> Bool? {
        guard quarter == 4, (-11 ... -9).contains(margin), (9...180).contains(seconds) else { return nil }
        let distance = 117 - spot
        let ability = Placekicking(kicker)
        let reserve = ability.range - distance
        guard reserve >= 0 else { return down == 4 && spot >= 50 ? false : nil }

        let toGoal = 100 - spot
        let fringe = Double(max(0, 6 - reserve))
        let confidence = ability.confidence - fringe * 0.055
        // Allow time for the kick, a recovery and another scoring drive. Timeouts let
        // the coach spend more of the remaining clock trying for this touchdown.
        let timeBudget = 16 + Double(toGoal) * 0.68 + Double(min(18, toGo)) * 0.7
            + 12 * (1 - aggression) - 4 * Double(timeouts) + 12 * confidence
        if down < 4 {
            guard toGoal > 3 || seconds < 16 else { return false }
            if Double(seconds) < timeBudget {
                // One quick end-zone throw is attractive when the next kick still leaves time.
                let useAnotherSnap = toGoal <= 16 || toGo <= 4 ? 0.35 : 0.14
                return seconds <= 18 || draw >= useAnotherSnap + (aggression - 0.5) * 0.16
            }
            let postKickMargin = -margin - 3
            let canKickDeep = !OnsideKick.shouldDeclare(quarter: quarter, seconds: seconds - 5,
                deficit: postKickMargin, timeouts: timeouts, aggression: aggression)
            let nextKickNeedsRecovery = OnsideKick.shouldDeclare(quarter: quarter, seconds: max(1, seconds - 28),
                deficit: postKickMargin, timeouts: timeouts, aggression: aggression)
            let longSeries = toGo >= 8 && toGoal >= 16
            guard canKickDeep && longSeries else { return false }
            let stall = 0.025 + Double(down - 1) * 0.035 + confidence * 0.10
            return draw < stall * (nextKickNeedsRecovery ? 2.0 : 0.30)
        }
        // With time and a short conversion, a staff may keep a promising drive alive.
        let shortYardage = max(0, 4 - toGo)
        let keepDrive = Double(shortYardage) * 0.18 + max(0, Double(14 - toGoal)) * 0.032
            + (aggression - 0.5) * 0.34 - confidence
        return Double(seconds) < timeBudget || draw >= max(0, min(0.94, keepDrive))
    }

    /// How often NFL offenses dropped back by down and distance (1 to 16 or more to go) in the first three quarters
    /// of a game within one score, outside the last two minutes of the half. nflverse play-by-play 2021-25, regular
    /// season, kneels and spikes left out, scrambles counted as dropbacks. Fourth down follows third down past two yards
    /// (few NFL snaps); sparse first-down cells from 11 to 14 to go are interpolated.
    static let situationPassRates: [[Double]] = [
        [0.21, 0.29, 0.26, 0.25, 0.34, 0.32, 0.26, 0.32, 0.32, 0.46, 0.50, 0.55, 0.58, 0.60, 0.61, 0.75],
        [0.23, 0.31, 0.36, 0.42, 0.49, 0.57, 0.65, 0.70, 0.75, 0.60, 0.78, 0.82, 0.81, 0.83, 0.86, 0.81],
        [0.23, 0.62, 0.80, 0.90, 0.94, 0.95, 0.97, 0.97, 0.97, 0.97, 0.97, 0.96, 0.95, 0.94, 0.91, 0.86],
        [0.24, 0.77, 0.90, 0.94, 0.94, 0.95, 0.97, 0.97, 0.97, 0.97, 0.97, 0.96, 0.95, 0.94, 0.91, 0.86],
    ]

    /// The same in the last two minutes of the first half, by down and 1-2, 3-6, 7-9, 10 and 11 or more to go.
    static let twoMinutePassRates: [[Double]] = [
        [0.44, 0.58, 0.55, 0.80, 0.85],
        [0.65, 0.81, 0.82, 0.88, 0.87],
        [0.50, 0.92, 0.94, 0.91, 0.83],
        [0.50, 0.95, 0.91, 0.91, 0.83],
    ]

    /// The league's dropback rate in those snaps. A system's own pass rate is read against it.
    static let leaguePassRate = 0.57

    /// The coordinator's call before score and clock: the NFL's situational lean, shifted by how much more or less his
    /// system throws than the league (#372). Measured on the log-odds scale so a run-first staff still throws on third
    /// and long and a spread staff still runs on second and one.
    func situationalPassRate(quarter: Int, seconds: Int, down: Int, distance: Int) -> Double {
        let row = min(4, max(1, down)) - 1, yards = min(16, max(1, distance))
        let league: Double
        if quarter == 2 && seconds <= 120 {
            let bucket = yards <= 2 ? 0 : yards <= 6 ? 1 : yards <= 9 ? 2 : yards == 10 ? 3 : 4
            league = Self.twoMinutePassRates[row][bucket]
        } else {
            league = Self.situationPassRates[row][yards - 1]
        }
        func logit(_ p: Double) -> Double { log(p / (1 - p)) }
        let shift = logit(offense.passRate) - logit(Self.leaguePassRate)
        return 1 / (1 + exp(-(logit(league) + shift)))
    }

    /// The coordinator leans away from a running game that keeps failing in this game, and toward one that works (#474).
    func leaned(_ rate: Double, by runForm: RunForm) -> Double {
        let lean = RunGameForm.passLean(runForm, adaptation: adaptation)
        guard lean != 0 else { return rate }
        return 1 / (1 + exp(-(log(rate / (1 - rate)) + lean)))
    }

    func passCallRate(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int,
                      trailingTimeouts: Int, shortCall: ShortYardageCall? = nil, withinKickRange: Bool = false,
                      spot: Int = 50, runForm: RunForm = RunForm()) -> Double {
        let usual = shortCall?.passRate
            ?? leaned(situationalPassRate(quarter: quarter, seconds: seconds, down: down, distance: distance), by: runForm)
        // Backed up, a sack can be a safety. The clock and score below can still overrule the caution.
        let base = max(0, usual - BackedUpCall.passReduction(spot: spot, down: down, distance: distance,
                                                             aggression: aggression))
        if quarter >= 5 { return base + (seconds <= 120 && margin < 0 ? 0.21 : 0) }
        guard quarter >= 3 && margin != 0 else { return base }

        // The chasing team's timeouts stretch the clock on either side of possession.
        let remaining = Double(seconds + (quarter == 3 ? 900 : 0) + 12 * trailingTimeouts)
        let multipleScores = abs(margin) > 8
        let response = 0.93 + 0.10 * ((adaptation ?? 0.5) - 0.5)
        if margin < 0 {
            let urgency = exp(-remaining / (multipleScores ? 770 : 230))
            var clockPressure = 1.0
            if let shortCall, quarter == 4 {
                clockPressure = shortCall.underCenter ? 0.10 : (trailingTimeouts > 0 ? 0.32 : 0.85)
                if withinKickRange && margin >= -3 && (trailingTimeouts > 0 || seconds >= 45) { clockPressure *= 0.30 }
            }
            return base + (1 - base) * response * urgency * clockPressure
        }

        // With the lead, converting third and long can keep the opponent off the field.
        let conversion = down >= 3 && distance >= 4 ? 0.52 : 1.0
        // Three or four scoring possessions buy a coach time to lean on the run
        // earlier. Once either lead can be run out, the game clocks converge.
        let additionalScores = max(0, min(2, (margin - 1) / 8 - 1))
        let timeToProtect = (multipleScores ? 650.0 : 285.0)
            + 250 * Double(additionalScores) * min(1, remaining / 900)
        let urgency = exp(-remaining / timeToProtect)
        return base * (1 - conversion * response * urgency)
    }
}

enum GameClockTiming {
    /// Allow the down to finish. An explosive gain takes longer to pursue than a short tackle.
    static func liveSeconds(on play: PlayEvent, draw: Int) -> Int {
        let boundary = play.ranOutOfBounds == true ? 1 : 0
        switch play.kind {
        case .kneel: return 1
        case .run: return [3, 3, 4, 4, 5, 6][draw] + max(0, play.yards - 6) / 7 + boundary
        case .completion: return [3, 4, 5, 5, 6, 7][draw] + max(0, play.yards - 8) / 8 + boundary
        case .incompletion: return [3, 3, 4, 5, 6, 7][draw]
        case .sack: return [3, 4, 4, 5, 6, 7][draw]
        case .scramble: return [5, 5, 6, 7, 8, 8][draw] + max(0, play.yards - 6) / 7 + boundary
        default: return draw + 4
        }
    }

    static func sidelineStopsClock(quarter: Int, atWhistle: Int) -> Bool {
        (quarter == 2 && atWhistle <= 120) || (quarter >= 4 && atWhistle <= 300)
    }

    /// Time taken by an offense that stays on a running clock, from whistle to the next snap. `chasing` marks an
    /// offense that must beat the clock without trailing, as in a tied regular-season overtime (#375).
    static func runoff(quarter: Int, atWhistle: Int, margin: Int, kneeling: Bool, chasing: Bool = false, draw: Double) -> Int {
        if kneeling { return seconds(in: 38...40, draw: draw) }
        if quarter >= 4 && margin > 0 && atWhistle <= 300 {
            return seconds(in: atWhistle <= 120 ? 35...40 : 28...40, draw: draw)
        }

        var fastShare = 0.12
        var fast = 17...30
        var huddle = 30...40
        let twoMinuteDrive = atWhistle <= 120 && (quarter == 2 || (quarter >= 4 && margin <= 0))
        if twoMinuteDrive {
            if atWhistle <= 60 {
                fastShare = 0.90
                fast = quarter == 2 ? 9...21 : 7...18
            } else {
                fastShare = quarter >= 4 && (margin < 0 || chasing) ? 0.80 : 0.65
                fast = quarter == 2 ? 15...28 : 12...24
            }
        } else if quarter >= 4 && margin < 0 {
            let drivesNeeded = min(3, (-margin + 7) / 8)
            let secondsPerScore = atWhistle / drivesNeeded
            fastShare = min(0.70, max(0.12, Double(560 - secondsPerScore) / 700))
            if atWhistle <= 300 {
                fast = 12...25
                huddle = 27...38
            }
        }

        return draw < fastShare
            ? seconds(in: fast, draw: draw / fastShare)
            : seconds(in: huddle, draw: (draw - fastShare) / (1 - fastShare))
    }

    /// The runoff an offense expects from a whistle to its next snap on a running clock: the mean of `runoff`.
    static func expectedRunoff(quarter: Int, atWhistle: Int, margin: Int) -> Double {
        let draws = 40
        let total = (0..<draws).reduce(0) {
            $0 + runoff(quarter: quarter, atWhistle: atWhistle, margin: margin, kneeling: false,
                        draw: (Double($1) + 0.5) / Double(draws))
        }
        return Double(total) / Double(draws)
    }

    private static func seconds(in range: ClosedRange<Int>, draw: Double) -> Int {
        min(range.upperBound, range.lowerBound + Int(draw * Double(range.count)))
    }
}
