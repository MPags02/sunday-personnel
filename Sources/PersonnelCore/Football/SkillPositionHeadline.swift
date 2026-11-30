extension PlayerLine {
    var passingStatLine: String {
        let passing = "\(completions)/\(attempts) comp/att · \(passYards) pass yd · \(passTD) TD · \(interceptions) INT"
        let sacks = "\(sacksTaken) \(sacksTaken == 1 ? "sack" : "sacks") taken"
        if let loss = sackLoss, loss.count == sacksTaken, sacksTaken > 0 {
            return passing + " · " + sacks + " (−\(loss.yards) yd)"
        }
        return passing + " · " + sacks
    }

    func skillPositionHeadline(at position: Position) -> String? {
        let rushing = rushes > 0 ? "\(rushes) \(rushes == 1 ? "carry" : "carries") · \(rushYards) rush yd · \(rushTD) rush TD" : nil
        let receiving = targets > 0 ? "\(catches)/\(targets) rec/tgt · \(receivingYards) rec yd · \(receivingTD) rec TD" : nil

        switch position {
        case .qb:
            guard attempts > 0 || sacksTaken > 0 else { return rushing }
            return passingStatLine + (rushTD > 0 ? " · \(rushTD) rush TD" : "")
        case .rb, .wr, .te:
            if rushing != nil && receiving != nil {
                return "\(rushes) car · \(rushYards) rush yd · \(catches)/\(targets) rec/tgt · \(receivingYards) rec yd · \(rushTD + receivingTD) scrimmage TD"
            }
            return rushing ?? receiving
        default:
            return nil
        }
    }
}
