import Foundation

extension Formation {
    func complementaryPattern(for attack: Attack, excluding reserved: Int?, draw: inout RandomSource) -> (slot: Int, deep: Bool) {
        let call: (vertical: Double, slot: Double, tightEnd: Double)
        switch attack {
        case .quick: call = (0.24, 0.90, 0.66)
        case .spread: call = (0.71, 0.82, 0.45)
        case .protected: call = (0.63, 0.48, 0.40)
        case .zone: call = (0.38, 0.65, 0.80)
        }
        let deep = draw.unit() < call.vertical
        let slots = (7...10).filter { offense[$0].id != target.id && offense[$0].id != reserved }
        let weights = slots.map { slot -> Double in
            let player = offense[slot]
            // A lead back in 21 personnel releases late into the flat, a short option rather than a designed read (#420).
            let positionWeight = slot <= 8 ? 1 : slot == personnel.leadBackSlot ? 0.3
                : (player.position == .te ? call.tightEnd : call.slot)
            let feet = deep ? 0.46 : 0.25
            let skill = player.skills.speed * feet + player.skills.technique * (0.74 - feet) + player.skills.hands * 0.26
            let tendency = (player.style.vertical - 0.5) * (deep ? 0.22 : -0.22)
            let fit = max(0.60, min(1.45, 1 + (skill - 65) / 55 + tendency))
            return positionWeight * fit
        }
        var remaining = draw.unit() * weights.reduce(0, +)
        // Both outside receivers release. At least one remains after the first read is assigned.
        var selected = slots[0]
        for (slot, weight) in zip(slots, weights) {
            selected = slot
            remaining -= weight
            if remaining <= 0 { break }
        }
        return (selected, deep)
    }

    func progressionRoute(for attack: Attack, outlet: Athlete, duties: CoverageDuties,
                          safetyDown: Bool, draw: inout RandomSource, rushing blitzer: Int? = nil,
                          planned: (slot: Int, deep: Bool)? = nil) -> SecondRoute {
        let (selected, deep) = planned ?? complementaryPattern(for: attack, excluding: outlet.id, draw: &draw)
        let matches: [Int]
        if selected <= 8 { matches = [selected, 6, 4, 5, 9, 10] }
        else if deep { matches = [10, 9, 6, 5, 4] }
        else { matches = selected == 9 ? [5, 4, 6, 9, 10] : [6, 4, 5, 10, 9] }
        let defender = (matches + [7,8,4,5,6,9,10]).lazy.map { defense[$0] }.first {
            $0.id != duties.short.id && $0.id != duties.deep.id && $0.id != duties.outlet.id &&
                $0.id != blitzer && (!safetyDown || $0.id != defense[9].id)
        }!
        return SecondRoute(receiver: offense[selected], defender: defender, deep: deep)
    }
}
