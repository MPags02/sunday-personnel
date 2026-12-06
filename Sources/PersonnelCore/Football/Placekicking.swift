import Foundation

/// The staff's practiced field-goal range and accuracy from a hold. Kickoffs and punts are different duties.
struct Placekicking {
    enum Experience { case specialist, dualSpecialist, practiced, emergency }
    let experience: Experience
    let range: Int
    let extraPoint: Double
    private let technique: Double
    private let power: Double

    init(_ player: Athlete) {
        technique = player.skills.technique
        power = player.skills.power
        if player.position == .k {
            experience = .specialist
            extraPoint = chance(0.94 + (player.skills.technique - 65) * 0.002)
            range = Self.practicedRange(technique: player.skills.technique, power: player.skills.power)
            return
        }

        // A separate, repeatable player trait keeps a punter's placement work distinct from punt technique.
        // Existing players get the same profile across reloads, trades and age-related changes.
        let identity = player.name.utf8.reduce(UInt64(bitPattern: Int64(player.id)) ^ 0xee5b711e) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        var profile = RandomSource(seed: identity)
        let background = profile.unit(), touch = profile.unit(), leg = (player.skills.power - 65) / 10
        if player.position == .p && background < 0.10 {
            experience = .dualSpecialist
            extraPoint = 0.82 + 0.08 * touch
            range = Int(48 + touch * 5 + leg)
        } else if background < (player.position == .p ? 0.60 : 0.008) {
            experience = .practiced
            extraPoint = 0.56 + 0.18 * touch
            range = Int(35 + touch * 8 + leg)
        } else {
            experience = .emergency
            let punter = player.position == .p
            extraPoint = (punter ? 0.32 : 0.13) + 0.19 * touch
            range = Int((punter ? 29 : 21) + touch * 7 + leg)
        }
    }

    /// How far this leg carries a straight ball over the bar. A specialist's sets the length of his longest makes.
    var carry: Double { experience == .specialist ? 55 + power / 6.5 : Double(range + 6) }

    func accuracy(from distance: Int) -> Double {
        if experience == .specialist { return Self.specialistAccuracy(distance, technique: technique, power: power) }
        return chance(extraPoint - Double(distance - 33) * 0.021 - Double(max(0, distance - 40)) * 0.012)
    }

    /// Past the middle forties a specialist's aim falls off more slowly, as the uprights stay wide enough for a clean
    /// strike. Beyond this distance the ball is in the air long enough that distance wins again over consistency (#402).
    static let aimFlatteningEnds = 55.0

    /// A specialist's make chance. Aim and carry are separate: near the end of his carry a straight ball can still fall short.
    static func specialistAccuracy(_ distance: Int, technique: Double, power: Double) -> Double {
        let yards = Double(distance)
        let aim = 2.76 - 0.125 * (yards - 35) + 0.059 * max(0, min(yards, aimFlatteningEnds) - 46)
            + 0.055 * max(0, 32 - yards) + (technique - 76) * 0.034
        let carry = (55 + power / 6.5 - yards) / 4.2
        return 1 / (1 + exp(-aim)) / (1 + exp(-carry))
    }

    /// How far a specialist's leg alone takes a kick with room to spare, before his accuracy is counted.
    var legLine: Int { 49 + Int(power / 6.5) }

    /// Staff can trust a kick well inside the player's leg while being more selective at its edge. The make chance
    /// already carries his accuracy, so the credit reads how far inside his leg's line the kick is, not his practiced
    /// range, which is itself built from that make chance (#402).
    func kickTrust(at distance: Int) -> Double { min(0.11, max(0, Double(legLine - distance - 2)) * 0.014) }

    /// The make chance a staff wants before it sends its kicker out in an ordinary situation: a kick it expects to make
    /// about three times in five. Coaches set the practiced line in warmups at the distance they trust (#402).
    static let trustedMake = 0.60

    /// A specialist's practiced range: the longest distance his own make chance stays at the trusted level.
    static func practicedRange(technique: Double, power: Double) -> Int {
        var distance = 25
        while distance < 75 && specialistAccuracy(distance + 1, technique: technique, power: power) >= trustedMake { distance += 1 }
        return distance
    }

    /// With no workable kick, compare an offensive first down against the field position a punt would buy.
    func keepOffense(spot: Int, toGo: Int, punter: Athlete, staff: StaffPlan, draw: Double) -> Bool {
        guard experience != .specialist, spot >= 50, 117 - spot > range else { return false }
        let toGoal = 100 - spot
        let expectedStart = staff.puntFlight(for: punter, toGoal: toGoal).expectedReceivingStart
        let yardsBought = Double(toGoal) - expectedStart
        if yardsBought <= 0 { return true }

        // First-down field position was worth roughly 0.05 points per yard, and flipping possession
        // about 4.2 points, in the 2021-25 NFL sample. Longer conversions are progressively less likely.
        let convert = max(0.065, 0.68 * exp(-0.11 * Double(max(0, toGo - 1))))
        let valueOfFirst = convert * (4.2 + 0.05 * Double(toGo))
        let staffMargin = (staff.aggression - 0.5) * 0.4 + (draw - 0.5) * 0.2
        return valueOfFirst + staffMargin > 0.052 * yardsBought
    }

