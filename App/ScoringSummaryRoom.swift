import SwiftUI

struct ScoringSummaryLink: View {
    let career: Career
    let summary: GameScoringSummary?
    let away, home, awayScore, homeScore: Int
    let clips: [PlayEvent]

    init(career: Career, game: GameRecord) {
        self.career = career; summary = game.scoringSummary; clips = game.events
        away = game.awayID; home = game.homeID; awayScore = game.awayPoints; homeScore = game.homePoints
    }

    init(career: Career, archive: FilmEntry, playback: ArchivedFilmPlayback) {
        self.career = career
        summary = playback.summary
        clips = playback.clips
        away = archive.away; home = archive.home; awayScore = archive.awayPoints; homeScore = archive.homePoints
    }

    var body: some View {
        if let summary {
            NavigationLink("Scoring plays") {
                ScoringSummaryRoom(career: career, summary: summary, away: away, home: home,
                                   awayScore: awayScore, homeScore: homeScore, clips: clips)
            }
        }
    }
}

private struct PreparedScoringSummary {
    let name: (Int) -> String
    let clipsByID: [Int: PlayEvent]
    let decisiveID: Int?
    let decision: DecisiveScore?
}

private actor ScoringSummaryReader {
    static let shared = ScoringSummaryReader()

    func prepare(in career: Career, summary: GameScoringSummary, home: Int, clips: [PlayEvent]) -> PreparedScoringSummary? {
        guard !Task.isCancelled else { return nil }
        let name = career.filmNameLookup()
        let scoringIDs = Set(summary.plays.map(\.id))
        let clipsByID = Dictionary(clips.lazy.filter { scoringIDs.contains($0.id) }.map { ($0.id, $0) },
                                   uniquingKeysWith: { first, _ in first })
        let decisive = summary.decisivePlay(home: home)
        let decision = decisive.flatMap { summary.decidingScore(for: $0, home: home) }
        return PreparedScoringSummary(name: name, clipsByID: clipsByID, decisiveID: decisive?.id, decision: decision)
    }
}

private struct ScoringSummaryRoom: View {
    private struct Request: Equatable {
        let career: UUID
        let year, week, home: Int
        let summary: GameScoringSummary
        let clips: [PlayEvent]
    }

    let career: Career
    let summary: GameScoringSummary
    let away, home, awayScore, homeScore: Int
    let clips: [PlayEvent]
    @State private var loaded: (request: Request, result: PreparedScoringSummary)?

    var body: some View {
        let request = Request(career: career.id, year: career.year, week: career.week, home: home,
                              summary: summary, clips: clips)
        ScrollViewReader { reader in
            List {
                Section(summary.finalLabel) {
                    ClubScoreLine(club: career.clubs[away], points: awayScore, away: true)
                    ClubScoreLine(club: career.clubs[home], points: homeScore, away: false)
                }
                if summary.plays.isEmpty {
                    Text("No scoring plays")
                } else if let loaded, loaded.request == request {
                    let result = loaded.result
                    if let decisive = result.decisiveID, decisive != summary.plays.last?.id {
                        Button("Deciding score") { reader.scrollTo(decisive, anchor: .top) }
                    }
                    ForEach(summary.plays.reversed()) { row in
                        NavigationLink {
                            List {
                                scoringRow(row, prepared: result, expanded: true)
                                if let clip = result.clipsByID[row.id] {
                                    FilmRow(play: clip, club: career.clubs[clip.filmClubID].name,
                                            film: clip.film(name: result.name, clubName: { career.clubs[$0].name }))
                                }
                            }.navigationTitle("Scoring play").playerFiles()
                        } label: { scoringRow(row, prepared: result, expanded: false) }
                        .accessibilityIdentifier("scoring-play-\(row.id)")
                        .id(row.id)
                    }
                } else {
                    ProgressView("Loading scoring plays…")
                }
            }
        }
        .navigationTitle("Scoring plays").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: request) {
            guard !summary.plays.isEmpty, loaded?.request != request,
                  let result = await ScoringSummaryReader.shared.prepare(in: career, summary: summary,
                                                                        home: home, clips: clips),
                  !Task.isCancelled else { return }
            loaded = (request, result)
        }
    }

    private func scoringRow(_ row: ScoringPlay, prepared: PreparedScoringSummary, expanded: Bool) -> some View {
        let name = prepared.name
        let deciding = row.id == prepared.decisiveID ? prepared.decision : nil
        let headline = row.headline(decision: deciding, name: name)
        let club = deciding == .defensiveTry ? row.defensiveTryReturn?.clubID ?? row.clubID : row.clubID
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(row.clock) · \(career.clubs[club].name)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(row.score).font(.subheadline.bold()).monospacedDigit()
            }
            Text(headline).font(.headline)
            if expanded {
                if let deciding { Text(deciding.rawValue).font(.caption).bold() }
                if headline != row.description(name: name) {
                    Text(row.description(name: name) + " · " + career.clubs[row.clubID].name).font(.caption)
                }
                Text("\(row.change(home: home)) · \(row.scoreChange(home: home)) away–home").font(.subheadline).monospacedDigit()
                    .accessibilityIdentifier("scoring-play-score-change")
                if let conversion = row.conversionDetail(name: name, clubName: { career.clubs[$0].name }) { Text(conversion).font(.caption).foregroundStyle(.secondary) }
                if let drive = row.drive { Text(drive.label).font(.caption).foregroundStyle(.secondary) }
            } else if let deciding, row.decidingScorer(deciding, name: name) == nil {
                Text(deciding.rawValue).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
