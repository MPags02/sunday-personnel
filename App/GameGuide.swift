import SwiftUI

struct GameGuide: View {
    var body: some View {
        List {
            Section("Your first week") {
                Text("Read the owner’s target and inspect the roster before accepting a job. Open Team to compare players and rank your starters. On the Office tab, scout the matchup and advance the week.")
                Text("The head coach and coordinators choose schemes and play calls. Check the box score after the game. Tap a total to see the plays behind it.")
            }
            Section("Scouting and draft night") {
                Text("In Personnel, pin a prospect you want to follow. Film, workouts and interviews answer different questions and use one of your staff’s assignments. The public projection estimates when a player might go. Your staff estimates what he could do for your club.")
                Text("On the clock, choose a player or take a trade to the trade desk. Your draft-day notes stay with the player into camp.")
            }
            Section("Building a roster") {
                Text("Offer years, salary, guaranteed money and salary loading. Free agents weigh money, security and their chance to play. An offer settles when you resolve the round. Set a fallback when you only need one player at a position.")
                Text("Each club starts with a fixed $255 million annual cap in a new career. Use camp to watch reserves, review guarantees and reach a 53-player active roster.")
            }
            Section("Careers and saves") {
                Text("Each career saves on this device after a decision or week. Opening a career restores the last save, with a previous save available for automatic recovery. Use Careers to switch leagues.")
                Text("For a career with a guaranteed job, open Career options. In a standard career, ownership can dismiss you and another club can offer you a job in the same league.")
            }
        }.navigationTitle("Game guide")
    }
}
