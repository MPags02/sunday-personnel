import SwiftUI

/// The game's own terms in plain words (#449). One entry serves the glossary in the Game guide and the help
/// button on each screen that uses the term, so a term is explained once and the same way everywhere.
enum GlossaryTerm: String, CaseIterable, Identifiable {
    case overall, ratingTiers, staffRead, potential, mentoring, developmentOutlook
    case prospectRange, confidence, publicBoard, pinnedProspect
    case capRoom, guarantee, salaryLoading, capRollover, staffValuation, biddingRound, fallbackOffer
    case franchiseTag, fifthYearOption, contractPriorities, morale
    case depthChart, activeRoster, practiceSquad, waivers, injuredReserve

    enum Topic: String, CaseIterable, Identifiable {
        case ratings = "Ratings", scouting = "Scouting and the draft", contracts = "Contracts and the cap"
        case roster = "Roster rules"
        var id: Self { self }
        var terms: [GlossaryTerm] { GlossaryTerm.allCases.filter { $0.topic == self } }
    }

    var id: Self { self }

    var topic: Topic {
        switch self {
        case .overall, .ratingTiers, .staffRead, .potential, .mentoring, .developmentOutlook: .ratings
        case .prospectRange, .confidence, .publicBoard, .pinnedProspect: .scouting
        case .capRoom, .guarantee, .salaryLoading, .capRollover, .staffValuation, .biddingRound, .fallbackOffer,
             .franchiseTag, .fifthYearOption, .contractPriorities, .morale: .contracts
        case .depthChart, .activeRoster, .practiceSquad, .waivers, .injuredReserve: .roster
        }
    }

    var title: String {
        switch self {
        case .overall: "Overall"
        case .ratingTiers: "Rating tiers"
        case .staffRead: "Staff read"
        case .potential: "Potential"
        case .mentoring: "Mentoring"
        case .developmentOutlook: "Development outlook"
        case .prospectRange: "Prospect range"
        case .confidence: "Confidence"
        case .publicBoard: "Public board"
        case .pinnedProspect: "Pinned prospect"
        case .capRoom: "Cap room"
        case .guarantee: "Guaranteed money"
        case .salaryLoading: "Salary loading"
        case .capRollover: "Carried cap room"
        case .staffValuation: "Staff valuation"
        case .biddingRound: "Bidding round"
        case .fallbackOffer: "Fallback offer"
        case .franchiseTag: "Franchise tag"
        case .fifthYearOption: "Fifth-year option"
        case .contractPriorities: "Contract priorities"
        case .morale: "Morale"
        case .depthChart: "Depth chart"
        case .activeRoster: "Active roster"
        case .practiceSquad: "Practice squad"
        case .waivers: "Waivers"
        case .injuredReserve: "Injured reserve"
        }
    }