    /// With one snap left, a specialist can try a kick past his practiced line, up to where his leg carries
    /// the bar half the time. The staff takes it when it beats one last throw for the end zone.
    func finalSnapKick(distance: Int, quarter: Int, seconds: Int, margin: Int, playoff: Bool) -> Bool {
        guard experience == .specialist, (1...4).contains(seconds), distance > range,
              Double(distance) <= 55 + power / 6.5 else { return false }
        let kickValue: Double
        if quarter == 2 {
            kickValue = 3 / 7
        } else if quarter == 4 || (quarter >= 5 && !playoff), (-3...0).contains(margin) {
            // Behind by three, the kick only reaches overtime or a tie while a touchdown wins.
            kickValue = margin == -3 ? 0.5 : 1
        } else {
            return false
        }
        // A single throw into the end zone succeeds less often the farther the ball must travel.
        let toGoal = Double(distance - 17)
        let touchdown = 0.06 * exp(-0.04 * max(0, toGoal - 40))
        return kickValue * accuracy(from: distance) > touchdown
    }

    var confidence: Double {
        experience == .specialist ? (technique - 65) * 0.003 : (extraPoint - 0.94) * 1.5
    }

    enum FourthDownUnit { case kick, offense, punt }

    /// On a passing down, compare the next drive bought by a conversion, a kick or a punt.
    func longFourthDown(spot: Int, toGo: Int, quarter: Int, seconds: Int, scoreMargin: Int,
                        timeouts: Int = 3, offense: AvailableRoster, defense: AvailableRoster,
                        staff: StaffPlan, draw: Double) -> FourthDownUnit? {
        guard experience == .specialist, toGo >= 3 else { return nil }
        let distance = 117 - spot
        let toGoal = 100 - spot
        let puntStart = staff.puntFlight(for: offense.specialist(.p), toGoal: toGoal).expectedReceivingStart
        let make = accuracy(from: distance)
        let kickAvailable = distance <= range
        let kicking = kickAvailable && prefersKickToPunt(distance: distance, make: make, puntStart: puntStart,
                                                          quarter: quarter, seconds: seconds, margin: scoreMargin, draw: draw)

        let kickoffValue = Self.possessionValue(at: 30)
        let puntValue = -Self.possessionValue(at: puntStart)
        var kickValue = kickAvailable
            ? make * (3 - kickoffValue) - (1 - make) * Self.possessionValue(at: Double(max(20, 107 - spot)))
            : -Double.infinity
        if quarter < 4 || scoreMargin >= -3 {
            // A high-percentage field goal is a more reliable way to secure points than extending the drive.
            kickValue += max(0, make - 0.75) * 3.8
        }
        let qb = offense.byPosition[.qb]?.first
        let passing = qb.map { ($0.skills.technique + $0.skills.awareness) / 2 } ?? 30
        let cover = defense.byPosition[.cb]?.first.map { offense.read($0).technique } ?? 48
        var alternative = max(puntValue, kickValue)
        if quarter == 4 && scoreMargin < 0 {
            // A punt spends an opponent's drive. A useful field goal can still leave the next kick or touchdown in play.
            let puntCost = chaseCost(spot: spot, margin: scoreMargin, seconds: seconds, timeouts: timeouts, points: 0)
            let kickCost = chaseCost(spot: spot, margin: scoreMargin, seconds: seconds, timeouts: timeouts, points: 3)
            alternative = max(puntValue - puntCost, kickValue - (make * kickCost + (1 - make) * puntCost))
        }
        let keep = Self.longFourthDownGoChance(spot: spot, toGo: toGo, quarter: quarter, seconds: seconds,
                                              scoreMargin: scoreMargin, passing: passing, cover: cover,
                                              alternative: alternative, staff: staff)
        if draw < keep { return .offense }
        return kicking ? .kick : .punt
    }

    /// From its own 45 or deeper on fourth-and-three or longer, the offense is outside kick range.
    /// Forecast the punt using the receiving staff's reads and no knowledge of the offense's decision draw.
    func likelyHalftimePuntStart(spot: Int, toGo: Int, seconds: Int,
                                 offense: AvailableRoster, defense: AvailableRoster) -> Double? {
        let staff = offense.club.plan
        var punter = offense.specialist(.p)
        punter.skills = defense.read(punter)
        let puntStart = staff.puntFlight(for: punter, toGoal: 100 - spot).expectedReceivingStart
        guard experience == .specialist else { return puntStart }
        let passing = offense.byPosition[.qb]?.first.map {
            let read = defense.read($0)
            return (read.technique + read.awareness) / 2
        } ?? 30
        let cover = defense.byPosition[.cb]?.first?.skills.technique ?? 48
        let go = Self.longFourthDownGoChance(spot: spot, toGo: toGo, quarter: 2, seconds: seconds, scoreMargin: 0,
                                            passing: passing, cover: cover, alternative: -Self.possessionValue(at: puntStart),
                                            staff: staff)
        return go <= 0.10 ? puntStart : nil
    }

