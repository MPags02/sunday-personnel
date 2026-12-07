import SwiftUI

struct GameGuide: View {
    let rules: LeagueRules
    @State private var replaying = false

    init(rules: LeagueRules = .standard) {
        self.rules = rules
    }

    var body: some View {
        List {
            Section {
                Button("Replay the welcome tour") { replaying = true }
                    .accessibilityIdentifier("replay-welcome-tour")
                NavigationLink("Glossary") { GlossaryRoom() }
            } footer: {
                Text("The question mark at the top of a screen explains the terms that screen uses.")
            }
            Section("Your first week") {
                Text("Read the owner’s target and inspect the roster before accepting a job. Open Team to compare players and rank your starters. On the Office tab, scout the matchup and advance the week.")
                Text("The head coach and coordinators choose schemes and play calls. Check the box score after the game. Tap a total to see the plays behind it.")
            }
            Section("Scouting and draft night") {
                Text("In Personnel, pin a prospect and choose a football role for your scout to watch on film. Man and zone coverage have separate reports. A second assignment costs another look. Workouts and interviews supply evidence for both roles.")
                Text("On the draft board, choose a position and role to compare players by staff projection or confidence. The public board estimates when each player might go.")
                Text("On the clock, choose a player or take a trade to the trade desk. Your draft-day notes stay with the player into camp.")
            }
            Section("Building a roster") {
                Text("Offer years, salary, guaranteed money and salary loading. Free agents weigh money, security and their chance to play. An offer settles when you resolve the round. Set a fallback when you only need one player at a position.")
                Text("An agent can come back with different terms. Review a free agent’s reply in Personnel or an extension reply on his offer screen. Use the proposed terms or make your own offer while the negotiation is open.")
                Text("Each club has a \(rules.capLabel) annual cap and a \(rules.activeRoster)-player active roster. Use camp to watch reserves and review guarantees. To set the limits for a new custom league, tap the sliders button on the career shelf.")
                Text("In a free agent’s offer, choose Release if signed to name the player who would give up his spot. Review his remaining guarantee and the healthy players left at his position. If two offers use the same spot, your priority order decides which one gets the first chance.")
            }
            Section("Careers and saves") {
                Text("Each career saves on this device after a decision or week. Opening a career restores the last save, with a previous save available for automatic recovery. Use Careers to switch leagues.")
                Text("For a career with a guaranteed job, open Career options. In a standard career, ownership can dismiss you and another club can offer you a job in the same league.")
            }
            Section("Privacy and support") {
                Text("Career files and scouting notes are stored on this device. Support requests open in your browser.")
                Link("Privacy policy", destination: URL(string: "https://github.com/MPags02/sunday-personnel/blob/main/docs/privacy.md")!)
                Link("Get support on GitHub", destination: URL(string: "https://github.com/MPags02/sunday-personnel/issues")!)
            }
        }.navigationTitle("Game guide")
            .sheet(isPresented: $replaying) { WelcomeTour(rules: rules) }
    }
}
