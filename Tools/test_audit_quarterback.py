import unittest
from collections import Counter, defaultdict

from audit_simulation import (audit, audit_plays, defensive_sack_seasons, quarterback_pressure_by_experience,
                              high_passing_seasons, passer_schedule_context, passer_year_changes, quarterback_read_history, record_lead_passer,
                              record_passing_depth, passing_work_by_final_margin)


class PassingWorkByResultTests(unittest.TestCase):
    def test_qualifying_passers_count_their_own_throws_in_each_result(self):
        games = {
            "1": [(9, 40, 300), (8, 39, 280), (-9, 37, 260), (-8, 43, 290), (0, 41, 300)],
            "2": [(12, 45, 310)] * 15,
            "3": [(12, 4, 20)],
        }
        report = passing_work_by_final_margin(games)
        ordinary = report["under 4500 passing yards"]
        self.assertEqual(ordinary["passers"], 1)
        counts = ordinary["by_final_margin"]
        self.assertEqual(counts["win by 9+"]["40_attempt_games"], 1)
        self.assertEqual(counts["win by 1–8"]["40_attempt_games"], 0)
        self.assertEqual(counts["loss by 9+"]["passing_yards"], 260)
        self.assertEqual(counts["loss by 1–8"]["attempts"], 43)
        self.assertEqual(counts["tie"]["mean_attempts"], 41)
        leaders = report["4500+ passing yards"]["by_final_margin"]["win by 9+"]
        self.assertEqual((leaders["appearances"], leaders["attempts"], leaders["mean_attempts"]), (15, 675, 45))