    private static func longFourthDownGoChance(spot: Int, toGo: Int, quarter: Int, seconds: Int, scoreMargin: Int,
                                               passing: Double, cover: Double, alternative: Double,
                                               staff: StaffPlan) -> Double {
        let toGoal = 100 - spot
        // Receivers have less room to separate near the end line.
        let compression = 0.09 * Double(max(0, 12 - toGoal))
        let matchup = (passing - cover) * 0.012
        let convert = 1 / (1 + exp((Double(toGo) - 4.3) * 0.22 - matchup + compression))
        let success = toGo == toGoal ? 7 - possessionValue(at: 30) : possessionValue(at: Double(min(99, spot + toGo + 3)))
        let goValue = convert * success - (1 - convert) * possessionValue(at: Double(toGoal))

        // Below midfield, a failure can give the opponent a scoring drive from a short field.
        let shortFieldRisk = Double(min(12, max(0, 54 - spot))) / 12
        let halftimeClock = quarter == 2 ? 0.55 * Double(max(0, 50 - seconds)) / 42 : 0
        let willingness = (staff.fourthDownWillingness ?? staff.aggression) - 0.5
        let protectField = quarter == 4 && scoreMargin > 0 ? 0.15 : 0
        let hurdle = 0.89 + shortFieldRisk * 1.1 + halftimeClock + protectField - willingness * 0.75
        return 1 / (1 + exp((hurdle + alternative - goValue) / 0.34))
    }

    /// Net first-down value increases with field position and more steeply near the goal line.
    private static func possessionValue(at spot: Double) -> Double {
        -0.32 + spot * 0.052 + max(0, spot - 90) * 0.085
    }

    private func prefersKickToPunt(distance: Int, make: Double, puntStart: Double, quarter: Int,
                                   seconds: Int, margin: Int, draw: Double) -> Bool {
        guard distance >= 48 else { return true }
        let fieldAtRisk = Double(distance - 10) - puntStart
        let rangeInHand = kickTrust(at: distance)
        let minimumMake = 0.549 + 0.0037 * fieldAtRisk - rangeInHand
        let closingKick = quarter == 4 && (-3 ... -1).contains(margin) && seconds < 360
            ? min(1, Double(360 - seconds) / 240) * 1.1 : 0
        let kick = (make - minimumMake) * 6 + closingKick
        return kick > (draw - 0.5) * 0.75
    }

    private func chaseCost(spot: Int, margin: Int, seconds: Int, timeouts: Int, points: Int) -> Double {
        let deficit = -margin - points
        guard deficit > 0 else { return 0 }
        let drives = (deficit + 7) / 8
        let nextDrive = 60 + 3 * min(75, 100 - spot)
        let needed = Double(nextDrive + 160 + (drives - 1) * 215)
        let available = Double(seconds + timeouts * 24)
        let risk = 1 / (1 + exp((available - needed) / 100))
        return risk * (deficit <= 3 ? 1.9 : 3.35)
    }

    var report: String {
        switch experience {
        case .specialist: return "Field-goal range · \(range) yd"
        case .dualSpecialist: return "Dual specialist · \(range) yd range"
        case .practiced: return "Practiced backup · \(range) yd range"
        case .emergency: return "Emergency only · \(range) yd range"
        }
    }
}

extension Athlete {
    /// Only a listed specialist or a field player with actual placekick preparation needs a card entry.
    public var placekickReport: String? {
        let ability = Placekicking(self)
        return position == .k || position == .p || ability.experience == .practiced ? ability.report : nil
    }
}

extension GameClub {
    /// Shown on the depth chart only when the team has to borrow its placekicker.
    public var emergencyPlacekickDuty: (player: Athlete, report: String)? {
        guard !players.contains(where: { $0.position == .k && $0.weeksOut == 0 }),
              let roster = try? AvailableRoster(self) else { return nil }
        let cover = roster.placekicker
        return (cover, Placekicking(cover).report)
    }
}

extension AvailableRoster {
    var placekicker: Athlete {
        if let kicker = byPosition[.k]?.first { return kicker }
        // A rehearsed field player can kick while the punter holds. Leave healthy quarterbacks in their own role.
        let field = healthy.filter { $0.position != .qb && $0.position != .k }
        return (field.isEmpty ? healthy : field).max { Placekicking($0).extraPoint < Placekicking($1).extraPoint }!
    }
}


extension StaffPlan {
    func puntFlight(for punter: Athlete, toGoal: Int) -> PuntFlight {
        PuntFlight(punter: punter, toGoal: toGoal, directional: directionalPunts == true)
    }
}
