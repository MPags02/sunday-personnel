import unittest

from audit_simulation import completed_retired_careers, drafted_retirements


class RetiredCareerTests(unittest.TestCase):
    def test_club_and_medical_evidence_ends_at_retirement_and_excludes_midcareer_absences(self):
        retirees = {"7": ({"position": "QB"}, 2026, 2032), "8": ({"position": "C"}, 2026, 2032)}
        seasons = {2026: {"7": {"snaps": 211}}, 2028: {"7": {"snaps": 69}}}
        years = {year: set() for year in range(2026, 2033)}
        career = {"playerHistory": {"7": [{"year": 2029, "club": 4, "development": {"practiceSquad": True}},
                                         {"year": 2030, "club": 4}]}, "injuriesByPlayer": {"7": [{"year": 2031}]}}
        result = completed_retired_careers(retirees, seasons, years, career)
        self.assertEqual(result["years_from_last_snap_to_retirement"], {4: 1})
        self.assertEqual(result["evidence_in_seasons_after_last_snap"],
                         {"practice_squad": 1, "club_record": 1, "medical_record": 1, "no_club_record": 1})

    def test_requires_a_known_draft_and_an_actual_retirement(self):
        career = {
            "draftArchive": {"1": {"collegeClassYear": 2027, "draftSlot": 3},
                             "2": {"collegeClassYear": 2027}, "4": {"collegeClassYear": 2027, "draftSlot": 10}},
            "retirees": [{"athlete": {"id": 1, "name": "Drafted"}, "year": 2030},
                         {"athlete": {"id": 2}, "year": 2030}, {"athlete": {"id": 3}, "year": 2030}],
        }
        self.assertEqual(list(drafted_retirements(career)), ["1"])
        self.assertEqual(drafted_retirements({}), {})

    def test_includes_years_out_of_football_and_preserves_partial_sacks(self):
        retirees = {"1": ({"name": "Returned", "position": "EDGE"}, 2027, 2030),
                    "2": ({"name": "No snaps", "position": "QB"}, 2027, 2029)}
        seasons = {2027: {"1": {"snaps": 140, "defensiveSacks": 1.5}},
                   2029: {"1": {"snaps": 220, "defensiveSacks": 2}}}
        verified = {year: set() for year in range(2027, 2031)}
        result = completed_retired_careers(retirees, seasons, verified)
        self.assertEqual(result["verified_player_seasons"], 7)
        player = result["players"]["1"]
        self.assertEqual(player["last_recorded_snap_year"], 2029)
        self.assertEqual(player["seasons_with_recorded_snaps"], 2)
        self.assertEqual(player["regular_season_totals"]["sacks"], 3.5)
        self.assertIsNone(result["players"]["2"]["last_recorded_snap_year"])
        self.assertEqual(result["players"]["2"]["regular_season_totals"]["passing"], 0)
        verified[2028].add("1")
        self.assertEqual(set(completed_retired_careers(retirees, seasons, verified)["players"]), {"2"})
        del verified[2029]
        self.assertEqual(completed_retired_careers(retirees, seasons, verified)["players"], {})
