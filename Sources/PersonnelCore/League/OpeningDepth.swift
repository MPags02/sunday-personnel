import Foundation

public enum OpeningDepthBasis: String, Codable { case role, season, preseason }

public struct OpeningDepthDecision: Codable, Equatable {
    public let year, starter, reserve: Int
    public let detail: String
    public var basis: OpeningDepthBasis?
}

private struct OpeningCandidate {
    let player: Athlete
    let previousRank: Int
    let fit: Int
    let seasonFilm, campFilm: Double
    var score: Double { Double(fit) + seasonFilm + campFilm }
}

private func positionReps(_ line: PlayerLine?, at position: Position) -> Int {
    guard let line else { return 0 }
    return position == .k || position == .p ? line.snaps : max(0, line.snaps - (line.specialSnaps ?? 0))
}

public extension Career {
    func openingDepthHeadlines(for club: Int) -> [OpeningDepthDecision] {
        let decisions = openingDepthReports?[club] ?? []
        var shown: [OpeningDepthDecision] = []
        var evidence = Set<OpeningDepthBasis>()
        for decision in decisions where evidence.insert(decision.basis ?? .role).inserted {
            shown.append(decision)
            if shown.count == 3 { return shown }
        }
        let starters = Set(shown.map(\.starter))
        shown += decisions.filter { !starters.contains($0.starter) }.prefix(3 - shown.count)
        return shown
    }

    func openingDepthFile(for player: Athlete, club: Int) -> [String] {
        guard let decision = openingDepthReports?[club]?.first(where: { $0.starter == player.id || $0.reserve == player.id }) else { return [] }
        guard year == decision.year, let statistics = teamStatistics?[club],
              market?.phase == .season || market?.phase == .review else { return [decision.detail] }
        let line = statistics[player.id] ?? PlayerLine()
        var usage = "\(year) with \(clubs[club].name) · \(line.snaps) snaps, \(line.specialSnaps ?? 0) on special teams."
        if player.position == .qb {
            usage += " \(line.completions) completions on \(line.attempts) attempts for \(line.passYards) yards."
        }
        return [decision.detail, usage]
    }
}

extension Career {
    func setRivalOpeningDepth(_ team: inout GameClub, previousSeason: [Int: PlayerLine]) -> [OpeningDepthDecision] {
        let evaluator = staffMember(.scouting, club: team.id)
        var reports: [(margin: Double, decision: OpeningDepthDecision)] = []
        for pos in Position.allCases {
            let slots = team.players.indices.filter { team.players[$0].position == pos }
            let seats = pos.startingJobs(in: team.plan)
            guard slots.count >= 2 else { continue }
            let role = PlayerRole.preferred(at: pos, in: team.plan)
            let quality = (evaluator?.evaluation ?? 65) + (evaluator?.specialty == pos ? 8 : 0)
            var ranked: [OpeningCandidate] = []
            for (rank, index) in slots.enumerated() {
                let player = team.players[index], last = previousSeason[player.id], camp = preseasonStatistics?[player.id]
                let evidence = positionReps(last, at: pos) + positionReps(camp, at: pos)
                let baseline = Evaluation.grade(player, observer: team.id, evidence: evidence, scoutQuality: quality)
                ranked.append(OpeningCandidate(player: player, previousRank: rank, fit: role.estimate(player, baseline: baseline),
                    seasonFilm: CampDepth.positionFilm(last) * 0.8, campFilm: CampDepth.positionFilm(camp) * 0.55))
            }
            ranked.sort { $0.score == $1.score ? $0.previousRank < $1.previousRank : $0.score > $1.score }
            for (index, candidate) in zip(slots, ranked) { team.players[index] = candidate.player }
            let available = ranked.filter { $0.player.weeksOut == 0 }
            let previous = Set(available.sorted { $0.previousRank < $1.previousRank }.prefix(seats).map(\.player.id))
            let promoted = available.prefix(seats).filter { !previous.contains($0.player.id) }
            let displaced = available.dropFirst(seats).filter { previous.contains($0.player.id) }
            for (first, other) in zip(promoted, displaced) {
                let fit = Double(first.fit - other.fit), regular = first.seasonFilm - other.seasonFilm, camp = first.campFilm - other.campFilm
                let reason: String, basis: OpeningDepthBasis
                if camp > max(regular, fit) {
                    basis = .preseason
                    reason = fit + regular <= 0 ? "Preseason work at the position put him ahead." : "Preseason work at the position gave him his clearest edge."
                } else if regular > fit {
                    basis = .season
                    reason = "Last season's work at the position carried the most weight in the decision."
                } else {
                    basis = .role
                    reason = "The staff preferred him for the \(role.name.lowercased()) assignment."
                }
                var detail = "\(year + 1) · \(pos.rawValue) · \(first.player.name) earned a starting job ahead of \(other.player.name). \(reason)"
                if basis != .role {
                    let evidence = basis == .season ? previousSeason : preseasonStatistics ?? [:]
                    for candidate in [first, other] {
                        let line = evidence[candidate.player.id]
                        let record: String
                        if [.cb, .s, .lb].contains(pos), let tape = line?.film, let reads = tape.coverageReads, reads > 0 {
                            record = "\(tape.openWindowsAllowed ?? 0) open windows on \(reads) coverage assignments"
                        } else { record = line?.boxSummary ?? "No recorded snaps" }
                        detail += " \(candidate.player.name) · \(record)."
                    }
                }
                reports.append((first.score - other.score, OpeningDepthDecision(year: year + 1,
                    starter: first.player.id, reserve: other.player.id, detail: detail, basis: basis)))
            }
        }
        return reports.sorted {
            $0.margin == $1.margin ? $0.decision.starter < $1.decision.starter : $0.margin > $1.margin
        }.map(\.decision)
    }
}