class QuarterbackFilmTests(unittest.TestCase):
    def test_opponent_comparison_excludes_the_passers_own_games_and_weights_by_attempts(self):
        defenses = {
            4: {"1": {"attempts": 150, "yards": 1500}, "2": {"attempts": 100, "yards": 700}},
            7: {"1": {"attempts": 50, "yards": 250}, "3": {"attempts": 10, "yards": 20}},
            9: {"4": {"attempts": 245, "yards": 1900}},
        }
        players = passer_schedule_context(2034, defenses, {(2034, "1"): ("Casey", "QB")})
        self.assertEqual(set(players), {"1", "4"})
        starter = players["1"]
        self.assertEqual(starter["name"], "Casey")
        self.assertEqual(starter["attempts_with_opponent_comparison"], 200)
        self.assertEqual(starter["other_passers_yards_per_attempt"], 5.75)
        self.assertEqual(starter["yards_per_attempt_above_opponents_average"], 3)
        self.assertIsNone(players["4"]["yards_per_attempt_above_opponents_average"])

    def test_yearly_passer_changes_distinguish_opportunity_from_efficiency(self):
        weekly = {2032: {"1": (485, 0, 3639, 0), "2": (400, 0, 2800, 0),
                         "3": (199, 0, 800, 0), "4": (200, 0, 1500, 0)},
                  2033: {"1": (664, 0, 5802, 0), "2": (360, 0, 2520, 0),
                         "3": (700, 0, 6000, 0), "4": (200, 0, 1500, 0)},
                  2035: {"1": (550, 0, 4100, 0)}, 2036: {"1": (550, 0, 4250, 0)}}
        changes = passer_year_changes(weekly, {(2033, "1"): ("Liam Spencer", "QB")})
        self.assertEqual(set(changes), {2033, 2036})
        year = changes[2033]
        self.assertEqual(year["passers_with_200_attempts_in_both_seasons"], 3)
        gain = year["largest_gain"]
        self.assertEqual((gain["name"], gain["yard_change"]), ("Liam Spencer", 2163))
        self.assertEqual(gain["yards_from_attempt_change_at_previous_rate"], round(179 * 3639 / 485, 1))
        self.assertEqual(gain["yard_change"], gain["yards_from_attempt_change_at_previous_rate"] +
                         gain["yards_from_rate_change_at_current_attempts"])
        self.assertEqual(year["largest_loss"]["yards_from_rate_change_at_current_attempts"], 0)
        self.assertIsNone(changes[2036]["largest_loss"])
        self.assertEqual(changes[2036]["largest_gain"]["yards_from_rate_change_at_current_attempts"], 150)

    def test_high_passing_seasons_keep_actual_attempts_and_break_streaks_across_missing_years(self):
        weekly = {2030: {"1": (625, 0, 5000, 0), "2": (640, 0, 4999, 0)},
                  2031: {"1": (610, 0, 5020, 0), "3": (467, 0, 4499, 0)},
                  2033: {"1": (575, 0, 5100, 0)}, 2034: {}}
        names = {(year, "1"): ("Test Passer", "QB") for year in weekly}
        stats = high_passing_seasons(weekly, names)
        self.assertEqual(stats["by_year"][2030]["players_with_4500_yards"], 2)
        self.assertEqual(stats["by_year"][2030]["five_thousand_yard_passers"],
                         [{"player": "1", "name": "Test Passer", "passing_yards": 5000, "attempts": 625, "yards_per_attempt": 8.0}])
        self.assertEqual(stats["consecutive_five_thousand_yard_seasons"], [{"player": "1", "name": "Test Passer", "years": [2030, 2031]}])
        self.assertEqual(stats["by_year"][2034]["five_thousand_yard_passers"], [])
        self.assertNotIn(2032, stats["by_year"])

    def test_named_targets_use_air_depth_and_keep_yards_after_catch_signed(self):
        def snap(qb, kind, target=None, air=None, yards=0, spot=50):
            film = {} if air is None else {"targetAirYards": air, "pressured": False}
            return {"passerID": qb, "kind": kind, "targetID": target, "yards": yards, "spot": spot, "pass": film}
        ledger = {}
        record_passing_depth(ledger, 2030, {"events": [
            snap(1, "completion", 2, -3, 6), snap(1, "completion", 2, 8, 5),
            snap(1, "completion", 2, 23, 19, 81), snap(1, "interception", 2, 12),
            snap(1, "incompletion"), snap(1, "sack"), snap(3, "incompletion", 4)]})
        record_passing_depth(ledger, 2031, {"events": [snap(1, "incompletion", 2, 4)]})
        qb = ledger[2030]["1"]
        self.assertEqual((qb["attempts"], qb["untargeted"]), (5, 1))
        self.assertEqual([qb["depths"][k]["yards_after_catch"] for k in ("Behind line", "5–9", "20+")], [9, -3, 0])
        self.assertEqual(qb["depths"]["10–19"]["interceptions"], 1)
        self.assertNotIn("targets_with_pressure_chart", ledger[2030]["3"]["depths"]["Uncharted"])
        self.assertEqual(ledger[2031]["1"]["depths"]["0–4"]["targets"], 1)

    def test_individual_quarters_include_relief_passer_spikes_loss_and_overtime(self):
        def play(index, qb, period, kind, **fields):
            return {"id": index, "offenseID": 1, "passerID": qb, "kind": kind, "quarter": period,
                    "seconds": 60, "points": 0, **fields}
        game = {"homeID": 0, "awayID": 1, "homePoints": 0, "awayPoints": 0, "playedFixture": {"scheduled": 1},
                "events": [play(1, 5, 1, "completion", yards=-3), play(2, 5, 3, "sack"),
                           play(3, 8, 4, "incompletion", spike=True), play(4, 8, 5, "interception")],
                "players": {"5": {"attempts": 1, "completions": 1, "passYards": -3, "sacksTaken": 1},
                            "8": {"attempts": 2, "spikes": 1, "interceptions": 1}}}
        passers = {}
        audit_plays(game, defaultdict(Counter), defaultdict(Counter), passer_periods=passers)
        starting, relief = passers["5"]["quarters"], passers["8"]["quarters"]
        self.assertEqual(passers["8"]["club"], 1)
        self.assertEqual([row["passYards"] for row in starting], [-3, 0, 0, 0, 0])
        self.assertEqual([row["sacksTaken"] for row in starting], [0, 0, 1, 0, 0])
        self.assertEqual([row["attempts"] for row in relief], [0, 0, 0, 1, 1])
        self.assertEqual(relief[4]["interceptions"], 1)

    def test_unmeasured_sacks_remain_distinct_from_a_measured_zero(self):
        events = [{"id": i, "offenseID": 0, "quarter": q, "seconds": 70, "kind": "sack", "passerID": 7, **details}
                  for i, (q, details) in enumerate([(1, {}), (1, {"yards": -4}), (2, {"yards": 0})])]
        game = {"homeID": 0, "awayID": 1, "homePoints": 0, "awayPoints": 0, "events": events,
                "playedFixture": {"scheduled": 1}, "players": {"7": {"sacksTaken": 3, "sackLoss": {"count": 3, "yards": 10}}}}
        stats, distribution = {}, []
        audit_plays(game, defaultdict(Counter), defaultdict(Counter), passer_periods=stats, sack_losses=distribution)
        first, second, idle, _ = stats["7"]["quarters"]
        self.assertEqual((first["sacksTaken"], first["sacksWithYardage"], first["sackYardsLost"]), (2, 1, None))
        self.assertEqual((second["sacksTaken"], second["sacksWithYardage"], second["sackYardsLost"]), (1, 1, 0))
        self.assertEqual((idle["sacksTaken"], idle["sacksWithYardage"], idle["sackYardsLost"]), (0, 0, 0))
        self.assertEqual(distribution, [4, 0])
        game["players"]["7"]["sackLoss"]["yards"] = 3
        with self.assertRaisesRegex(ValueError, "sacks lost"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter))

    def test_two_way_back_and_untouched_target_keep_their_real_quarters(self):
        def snap(period, kind, **fields):
            return {"id": period, "offenseID": 0, "kind": kind, "quarter": period,
                    "seconds": 60, "points": 0, **fields}
        game = {"homeID": 0, "awayID": 1, "homePoints": 6, "awayPoints": 0,
                "playedFixture": {"scheduled": 1},
                "events": [snap(1, "incompletion", targetID=12, passerID=7),
                           snap(2, "completion", targetID=4, passerID=7, yards=8),
                           snap(4, "fumble", carrierID=4, yards=-3),
                           snap(5, "run", carrierID=4, yards=5, points=6, scoringTeam=0)],
                "players": {"4": {"catches": 1, "targets": 1, "receivingYards": 8,
                                  "rushes": 2, "rushYards": 2, "rushTD": 1},
                            "7": {"attempts": 2, "completions": 1, "passYards": 8},
                            "12": {"targets": 1}}}
        touches = {}
        audit_plays(game, defaultdict(Counter), defaultdict(Counter), touch_periods=touches)
        self.assertEqual(set(touches), {"4", "12"})
        self.assertEqual(touches["4"]["club"], 0)
        quarters = touches["4"]["quarters"]
        self.assertEqual([r["rushYards"] for r in quarters], [0, 0, 0, -3, 5])
        self.assertEqual([r["receivingYards"] for r in quarters], [0, 8, 0, 0, 0])
        self.assertEqual([r["rushTD"] for r in quarters], [0, 0, 0, 0, 1])
        self.assertEqual([r["targets"] for r in touches["12"]["quarters"]], [1, 0, 0, 0, 0])
        game["players"]["4"]["rushTD"] = 0
        with self.assertRaisesRegex(ValueError, "rushTD"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter))

    def test_clock_spike_is_an_attempt_without_a_receiver_or_a_coverage_read(self):
        game = {"homeID": 0, "awayID": 1, "homePoints": 0, "awayPoints": 0, "playedFixture": {"scheduled": 3},
                "events": [{"id": 1, "kind": "incompletion", "spike": True, "quarter": 4, "seconds": 9,
                            "offenseID": 0, "passerID": 9}], "players": {"9": {"attempts": 1, "spikes": 1}}}
        periods, scores = defaultdict(Counter), defaultdict(Counter)
        audit_plays(game, periods, scores, require_read_charts=True)
        self.assertEqual(sum(row["pass"] for row in periods.values()), 0)
        del game["players"]["9"]["spikes"]
        with self.assertRaisesRegex(ValueError, "spikes"):
            audit_plays(game, periods, scores, require_read_charts=True)

    def test_a_spike_leaves_a_complete_passing_chart_and_partial_coverage_is_still_unknown(self):
        reads = {"deep": 50, "short": 152, "deepPressures": 22, "shortPressures": 38, "attempts": 200}
        full = {"attempts": 201, "spikes": 1, "film": {"deepAttempts": 30, "quarterbackReads": reads}}
        seasons = {2028: {"3": full}, 2029: {"3": {**full, "attempts": 202}}}
        rows = quarterback_read_history(seasons, set(seasons), {})["3"]
        self.assertEqual((rows[0]["attempts"], rows[0]["route_attempts"], rows[0]["downfield_route_throw_pct"]), (201, 200, 15.0))
        self.assertNotIn("downfield_route_throw_pct", rows[1])

    def test_pressure_to_release_distinguishes_checkdowns_throwaways_and_uncharted_plays(self):
        def snap(index, film):
            return {"id": index, "passerID": 9, "quarter": 1, "offenseID": 0, "kind": "incompletion", "pass": film}
        game = {"homeID": 0, "awayID": 1, "homePoints": 0, "awayPoints": 0, "playedFixture": {"scheduled": 1},
                "events": [snap(1, {"pressured": True, "pressureTime": 2, "actionTime": 2, "result": "thrownAway"}),
                           snap(2, {"pressured": True, "pressureTime": 2, "actionTime": 2.25, "target": "outlet"}),
                           snap(3, {"pressured": True}), snap(4, {"pressured": False, "actionTime": 2})],
                "players": {"9": {"attempts": 4}}}
        times = defaultdict(list)
        audit_plays(game, defaultdict(Counter), defaultdict(Counter), rush_clock=times)
        self.assertEqual(times["pressure_to_release"], [0, 0.25])
        self.assertEqual(times["pressure_to_outlet"], [0.25])
        self.assertEqual(times["pressure_to_throwaway"], [0])
        game["events"][1]["pass"]["actionTime"] = 1.9
        with self.assertRaisesRegex(ValueError, "precedes charted pressure"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter), rush_clock=defaultdict(list))

    def test_sack_and_short_throw_rebuild_two_first_reads_but_one_attempt(self):
        reads = {"deep": 1, "short": 1, "deepPressures": 1, "shortPressures": 0, "attempts": 1}
        game = {"homeID": 0, "awayID": 1, "homePoints": 0, "awayPoints": 0, "playedFixture": {"scheduled": 3},
                "events": [{"id": 1, "kind": "sack", "quarter": 1, "offenseID": 0, "passerID": 9,
                            "pass": {"lookedDeep": True, "pressured": True}},
                           {"id": 2, "kind": "incompletion", "quarter": 2, "offenseID": 0, "passerID": 9,
                            "pass": {"lookedDeep": False, "pressured": False}}],
                "players": {"9": {"sacksTaken": 1, "attempts": 1, "film": {"quarterbackReads": reads}}}}
        def check():
            return audit_plays(game, defaultdict(Counter), defaultdict(Counter))

        self.assertEqual(check(), 1)
        reads["deepPressures"] = 0
        with self.assertRaisesRegex(ValueError, "first-read deepPressures"):
            check()
        del game["players"]["9"]["film"]
        self.assertEqual(check(), 1)
        with self.assertRaisesRegex(ValueError, "missing first-read totals"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter), require_read_charts=True)

    def test_saved_season_checks_allow_partial_film_and_flag_impossible_counts(self):
        reads = {"deep": 30, "short": 20, "deepPressures": 12, "shortPressures": 0, "attempts": 45}
        career = {"year": 2026, "history": [], "schedule": [],
                  "statistics": {"9": {"attempts": 200, "film": {"quarterbackReads": reads}}}}
        self.assertEqual(audit(career)["accounting_errors"], {})
        reads.update(deepPressures=31, attempts=205)
        self.assertEqual(audit(career)["accounting_errors"], {
            "pressures within deep reads": 1, "charted QB attempts within official attempts": 1,
            "charted QB attempts within reads": 1})

    def test_pressure_by_experience_preserves_legacy_and_unqualified_season_boundaries(self):
        career = {"draftArchive": {"9": {"collegeClassYear": 2027}, "22": {"collegeClassYear": 2026}}}
        reads = {"deep": 58, "short": 157, "deepPressures": 12, "shortPressures": 38, "attempts": 199}
        full = {"attempts": 200, "spikes": 1, "sacksTaken": 14, "rushes": 5, "film": {"quarterbackReads": reads},
                "rushUsage": {"runs": ["Scrambles", {"carries": 2}, "Kneels", {"carries": 2}], "sneaks": {"carries": 1}}}
        seasons = {2027: {"9": full, "22": dict(full, rushes=6), "44": {"attempts": 220, "sacksTaken": 6}},
                   2028: {"9": dict(full, attempts=199), "22": dict(full, sacksTaken=13)},
                   2029: {"9": full}}
        ids = {(year, key): ("QB", "QB") for year, rows in seasons.items() for key in rows}
        report = quarterback_pressure_by_experience(career, seasons, {2027, 2028}, ids)
        self.assertEqual(report["rookies"]["pressures_ending_in_sacks_pct"], 28)
        self.assertEqual(report["rookies"]["pressure_pct"], 23.3)
        for label in ("second season", "third season or later", "entry year unknown"):
            self.assertEqual(report[label]["qualified_player_seasons"], 1)
            self.assertNotIn("pressures_ending_in_sacks_pct", report[label])
        self.assertEqual(report["entry year unknown"]["official_sacks_taken"], 6)

    def test_weekly_volumes_keep_relief_lines_separate_and_preserve_signed_yards(self):
        volume = defaultdict(lambda: defaultdict(Counter))
        big = []
        game = {"fixture": 12, "week": 4}
        ids = {(2032, "4"): ("Devon Archer", "QB")}
        box = {"passAttempts": {"4": 40, "5": 40, "6": 7, "8": 50}, "passing": {"4": 401, "5": 17, "6": 85}}
        record_lead_passer(volume, big, 2032, game, 2, {"4", "5", "6"}, box, ids)
        self.assertEqual(volume[2032]["40–49"], {"team_games": 1, "attempts": 40, "passing_yards": 401,
                                                "300_yard_games": 1, "400_yard_games": 1})
        self.assertEqual(big, [{"year": 2032, "week": 4, "fixture": 12, "club": 2, "player": "4",
                                "name": "Devon Archer", "attempts": 40, "passing_yards": 401}])
        record_lead_passer(volume, big, 2032, game, 3, {"8"}, box, ids)
        self.assertEqual(volume[2032]["50+"]["passing_yards"], 0)
        record_lead_passer(volume, big, 2033, game, 3, {"9"}, {"passAttempts": {"9": 20}, "passing": {"9": -2}}, {})
        self.assertEqual(volume[2033]["under 30"]["passing_yards"], -2)
        record_lead_passer(volume, big, 2026, game, 0, {"4"}, {"passing": {"4": 420}}, {})
        self.assertNotIn(2026, volume)

    def test_individual_sack_totals_follow_all_players_and_only_completed_seasons(self):
        seasons = {2027: {str(i): {"defensiveSacks": n} for i, n in enumerate([1, 9, 10, 14, 15, 19, 20])},
                   2028: {"1": {"defensiveSacks": 3}}}
        self.assertEqual(defensive_sack_seasons(seasons, {2026, 2027}),
                         {2027: {"total_credited": 88, "leader": 20, "players_with_10_plus": 5,
                                 "players_with_15_plus": 3, "players_with_20_plus": 1}})

    def test_public_career_report_keeps_legacy_counts_and_partial_denominators(self):
        reads = {"deep": 60, "short": 180, "deepPressures": 30, "shortPressures": 20, "attempts": 210}
        seasons = {2026: {"9": {"attempts": 220}},
                   2027: {"9": {"attempts": 310, "film": {"deepAttempts": 77, "quarterbackReads": reads}}},
                   2028: {"9": {"attempts": 210, "film": {"deepAttempts": 63, "quarterbackReads": reads}}}}
        rows = quarterback_read_history(seasons, set(seasons), {})["9"]
        self.assertNotIn("recorded_downfield_route_throws", rows[0])
        self.assertNotIn("downfield_route_throw_pct", rows[1])
        self.assertEqual(rows[1]["charted_attempts"], 210)
        self.assertEqual(rows[1]["recorded_downfield_route_throws"], 77)
        self.assertEqual(rows[2]["downfield_route_throw_pct"], 30)
