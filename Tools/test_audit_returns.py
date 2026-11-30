import unittest

from audit_simulation import offensive_return_workloads


class ReturnWorkloadTests(unittest.TestCase):
    def test_workloads_keep_kicks_punts_and_unclassified_returns_separate(self):
        seasons = {2034: {
            "7": {"rushes": 338, "catches": 43, "returns": 58, "returnBreakdown": {
                "kickoffs": {"attempts": 33, "yards": 820}, "punts": {"attempts": 25, "yards": 265}}},
            "8": {"rushes": 301, "returns": 4},
            "9": {"rushes": 2, "catches": 100, "returns": 6,
                  "returnBreakdown": {"punts": {"attempts": 1, "yards": -2}, "interceptions": {"attempts": 4}}},
            "4": {"rushes": 300}, "2": {"catches": 60, "returns": 2,
                                         "returnBreakdown": {"interceptions": {"attempts": 2}}},
        }, 2033: {"1": {"rushes": 315}}, 2035: {"7": {"rushes": 305}}}
        roles = {(2034, "7"): ("Walter Chandler", "RB")}
        reports = offensive_return_workloads(seasons, {2033, 2034}, roles)
        self.assertNotIn(2035, reports)
        self.assertIsNone(reports[2033]["300_carry_players"][0]["charted_kickoff_returns"])
        lead, legacy, no_returns = reports[2034]["300_carry_players"]
        self.assertEqual((lead["name"], lead["scrimmage_touches"], lead["charted_kickoff_returns"],
                          lead["charted_punt_returns"], lead["charted_punt_yards"]), ("Walter Chandler", 381, 33, 25, 265))
        self.assertIsNone(legacy["charted_punt_returns"])
        self.assertEqual(legacy["unclassified_returns"], 4)
        self.assertEqual(no_returns["charted_punt_returns"], 0)
        dual = reports[2034]["busiest_offensive_players_with_charted_returns"]
        self.assertEqual([r["player_id"] for r in dual], ["7", "9"])
        self.assertEqual((dual[1]["charted_punt_yards"], dual[1]["unclassified_returns"]), (-2, 1))


if __name__ == "__main__":
    unittest.main()
