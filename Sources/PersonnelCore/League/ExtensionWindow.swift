/// Whether a club can open extension talks with one of its players, and the reason when it cannot (#539).
public enum ExtensionStatus: Equatable {
    public enum Closure: Equatable {
        /// The season review: the old league year is over and the new one has not started.
        case leagueYearClosed
        case alreadyExtended
        /// His club already gave him a new contract this league year: a retention re-signing or the deal that ended a holdout.
        case newContractThisYear
        /// A rookie contract cannot be renegotiated until this league year.
        case rookieContract(until: Int)
        case notUnderContract
    }

    case open
    case closed(Closure)

    /// One line for the contract screen. Nil when talks are open.
    public var reason: String? {
        guard case .closed(let closure) = self else { return nil }
        switch closure {
        case .leagueYearClosed: return "Extensions reopen when the new league year starts."
        case .alreadyExtended: return "He already has an extension in place."
        case .newContractThisYear: return "He signed a new contract this league year."
        case .rookieContract(let year): return "His rookie contract can be extended from \(year)."
        case .notUnderContract: return "He is not under contract with the club."
        }
    }
}

public extension Career {
    /// Extension talks are open from the new league year (retention) through the season, whatever is left on the
    /// deal. A drafted player must finish three seasons first and an undrafted player two, as in the NFL. A holdout's
    /// club can always replace the deal he is holding out over (#272).
    func extensionStatus(for playerID: Int) -> ExtensionStatus {
        guard let ledger = market else { return .closed(.notUnderContract) }
        if let closure = ledger.extensionClosure(for: playerID) { return .closed(closure) }
        if let holdouts = ledger.holdouts, holdouts.year == personnelYear, holdouts.players[playerID]?.ended == .extended {
            return .closed(.newContractThisYear)
        }
        if !ledger.isHoldingOut(playerID), let current = ledger.contracts[playerID],
           let opens = rookieExtensionYear(for: playerID, current: current), opens > personnelYear {
            return .closed(.rookieContract(until: opens))
        }
        return .open
    }

    func canExtend(_ playerID: Int) -> Bool { extensionStatus(for: playerID) == .open }

    /// The first league year a player who entered through a draft class may renegotiate. Nil when no class is on file.
    internal func rookieExtensionYear(for playerID: Int, current: Deal) -> Int? {
        // A class is filed in the archive when its first season opens. Until then it is still on the draft board.
        let filed = prospectArchive.prospect(for: playerID)
        let onBoard = filed == nil
            ? draft?.selected.first { $0.id == playerID } ?? draft?.board.first { $0.id == playerID } : nil
        let prospect = filed ?? onBoard
        guard let classYear = prospect?.collegeClassYear ?? prospect?.selectionProjection?.year
                ?? onBoard.flatMap({ _ in draft?.year }) ?? current.fifthYearDraftClass else { return nil }
        let drafted = prospect?.draftSlot != nil || current.fifthYearDraftClass != nil
        return classYear + (drafted ? 3 : 2)
    }
}
