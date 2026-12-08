extension WaiverClaimTests {
    func testRivalWaiverSettlementMatchesReleasedClaims() throws {
        let (original, user, former, candidates, outgoing) = try wire()
        let rival = (former + 1) % 32
        var withUserClaim = original
        try withUserClaim.claim(candidates[0].id, releasing: outgoing.id)

        var withRivalClaim = withUserClaim
        withRivalClaim.market?.dead[rival] = []
        for player in withRivalClaim.clubs[rival].players {
            withRivalClaim.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        }
        withRivalClaim.market?.reserves?.openingPriority = [rival, user]
            + withRivalClaim.clubs.indices.filter { $0 != rival && $0 != user }

        var withReceiver = withRivalClaim
        let index = try XCTUnwrap(withReceiver.clubs[former].players.lastIndex { $0.position == .wr })
        withReceiver.clubs[former].players[index].age = 23
        withReceiver.clubs[former].players[index].skills =
            Skills(power: 93, speed: 98, technique: 94, awareness: 96, hands: 98, stamina: 96)
        let receiver = withReceiver.clubs[former].players[index]
        withReceiver.market?.contracts[receiver.id] = try Deal(annual: 750, years: 2, guaranteed: 750, shape: .even)
        try withReceiver.release(receiver.id, from: former)
        XCTAssertTrue(withReceiver.market?.reserves?.waivers.contains { $0.id == receiver.id } == true)
        let release = withReceiver.clubs[rival].depth(at: .wr).last?.id
        for outgoingID in [nil, release] {
            let old = withReceiver.evaluation(of: receiver, for: rival, releasing: outgoingID)
            let new = withReceiver.waiverClaimValuation(of: receiver, for: rival, releasing: outgoingID)
            XCTAssertEqual(old.estimate, new.estimate)
            XCTAssertEqual(old.projectedGrade, new.projectedGrade)
            XCTAssertEqual(old.expectedRole, new.expectedRole)
        }

        let cases: [(String, Career, Int?)] = [("cleared", original, nil), ("gm", withUserClaim, user), ("rival", withRivalClaim, rival),
                     ("receiver", withReceiver, rival)]
        for (label, career, expectedWinner) in cases {
            let checkpoint = try PropertyListEncoder().encode(career)
            let saved = try PropertyListDecoder().decode(Career.self, from: checkpoint)
            XCTAssertEqual(saved, career)

            func settle(released: Bool) -> (career: Career, elapsed: Double) {
                var copy = saved
                let start = DispatchTime.now().uptimeNanoseconds
                if released {
                    copy.settleWaiversBaseline()
                } else {
                    copy.settleWaivers()
                }
                return (copy, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }

            let warm = settle(released: false).career
            let winner = warm.clubs.first { $0.players.contains { $0.id == candidates[0].id } }?.id
            XCTAssertEqual(winner, expectedWinner, label)
            for pair in 0..<12 {
                let old, new: (career: Career, elapsed: Double)
                if pair.isMultiple(of: 2) {
                    old = settle(released: true)
                    new = settle(released: false)
                } else {
                    new = settle(released: false)
                    old = settle(released: true)
                }
                XCTAssertTrue(old.career == new.career, "Waiver decisions differ for \(label), pair \(pair)")
                print("WAIVER_TIMING case=\(label) pair=\(pair) old_ms=\(old.elapsed) candidate_ms=\(new.elapsed)")
            }
        }
    }
}
