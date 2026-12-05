import SwiftUI

struct LeagueFeedRoom: View {
    let career: Career

    var body: some View {
        let headlines = career.leagueFeed
        List(headlines) { headline in
            if let player = headline.playerID {
                HonoreeLink(game: career, player: player) { row(headline) }
                    .accessibilityIdentifier("league-feed-\(headline.id)")
            } else if let club = headline.clubID, career.clubs.indices.contains(club) {
                NavigationLink { ClubReportRoom(career: career, club: club) } label: { row(headline) }
                    .accessibilityIdentifier("league-feed-\(headline.id)")
            } else if headline.kind == .honors {
                NavigationLink { SeasonHonorsRoom(game: career, year: headline.year) } label: { row(headline) }
                    .accessibilityIdentifier("league-feed-\(headline.id)")
            } else {
                row(headline)
            }
        }
        .overlay {
            if headlines.isEmpty {
                ContentUnavailableView("No league headlines yet", systemImage: "newspaper")
            }
        }
        .navigationTitle("League feed")
    }

    private func row(_ headline: LeagueHeadline) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(headline.kind.rawValue) · \(headline.period)")
                .font(.caption).foregroundStyle(.secondary)
            Text(headline.summary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
