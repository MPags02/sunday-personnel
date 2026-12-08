
extension RivalExtensionTests {
    func testOpeningWeekQuoteReviewMatchesTheReleasedMarketAcrossCareerAges() throws {
        let baseURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseURL) }
        var career = Career(seed: 64511)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true

        func sample(_ original: Career, released: Bool) -> (career: Career, milliseconds: Double) {
            var copy = original
            let start = DispatchTime.now().uptimeNanoseconds
            if released {
                copy.reviewRivalVeteranExtensionsBaseline()
            } else {
                copy.reviewRivalVeteranExtensions()
            }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            return (copy, Double(elapsed) / 1_000_000)
        }

        let (funded, player, _, _) = try extensionFixture()
        let fundedControl = sample(funded, released: true)
        let fundedTrial = sample(funded, released: false)
        XCTAssertNotNil(fundedTrial.career.market?.extensions[player.id])
        XCTAssertTrue(fundedControl.career == fundedTrial.career)

        for age in 1...30 {
            while !career.seasonEnded { try career.advanceWeek() }
            try career.openRetention()
            try career.openFreeAgency()
            for _ in 0..<6 { try career.resolveMarketRound() }
            try career.beginDraft()
            while career.market?.phase == .draft {
                let available = try XCTUnwrap(career.draft?.board.filter { $0.teamID == nil }.min {
                    ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
                })
                try career.chooseProspect(available.id)
            }
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
            if ![1, 15, 30].contains(age) { continue }

            let directory = baseURL.appendingPathComponent(String(age), isDirectory: true)
            let disk = CareerDisk(directory: directory)
            try disk.save(career)
            let checkpoint = try disk.resume(career.id)
            XCTAssertNil(checkpoint.notice)
            XCTAssertEqual(checkpoint.career.week, 1)
            let original = checkpoint.career
            let warmControl = sample(original, released: true)
            let warmTrial = sample(original, released: false)
            XCTAssertTrue(warmControl.career == warmTrial.career, "Initial match failed at age \(age)")
            let extensions = Set(warmTrial.career.market?.extensions.keys.map { $0 } ?? [])
                .subtracting(original.market?.extensions.keys.map { $0 } ?? [])
            for pair in 0..<10 {
                let control, trial: (career: Career, milliseconds: Double)
                if pair.isMultiple(of: 2) {
                    control = sample(original, released: true)
                    trial = sample(original, released: false)
                } else {
                    trial = sample(original, released: false)
                    control = sample(original, released: true)
                }
                XCTAssertTrue(control.career == trial.career, "Unmatched contracts or moves at age \(age) pair \(pair)")
                print("EXTENSION_QUOTES age=\(age) pair=\(pair) added=\(extensions.count) "
                      + "original_ms=\(control.milliseconds) candidate_ms=\(trial.milliseconds)")
            }
            try FileManager.default.removeItem(at: directory)
        }
    }
}
