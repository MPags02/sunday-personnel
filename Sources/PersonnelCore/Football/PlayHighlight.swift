public extension PlayEvent {
    /// A play worth stopping for in the broadcast or keeping in the highlight reel.
    var isHighlight: Bool {
        if points > 0 || onside != nil || turnoverLostBy != nil || puntChart?.muff != nil
            || [.interception, .fumble].contains(kind) { return true }
        // A punt's net yards and an ordinary kickoff return are routine. Judge the return itself.
        if [.kickoff, .punt].contains(kind) { return (returnYards ?? 0) >= 40 }
        return yards >= 20
    }
}
