import Foundation

/// How old the players of a new league are, and how proven. The shape is the NFL's: active Week 1 players,
/// 2014-24, by age on September 1 (nflverse weekly rosters), counted by position. Most of a league is 22 to 28
/// with a thinning tail of older players, longest for passers and kickers.
///
/// A new league should open as the league its own seasons keep, so that its first season is not a different
/// game from its fifth (#588). Two things differ from the plain NFL sample, both measured on running careers:
/// this league's veterans last longer than the NFL's, and at any age the players still holding roster places
/// are not a random draw. The young are unproven, and those in their prime are the ones who lasted.
struct OpeningAges {
    let youngest: Int
    let counts: [Int]

    var total: Int { counts.reduce(0, +) }

    /// The age at a place in the sample, counting from the youngest player.
    func age(at place: Int) -> Int {
        var place = place
        for (offset, count) in counts.enumerated() {
            if place < count { return youngest + offset }
            place -= count
        }
        preconditionFailure("The age sample must cover every draw")
    }

    /// Each year past 26 counts this much more than in the NFL sample. With it about three opening regulars in ten
    /// are 30 or older, which is where careers settle; the NFL sample alone gives one in six, and the league then ages.
    static let veteranWeight = 1.18

    /// The age mix a new league draws from: the NFL shape with this league's longer veteran tail.
    static func league(_ position: Position) -> OpeningAges {
        let nfl = sample(position)
        return OpeningAges(youngest: nfl.youngest, counts: nfl.counts.enumerated().map { offset, count in
            Int((Double(count) * pow(veteranWeight, Double(max(0, nfl.youngest + offset - 26)))).rounded())
        })
    }

    /// What a roster place says about a player's talent at his age, in points of prime. A young player has not
    /// been sorted yet, so fewer of them are stars; a player in his prime has kept his place through several cuts.
    /// Passers and kickers reach each stage two years later. Settled careers show 3% of regulars 24 and younger
    /// rated 85 or better, 11 to 12% at 25 to 30 and 6% at 31 to 33; these shifts open a league on those shares.
    static func standing(age: Int, position: Position) -> Double {
        let late = [.qb, .k, .p].contains(position) ? 2 : 0
        if age <= 24 + late { return -3.5 }
        if age <= 30 + late { return 1.6 }
        return 0.5
    }

    /// The NFL sample for a position.
    static func sample(_ position: Position) -> OpeningAges {
        switch position {
        // Running backs and fullbacks, 2014-25.
        case .rb: return OpeningAges(youngest: 20, counts: [3, 51, 159, 212, 241, 215, 169, 137, 105, 72, 51, 35, 19, 12, 7, 4, 2, 1])
        case .qb: return OpeningAges(youngest: 21, counts: [17, 40, 73, 91, 79, 71, 68, 61, 50, 39, 40, 32, 33, 26, 24, 18, 15, 12, 9, 4, 2, 1, 1, 1, 1])
        case .wr: return OpeningAges(youngest: 20, counts: [2, 75, 209, 307, 277, 251, 212, 179, 138, 102, 63, 49, 32, 25, 13, 9, 2, 3])
        case .te: return OpeningAges(youngest: 20, counts: [1, 17, 66, 132, 166, 154, 126, 110, 87, 80, 57, 34, 28, 11, 12, 6, 4, 4, 3, 1, 1])
        case .ot: return OpeningAges(youngest: 20, counts: [1, 31, 93, 160, 182, 170, 147, 119, 94, 86, 69, 55, 34, 20, 10, 8, 5, 2, 3, 2])
        case .og: return OpeningAges(youngest: 21, counts: [10, 56, 120, 164, 146, 140, 114, 98, 80, 57, 38, 32, 17, 8, 0, 0, 1])
        case .c: return OpeningAges(youngest: 20, counts: [2, 5, 25, 56, 75, 78, 72, 63, 51, 46, 38, 33, 16, 10, 5, 6])
        case .edge: return OpeningAges(youngest: 20, counts: [2, 43, 157, 259, 315, 319, 277, 247, 197, 164, 124, 88, 54, 37, 21, 11, 9, 3, 3, 1])
        case .dt: return OpeningAges(youngest: 20, counts: [1, 25, 85, 165, 187, 166, 160, 122, 111, 92, 73, 51, 31, 24, 14, 7, 1])
        case .lb: return OpeningAges(youngest: 20, counts: [2, 42, 149, 234, 229, 201, 155, 124, 90, 68, 42, 23, 15, 12, 8, 3, 0, 1])
        case .cb: return OpeningAges(youngest: 20, counts: [1, 39, 126, 219, 258, 234, 208, 167, 121, 101, 74, 38, 26, 12, 8, 4, 3, 1, 1])
        case .s: return OpeningAges(youngest: 21, counts: [16, 71, 151, 177, 188, 160, 145, 114, 93, 65, 45, 24, 19, 10, 5, 1, 2, 1])
        case .k: return OpeningAges(youngest: 21, counts: [3, 14, 27, 29, 34, 26, 29, 29, 28, 19, 17, 18, 15, 10, 10, 11, 7, 4, 5, 3, 3, 3, 3, 2, 1, 1])
        case .p: return OpeningAges(youngest: 21, counts: [2, 11, 30, 42, 38, 41, 35, 26, 21, 18, 14, 15, 12, 14, 9, 6, 6, 5, 3, 2, 1])
        }
    }
}