    var explanation: String {
        switch self {
        case .overall:
            "One number from 25 to 99 for how good a player is at his position right now. For your own players it is exact from the day they join. A solid chip is a known rating."
        case .ratingTiers:
            "A 90 or better is an All-Pro, and a club usually has about one. An 85 is a Pro Bowl player, an 80 is a strong starter, and a typical regular sits in the mid 70s. Chip colors repeat these tiers."
        case .staffRead:
            "Your scouts' estimate of a player on another club, a free agent or a prospect. It shows as a range in a dashed outline. Better scouts and more film narrow it. The player's real rating can sit outside it."
        case .potential:
            "Where your staff thinks a player could top out, shown as a range. Every player has a real ceiling that nobody sees. The read sharpens with each season of evidence, and reaching it is never guaranteed."
        case .mentoring:
            "How willing a veteran is to teach younger players at his position. It changes through a career. A willing mentor helps the players behind him grow."
        case .developmentOutlook:
            "Whether a player is progressing, stagnant or declining in his current situation, with the main reason. Playing time, coaching, a mentor and health all move it."
        case .prospectRange:
            "Your scouts' low and high projection for a draft prospect in one football role. Film, workouts and interviews tighten it. Compare ranges, not midpoints, when two prospects are close."
        case .confidence:
            "How much evidence stands behind a prospect's range: Limited evidence, Developing or Well supported. A wide range with limited evidence can hide a starter or a miss."
        case .publicBoard:
            "The league-wide guess at when each prospect will be picked. Use it to judge whether a player will last until your next selection."
        case .pinnedProspect:
            "A prospect you asked your scouts to follow. Pinned players get film looks at the role you choose, and a multiweek sim can stop when new film arrives."
        case .capRoom:
            "The salary cap minus what you have committed this season. Every signing, claim and extension has to fit inside it."
        case .guarantee:
            "The part of a contract a player keeps even if you release him. More guaranteed money makes an offer more attractive and a mistake more expensive."
        case .salaryLoading:
            "How a contract's salary is spread over its years. Front-loaded pays more early and frees room later. Back-loaded saves room now and costs more later. Even pays the same each year."
        case .capRollover:
            "Cap room you did not use last season. It is added to this season's cap, and the total is your adjusted cap."
        case .staffValuation:
            "What your staff thinks a player is worth per year to your club. It is their opinion from their read of him, not his asking price."
        case .biddingRound:
            "Free agency settles in rounds. Offers from every club are collected, and each player answers when you resolve the round. Until then you can change or withdraw an offer."
        case .fallbackOffer:
            "An offer that only goes out if your earlier offers at the same position fall through. Use it when you need one player, not two."
        case .franchiseTag:
            "A one-year contract at a set high salary that keeps one expiring player off the market. You can use it once each offseason."
        case .fifthYearOption:
            "A club's right to add a fifth season to a first-round pick's rookie contract. Exercising it guarantees that season's salary."
        case .contractPriorities:
            "What a player weighs when he reads an offer: money, security, winning, his role and loyalty to his club. A player who cares most about his role may turn down more money to start somewhere else."
        case .morale:
            "How a player feels about his situation: Unhappy, Uneasy, Content or Happy. Playing time, the club's results and his pay move it. It affects whether he re-signs or holds out, not how he plays."
        case .depthChart:
            "Your order of starters and backups at each position, and your one direct say in who plays. The coaches follow it when they build lineups and packages. Injuries and fatigue bring in the next man."
        case .activeRoster:
            "The players who can dress for games. It must be down to 53 before opening week."
        case .practiceSquad:
            "Extra players who practice with the club on small weekly pay. They do not play unless you sign them to the active roster, and rivals can sign them away."
        case .waivers:
            "When a club releases a player, other clubs can claim his contract before he becomes a free agent. If several claim him, the club earliest in the waiver order gets him. From Week 4 that order runs from the worst record to the best."
        case .injuredReserve:
            "A list for players with long injuries. A player on it does not count against the active roster, and he has to be brought back to the roster before he can play again."
        }
    }
}

/// Every term, grouped by subject. Reached from the Game guide.
struct GlossaryRoom: View {
    var body: some View {
        List {
            ForEach(GlossaryTerm.Topic.allCases) { topic in
                Section(topic.rawValue) { ForEach(topic.terms) { GlossaryEntry(term: $0) } }
            }
        }
        .navigationTitle("Glossary")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct GlossaryEntry: View {
    let term: GlossaryTerm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(term.title).font(.headline)
            if term == .staffRead || term == .overall || term == .ratingTiers {
                // The chips a screen draws, so the words and the picture match.
                HStack(spacing: 6) {
                    ForEach(samples, id: \.self) { RatingChip(range: $0) }
                }
                .accessibilityHidden(true)
            }
            Text(term.explanation).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("glossary-\(term.rawValue)")
    }

    private var samples: [String] {
        switch term {
        case .staffRead: ["63–67"]
        case .overall: ["81"]
        default: ["91", "86", "81", "75"]
        }
    }
}

/// The terms one screen uses, opened by that screen's help button.
private struct ScreenHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    let terms: [GlossaryTerm]

    var body: some View {
        NavigationStack {
            List {
                Section { ForEach(terms) { GlossaryEntry(term: $0) } }
                Section { NavigationLink("All terms") { GlossaryRoom() } }
            }
            .navigationTitle("On this screen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct ScreenHelp: ViewModifier {
    let terms: [GlossaryTerm]
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showing = true } label: { Image(systemName: "questionmark.circle") }
                        .accessibilityLabel("Explain this screen")
                        .accessibilityIdentifier("screen-help")
                }
            }
            .sheet(isPresented: $showing) { ScreenHelpSheet(terms: terms) }
    }
}

extension View {
    /// Adds a help button to the navigation bar that explains the terms this screen uses.
    func screenHelp(_ terms: GlossaryTerm...) -> some View { modifier(ScreenHelp(terms: terms)) }
}
