import plistlib
import unittest

from audit_simulation import audit, charted_first_rusher, charted_pressure, joining_pressures, rushing_call, rushing_gain_report, scramble_profiles, team_sack_history


class ProtectionAccountingTests(unittest.TestCase):
    def partial_season(self, weekly, season):
        game = {"year": 2026, "week": 1, "fixture": 3, "home": 1, "away": 0, "homePlayers": [9], "awayPlayers": [],
                "homePoints": 0, "awayPoints": 0, "counts": plistlib.dumps(weekly)}
        return {"year": 2026, "history": [], "schedule": [{"id": 3, "week": 1, "homeScore": 0, "awayScore": 0}],
                "leagueGameStats": [game], "statistics": {"9": {"film": season}}}

    def test_weekly_protection_matches_charted_season_totals_including_zero(self):
        weekly = {"chartedPassBlocks": {"9": 18}}
        season = {"sackProtection": {"sets": 18, "sacksAllowed": 0}}
        self.assertFalse(audit(self.partial_season(weekly, season))["accounting_errors"])
        season["sackProtection"]["sacksAllowed"] = 1
        errors = audit(self.partial_season(weekly, season))["accounting_errors"]
        self.assertEqual(errors, {"weekly / season sacksAllowed": 1})

    def test_older_uncharted_blocks_and_a_sack_without_a_matching_assignment(self):
        self.assertFalse(audit(self.partial_season({}, {"passBlocks": 18}))["accounting_errors"])
        errors = audit(self.partial_season({"sacksAllowed": {"9": 1}}, {}))["accounting_errors"]
        self.assertIn("game sacks allowed within charted blocks", errors)

    def test_scramble_groups_weight_dropbacks_and_keep_zero_scrambles(self):
        rows = [(300, 15, 0, 0), (350, 21, 14, 70), (550, 27, 22, 140), (400, 32, 40, 320)]
        result = scramble_profiles(rows)
        self.assertIsNone(result["least often"]["yards_per_scramble"])
        self.assertEqual(result["middle half"]["sack_pct"], 5.33)
        self.assertEqual(result["most often"]["scramble_pct"], 10)

    def test_run_length_and_available_field_by_call(self):
        samples = {"Scrambles": [(0, 80), (10, 10), (20, 21), (7, 7)],
                   "Designed keeps": [(-2, 30)], "Kneels": [(-1, 24)]}
        rows = rushing_gain_report(samples)
        self.assertEqual(rows["Scrambles"]["gains_10_plus"], 2)
        self.assertEqual(rows["Scrambles"]["gains_20_plus"], 1)
        self.assertEqual(rows["Scrambles"]["carries_with_20_yards_available"], 2)
        self.assertEqual(rows["Scrambles"]["yards_per_carry"], 9.25)
        self.assertEqual(rows["Designed keeps"]["no_gain_or_loss"], 1)
        self.assertEqual(rushing_call({"kind": "fumble", "readOption": {"kept": True}}), "Designed keeps")
        self.assertEqual(rushing_call({"kind": "run", "readOption": {"kept": False}}), "Option handoffs")
        self.assertEqual(rushing_call({"kind": "run", "sneak": {}}), "QB sneaks")
        self.assertEqual(rushing_call({"kind": "run"}), "Uncharted carries")
        self.assertEqual(rushing_call({"kind": "scramble"}), "Scrambles")

    def test_late_duplicate_and_unassigned_rushers_cannot_join_a_pressure(self):
        film = {"pressured": True, "result": "caught", "pressureTime": 1.83, "actionTime": 1.97,
                "blitz": {"rusherID": 45, "displaced": {"rusherID": 72}},
                "additionalPressures": [{"rusherID": 72, "arrival": 1.93}]}
        play = {"id": 19, "pass": film, "rusherID": 51, "defensiveUnit": [51, 72, 45, 12]}
        self.assertEqual(joining_pressures(play), film["additionalPressures"])
        for defender, arrival in ((51, 1.83), (72, 1.80), (72, 1.99), (12, 1.93), (91, 1.93)):
            with self.subTest(defender=defender, arrival=arrival), self.assertRaises(ValueError):
                joining_pressures({**play, "pass": {**film, "additionalPressures": [{"rusherID": defender, "arrival": arrival}]}})
        for change in ({"pressured": False}, {"result": "scrambled"},
                       {"additionalPressures": film["additionalPressures"] * 2}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                joining_pressures({**play, "pass": {**film, **change}})
        self.assertEqual(joining_pressures({"id": 19, "pass": {"pressured": True}}), [])

    def test_the_trailing_interior_rusher_can_join_a_pressure(self):
        # With both defensive tackles charted (#430), the one who trailed is a named duel that can join.
        film = {"pressured": True, "result": "caught", "pressureTime": 1.83, "actionTime": 1.97,
                "oppositeInterior": {"blockerID": 14, "rusherID": 73},
                "additionalPressures": [{"rusherID": 73, "arrival": 1.9}]}
        play = {"id": 21, "pass": film, "rusherID": 51, "defensiveUnit": [51, 73, 12]}
        self.assertEqual(joining_pressures(play), film["additionalPressures"])
        with self.assertRaises(ValueError):
            joining_pressures({**play, "pass": {k: v for k, v in film.items() if k != "oppositeInterior"}})

    def test_a_free_rusher_who_forced_the_play_leads_a_charted_pressure(self):
        # From #446 the first free rusher who forced the passer's hand is the charted pressure, whoever was nearest.
        film = {"pressured": True, "forcedPressure": True, "result": "thrownAway", "pressureTime": 2.2, "actionTime": 2.5,
                "proximity": {"time": 1.9, "lane": "Interior", "rusherID": 72},
                "otherRush": {"blockerID": 3, "rusherID": 72},
                "additionalPressures": [{"rusherID": 72, "arrival": 2.4}]}
        play = {"id": 22, "pass": film, "rusherID": 51, "defensiveUnit": [51, 72, 12]}
        self.assertTrue(charted_pressure(film))
        self.assertEqual(charted_first_rusher(play), 51)
        self.assertEqual(joining_pressures(play), film["additionalPressures"])
        # A free rusher whose threat changed nothing is not a pressure, even within reach.
        self.assertFalse(charted_pressure({**film, "forcedPressure": False}))
        # Earlier rusher arrivals than the first free threat cannot join it.
        with self.assertRaises(ValueError):
            joining_pressures({**play, "pass": {**film, "additionalPressures": [{"rusherID": 72, "arrival": 2.0}]}})

    def test_the_first_rusher_within_reach_leads_a_charted_pressure(self):
        # An engaged rusher drove his blocker into the pocket before anyone came free.
        film = {"pressured": False, "result": "caught", "pressureTime": 3.4, "actionTime": 2.9,
                "proximity": {"time": 2.6, "lane": "Interior", "rusherID": 72},
                "otherRush": {"blockerID": 3, "rusherID": 72},
                "additionalPressures": [{"rusherID": 51, "arrival": 2.8}]}
        play = {"id": 20, "pass": film, "rusherID": 51, "defensiveUnit": [51, 72, 12]}
        self.assertTrue(charted_pressure(film))
        self.assertEqual(charted_first_rusher(play), 72)
        # The first rusher to come free can join it.
        self.assertEqual(joining_pressures(play), film["additionalPressures"])
        for arrival in (2.5, 3.0):
            with self.subTest(arrival=arrival), self.assertRaises(ValueError):
                joining_pressures({**play, "pass": {**film, "additionalPressures": [{"rusherID": 51, "arrival": arrival}]}})
        # Within reach only after the ball left: no pressure, and no one can join one.
        late = {**film, "proximity": {**film["proximity"], "time": 3.0}}
        self.assertFalse(charted_pressure(late))
        with self.assertRaises(ValueError):
            joining_pressures({**play, "pass": late})
        # Older tape without the proximity chart keeps the first rusher to come free.
        older = {k: v for k, v in film.items() if k != "proximity"}
        self.assertFalse(charted_pressure(older))
        self.assertTrue(charted_pressure({**older, "pressured": True}))
        self.assertEqual(charted_first_rusher({**play, "pass": older}), 51)

    def test_the_trailing_edge_can_join_a_pressure_from_the_far_side(self):
        film = {"pressured": True, "result": "incomplete", "pressureTime": 2.0, "actionTime": 2.4,
                "otherRush": {"rusherID": 61}, "farEdge": {"rusherID": 51}, "farEdgeLed": True,
                "oppositeEdge": {"rusherID": 72}, "additionalPressures": [{"rusherID": 72, "arrival": 2.3}]}
        play = {"id": 20, "pass": film, "rusherID": 51, "defensiveUnit": [51, 72, 61, 12]}
        self.assertEqual(joining_pressures(play), film["additionalPressures"])
        older = {key: value for key, value in film.items() if key != "oppositeEdge"}
        with self.assertRaises(ValueError):
            joining_pressures({**play, "pass": older})

    def test_team_sack_changes_require_the_same_club_in_consecutive_seasons(self):
        report = team_sack_history({(2027, 5): 96, (2028, 5): 13, (2030, 5): 58, (2028, 8): 28})
        self.assertEqual(report["stat"], "sacks_taken")
        self.assertEqual(report["consecutive_team_seasons"], 1)
        self.assertEqual(report["largest_year_to_year_changes"][0]["change"], -83)

    def test_team_sack_leaders_attribute_a_shared_sack_to_one_defense_and_its_opponent(self):
        games = []
        for index in range(272):
            counts = {}
            if index == 0:
                counts = {"passAttempts": {"11": 20, "21": 30}, "halfSackUnits": {"13": 1, "14": 1},
                          "chartedPassBlocks": {"22": 19}, "sacksAllowed": {"22": 1}}
            games.append({"year": 2030, "week": index % 18 + 1, "fixture": index, "home": 1, "away": 2,
                          "homePlayers": [11, 13, 14], "awayPlayers": [21, 22], "homePoints": 0, "awayPoints": 0,
                          "counts": plistlib.dumps(counts)})
        career = {"year": 2031, "history": [{"year": 2030}], "schedule": [], "leagueGameStats": games,
                  "playerHistory": {"11": [{"year": 2030, "line": {"attempts": 20}}]}}
        report = audit(career)["team_sack_leaders_by_season"][2030]
        offense, defense = report["sacks_taken"][0], report["sacks_made"][0]
        self.assertEqual((offense["club"], defense["club"]), (2, 1))
        self.assertEqual((offense["sacks_taken"], defense["sacks_made"], offense["pass_attempts"]), (1, 1, 30))
        self.assertEqual(offense["sack_pct"], defense["sack_pct"])
        self.assertEqual(offense["games"][0]["blocker_sacks_charged"], {"22": 1})
        self.assertNotIn("blocker_sacks_charged", defense["games"][0])
        games.pop()
        self.assertNotIn(2030, audit(career)["team_sack_leaders_by_season"])


if __name__ == "__main__":
    unittest.main()
