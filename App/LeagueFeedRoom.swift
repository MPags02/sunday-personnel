import SwiftUI

struct LeagueFeedRoom: View {
    private struct Request: Equatable {
        let careerID: UUID
        let year, week: Int
        let phase: LeaguePhase?
        let wireCounts: [Int]
        let completedSeasons, retiredPlayers: Int

        init(_ career: Career) {
            careerID = career.id
            year = career.year
            week = career.week
            phase = career.market?.phase
            let wire = career.market?.transactionSeasons
            let year = career.year
            wireCounts = ((year - 1)...(year + 1)).map { wire?[$0]?.count ?? 0 }
            completedSeasons = career.history.count
            retiredPlayers = career.retirees?.count ?? 0
        }
    }

    let career: Career
    @State private var loaded: (request: Request, headlines: [LeagueHeadline])?

    var body: some View {
        let request = Request(career)
        let headlines = loaded.flatMap { $0.request == request ? $0.headlines : nil }
        List(headlines ?? []) { headline in
            if let player = headline.playerID {
                HonoreeLink(game: career, player: player) { row(headline) }
                    .accessibilityIdentifier("league-feed-\(headline.id)")
            } else if let club = headline.clubID, career.clubs.indices.contains(club) {
                NavigationLink { ClubReportRoom(career: career, club: club) } label: { row(headline) }
            } else if headline.kind == .honors {
                NavigationLink { SeasonHonorsRoom(game: career, year: headline.year) } label: { row(headline) }
                    .accessibilityIdentifier("league-feed-\(headline.id)")
            } else {
                row(headline)
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let headlines = await LeagueHistoryReader.shared.headlines(in: career),
                  !Task.isCancelled else { return }
            loaded = (request, headlines)
        }
        .overlay {
            if headlines == nil {
                ProgressView("Loading league feed…")
            } else if headlines?.isEmpty == true {
                ContentUnavailableView("No league headlines yet", systemImage: "newspaper")
            }
        }
        .navigationTitle("League feed")
    }

    private func row(_ headline: LeagueHeadline) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(headline.kind.rawValue) · \(headline.period(regularSeasonWeeks: career.regularSeasonWeeks))")
                .font(.caption).foregroundStyle(.secondary)
            Text(headline.summary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
