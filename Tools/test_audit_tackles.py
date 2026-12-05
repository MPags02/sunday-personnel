from collections import Counter, defaultdict
import unittest

from audit_simulation import audit_plays, record_scramble_arrival, recorded_tackle_credits


class RecordedTackleAuditTests(unittest.TestCase):
    def test_boundary_catch_credits_only_the_defender_who_pushed_the_receiver_out(self):
        play = {"id": 13, "kind": "completion", "defensiveUnit": [7, 9], "ranOutOfBounds": True,
                "completionBoundary": {"catchDistanceTenths": 34, "forcedBy": 9}, "tackle": {"playerID": 9}}
        self.assertEqual(recorded_tackle_credits(play), ((9, "solo"),))
        voluntary_exit = {**play, "completionBoundary": {"catchDistanceTenths": 20}, "tackle": None}
        self.assertEqual(recorded_tackle_credits(voluntary_exit), ())
        for change in ({"tackle": {"playerID": 7}}, {"tackle": {"playerID": 9, "assistID": 7}},
                       {"tackle": None}, {"ranOutOfBounds": False}, {"completionBoundary": None}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**play, **change})

    def test_same_sack_can_have_a_primary_and_assist_or_two_equal_partners(self):
        play = {"id": 18, "kind": "sack", "defensiveUnit": [7, 9], "tackle": {"playerID": 7, "assistID": 9}}
        for field, first_stat in (("sharedID", "assists"), ("tackleAssistID", "withAssist")):
            with self.subTest(field=field):
                film = {"sackFinish": {"firstID": 7, field: 9}}
                self.assertEqual(recorded_tackle_credits({**play, "pass": film}), ((7, first_stat), (9, "assists")))
                with self.assertRaises(ValueError):
                    recorded_tackle_credits({**play, "pass": film, "tackle": {"playerID": 9}})

    def test_run_or_catch_with_help_is_a_primary_tackle_unless_shared(self):
        for kind in ("run", "completion"):
            play = {"id": 21, "kind": kind, "defensiveUnit": [7, 9], "tackle": {"playerID": 7, "assistID": 9}}
            with self.subTest(kind=kind):
                # Older film has no flag and keeps the primary tackle it always showed.
                self.assertEqual(recorded_tackle_credits(play), ((7, "withAssist"), (9, "assists")))
                helped = {**play, "tackle": {"playerID": 7, "assistID": 9, "shared": False}}
                self.assertEqual(recorded_tackle_credits(helped), ((7, "withAssist"), (9, "assists")))
                shared = {**play, "tackle": {"playerID": 7, "assistID": 9, "shared": True}}
                self.assertEqual(recorded_tackle_credits(shared), ((7, "assists"), (9, "assists")))
                with self.assertRaises(ValueError):
                    recorded_tackle_credits({**play, "tackle": {"playerID": 7, "shared": True}})
        sack = {"id": 22, "kind": "sack", "defensiveUnit": [7, 9], "tackle": {"playerID": 7, "assistID": 9, "shared": True},
                "pass": {"sackFinish": {"firstID": 7, "tackleAssistID": 9}}}
        with self.assertRaises(ValueError):
            recorded_tackle_credits(sack)

    def test_a_safety_reaching_a_scrambler_is_charted_apart_from_the_finish(self):
        play = {"id": 30, "kind": "scramble", "defensiveUnit": [7, 9], "points": 0,
                "pass": {"result": "scrambled", "yards": 4, "scrambleArrival": {"safetyID": 9, "yards": 2, "underneathYards": 4}},
                "tackle": {"playerID": 7}}
        totals = Counter()
        record_scramble_arrival(totals, play)
        self.assertEqual(totals, Counter({"first · other finisher": 1}))
        record_scramble_arrival(totals, {**play, "points": 6, "tackle": None})
        tackled = {**play, "pass": {"result": "scrambled", "yards": 3, "scrambleTacklerID": 9,
                                    "scrambleArrival": {"safetyID": 9, "yards": 3}}, "tackle": {"playerID": 9}}
        record_scramble_arrival(totals, tackled)
        missed = {**play, "pass": {"result": "scrambled", "yards": 11, "scrambleArrival": {"safetyID": 9, "yards": 3}}, "tackle": None}
        record_scramble_arrival(totals, missed)
        together = {**play, "ranOutOfBounds": True, "tackle": None,
                    "pass": {**play["pass"], "scrambleArrival": {"safetyID": 9, "yards": 3, "underneathYards": 3}}}
        record_scramble_arrival(totals, together)
        # He slid one yard short of the underneath defender, after the safety had reached him.
        slid = {**play, "tackle": None, "pass": {"result": "scrambled", "yards": 3, "scrambleSlide": True,
                                                 "scrambleArrival": {"safetyID": 9, "yards": 2, "underneathYards": 4}}}
        record_scramble_arrival(totals, slid)
        self.assertEqual(totals, Counter({"first · other finisher": 1, "first · scored": 1, "first · slid": 1,
                                          "beat the underneath defender · safety tackle": 1,
                                          "beat the underneath defender · no finisher": 1,
                                          "with the underneath defender · left the field": 1}))
        record_scramble_arrival(None, {"id": 31, "kind": "scramble", "pass": {"result": "scrambled"}})
        for arrival in ({"safetyID": 8, "yards": 2}, {"safetyID": 9, "yards": 5}, {"safetyID": 9, "yards": 0},
                        {"safetyID": 9, "yards": 3, "underneathYards": 2}):
            with self.subTest(arrival=arrival), self.assertRaises(ValueError):
                record_scramble_arrival(None, {**play, "pass": {**play["pass"], "scrambleArrival": arrival}})
        with self.assertRaises(ValueError):
            record_scramble_arrival(None, {**play, "pass": {**play["pass"], "result": "caught"}})
        with self.assertRaises(ValueError):
            # The safety's own finish is where he reached him, after beating no one.
            record_scramble_arrival(None, {**tackled, "pass": {**tackled["pass"], "yards": 5}})
        # Every game's plays are checked, and the arrivals are counted when asked.
        game = {"homeID": 1, "awayID": 2, "homePoints": 0, "awayPoints": 0, "players": {},
                "events": [{**play, "quarter": 1, "offenseID": 1, "seconds": 900, "defensiveUnit": [7]}]}
        with self.assertRaisesRegex(ValueError, "Safety arrival"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter))

    def test_run_sideline_slide_and_punt_return(self):
        run = {"id": 4, "kind": "run", "defensiveUnit": [47], "tackle": {"playerID": 47}}
        self.assertEqual(recorded_tackle_credits(run), ((47, "solo"),))
        for change in ({"ranOutOfBounds": True}, {"readOption": {"slid": True}}, {"points": 6},
                       {"kind": "fumble"}, {"defensiveUnit": []}, {"tackle": {"playerID": 47, "assistID": 47}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**run, **change})
        punt = {**run, "kind": "punt", "offensiveUnit": [47], "defensiveUnit": [12], "returnerID": 12, "puntStopID": 47}
        self.assertEqual(recorded_tackle_credits(punt), ((47, "puntReturnStops"),))
        with self.assertRaises(ValueError):
            recorded_tackle_credits({**punt, "puntFairCatch": {"receiverID": 12}})
        longer = {**punt, "puntStopID": None, "puntChart": {"returnTacklerID": 47}}
        self.assertEqual(recorded_tackle_credits(longer), ((47, "puntTacklesAtTenOrMore"),))
        for change in ({"puntChart": {}}, {"puntChart": {"returnTacklerID": 48}}, {"puntStopID": 47}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**longer, **change})
        self.assertEqual(recorded_tackle_credits({"id": 4, "kind": "run", "defenderID": 47}), ())

    def test_kickoff_return_stop_is_the_coverage_tackler_and_his_helper(self):
        kick = {"id": 5, "kind": "kickoff", "offensiveUnit": [12], "defensiveUnit": [47, 48], "returnerID": 12,
                "kickoffTacklerID": 47, "tackle": {"playerID": 47}}
        self.assertEqual(recorded_tackle_credits(kick), ((47, "kickoffTackles"),))
        helped = {**kick, "kickoffAssistID": 48, "tackle": {"playerID": 47, "assistID": 48}}
        self.assertEqual(recorded_tackle_credits(helped), ((47, "kickoffTackles"), (48, "kickoffAssists")))
        for change in ({"returnerID": None}, {"kickoffTacklerID": 48}, {"kickoffAssistID": None}, {"defensiveUnit": [47]},
                       {"points": 6}, {"tackle": {"playerID": 47, "assistID": 48, "shared": True}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**helped, **change})
        # Older film credits no one on a kickoff.
        self.assertEqual(recorded_tackle_credits({"id": 5, "kind": "kickoff", "returnerID": 12}), ())

    def test_interception_return_uses_the_actual_pursuer_from_the_original_offense(self):
        pick = {"id": 8, "kind": "interception", "offensiveUnit": [13, 19], "defensiveUnit": [24],
                "defenderID": 24, "returnerID": 24, "interceptionRun": {"finish": "tackled", "pursuerID": 13},
                "tackle": {"playerID": 13}}
        self.assertEqual(recorded_tackle_credits(pick), ((13, "solo"),))
        for change in ({"tackle": {"playerID": 24}}, {"tackle": None}, {"interceptionRun": None},
                       {"interceptionRun": {"finish": "touchdown", "pursuerID": 13}}, {"points": 6}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**pick, **change})

    def test_forced_exit_belongs_to_the_defender_who_removed_the_runner_from_the_field(self):
        play = {"id": 12, "kind": "run", "defensiveUnit": [7, 9], "carrierID": 14,
                "ranOutOfBounds": True, "tackle": {"playerID": 9},
                "runRead": {"openStop": {"defenderID": 9, "forcedOut": True, "redirectedBy": 7}}}
        self.assertEqual(recorded_tackle_credits(play), ((9, "solo"),))
        for change in ({"kind": "fumble"}, {"kind": "completion"}, {"points": 6}, {"readOption": {}},
                       {"tackle": {"playerID": 7}}, {"tackle": None}, {"ranOutOfBounds": False},
                       {"defensiveUnit": [9]}, {"tackle": {"playerID": 9, "assistID": 7}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**play, **change})

    def test_open_field_stop_in_bounds_can_share_the_tackle_with_a_defender_who_arrived(self):
        play = {"id": 13, "kind": "run", "defensiveUnit": [7, 9, 11], "carrierID": 14,
                "tackle": {"playerID": 9, "assistID": 11, "shared": False},
                "runRead": {"openStop": {"defenderID": 9, "forcedOut": False}}}
        self.assertEqual(recorded_tackle_credits(play), ((9, "withAssist"), (11, "assists")))
        equal = {**play, "tackle": {"playerID": 9, "assistID": 11, "shared": True}}
        self.assertEqual(recorded_tackle_credits(equal), ((9, "assists"), (11, "assists")))
        for change in ({"tackle": {"playerID": 9, "assistID": 11}}, {"tackle": {"playerID": 9, "assistID": 9, "shared": False}},
                       {"tackle": {"playerID": 9, "assistID": 30, "shared": False}}, {"tackle": {"playerID": 11, "assistID": 9, "shared": False}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                recorded_tackle_credits({**play, **change})

    def test_box_cannot_credit_a_tackle_missing_from_the_final_plays(self):
        game = {"playedFixture": {"scheduled": {"year": 2026, "fixture": 1}},
                "homeID": 1, "awayID": 2, "homePoints": 0, "awayPoints": 0, "events": [],
                "players": {"47": {"recordedTackles": {"solo": 1}}}}
        with self.assertRaisesRegex(ValueError, "player 47, tackles solo"):
            audit_plays(game, defaultdict(Counter), defaultdict(Counter))
        game["players"] = {"47": {}}
        totals = defaultdict(Counter)
        audit_plays(game, defaultdict(Counter), defaultdict(Counter), tackle_periods=totals)
        self.assertFalse(totals)
