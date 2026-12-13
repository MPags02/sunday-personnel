import SwiftUI

/// The game's own terms in plain words (#449). One entry serves the glossary in the Game guide and in the help
/// sheet on every tab (#493), so a term is explained once and the same way everywhere.
enum GlossaryTerm: String, CaseIterable, Identifiable {
    case overall, ratingTiers, staffRead, potential, mentoring, developmentOutlook
    case prospectRange, confidence, publicBoard, pinnedProspect
    case capRoom, guarantee, salaryLoading, capRollover, staffValuation, biddingRound, fallbackOffer
    case franchiseTag, fifthYearOption, contractPriorities, morale
    case capHit, deadMoney, restructure
    case depthChart, activeRoster, practiceSquad, waivers, injuredReserve
    case standingsColumns, pointsColumns, honorsColumns

    enum Topic: String, CaseIterable, Identifiable {
        case ratings = "Ratings", scouting = "Scouting", contracts = "Contracts", roster = "Roster", league = "League"
        var id: Self { self }
        var terms: [GlossaryTerm] { GlossaryTerm.allCases.filter { $0.topic == self } }
    }

    var id: Self { self }

    var topic: Topic {
        switch self {
        case .overall, .ratingTiers, .staffRead, .potential, .mentoring, .developmentOutlook: .ratings
        case .prospectRange, .confidence, .publicBoard, .pinnedProspect: .scouting
        case .capRoom, .guarantee, .salaryLoading, .capRollover, .staffValuation, .biddingRound, .fallbackOffer,
             .franchiseTag, .fifthYearOption, .contractPriorities, .morale, .capHit, .deadMoney, .restructure: .contracts
        case .depthChart, .activeRoster, .practiceSquad, .waivers, .injuredReserve: .roster
        case .standingsColumns, .pointsColumns, .honorsColumns: .league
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
        case .capHit: "Cap hit"
        case .deadMoney: "Dead money"
        case .restructure: "Restructure"
        case .standingsColumns: "DIV, CONF, STRK, L5"
        case .pointsColumns: "PF, PA, DIFF"
        case .honorsColumns: "AWD, AP1, AP2, PB, CH"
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
            "A prospect you marked on your board. Pins sort to the top of the board and the draft tracker follows them. A pin does not scout the player: spend scouting assignments on him yourself. A multiweek sim can stop when you have assignments to spend on a pinned player, if you turn that on in career options."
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
            "Free agency settles in rounds. Offers from every club are collected, and each player answers when you resolve the round. Until then you can change or withdraw an offer. The spring has six rounds before the draft. A player still unsigned after a round lowers his asking price for the next one, so waiting is cheaper but risks losing him."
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
        case .capHit:
            "What one player counts against the salary cap in a season. The payroll table lists it for every player, and cap room is the cap minus all of them."
        case .deadMoney:
            "Cap charges for a player who is no longer on your roster. Releasing a player shows the dead money and the savings before you confirm."
        case .restructure:
            "Turning part of a player's salary into a bonus to move his cap charges between seasons. The contract screen shows every season before and after."
        case .standingsColumns:
            "Standings columns. DIV is the record inside the division, CONF the record inside the conference, STRK the current winning or losing streak, and L5 the record over the last five games."
        case .pointsColumns:
            "PF is points scored, PA is points allowed, and DIFF is the difference between them."
        case .honorsColumns:
            "Career honors columns. AWD counts Most valuable player and Defender of the year awards, AP1 and AP2 first-team and second-team All-Pro seasons, PB Pro Bowls, and CH championships."
        }
    }
}

/// Every term, one subject at a time. A term opens in place to show its meaning.
struct GlossaryTable: View {
    @State private var topic = GlossaryTerm.Topic.ratings
    @State private var open: GlossaryTerm? = .staffRead

    var body: some View {
        Picker("Glossary subject", selection: $topic) {
            ForEach(GlossaryTerm.Topic.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("glossary-topics")
        SetupCard {
            ForEach(Array(topic.terms.enumerated()), id: \.element) { index, term in
                if index > 0 { Divider() }
                GlossaryEntry(term: term, expanded: open == term) { open = open == term ? nil : term }
            }
        }
    }
}

struct GlossaryEntry: View {
    let term: GlossaryTerm
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(term.title).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                    Spacer(minLength: 4)
                    // The chips a screen draws, so the words and the picture match.
                    ForEach(samples, id: \.self) { RatingChip(range: $0) }
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                if expanded {
                    Text(term.explanation).font(.footnote).foregroundStyle(Color.primary)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(term.title))
        .accessibilityValue(Text(expanded ? term.explanation : "Collapsed"))
        .accessibilityIdentifier("glossary-\(term.rawValue)")
    }

    private var samples: [String] {
        switch term {
        case .staffRead: ["63–67"]
        case .overall: ["81"]
        case .ratingTiers: ["91", "86", "81"]
        default: []
        }
    }
}
