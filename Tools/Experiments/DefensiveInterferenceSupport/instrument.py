from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
anchor = "        var adjustedToShortThrow = false\n"
if source.count(anchor) != 1:
    raise SystemExit("Expected one pre-adjustment throw location")
trace = """        if DeepSupportRead.measuring, air >= 20, !outlet, matchup.screen == nil, targetBracket == nil {
            let openWindow = chance((base + 0.14 - penalty) * placementFactor)
            let reachable = ball < max(completion, openWindow)
            let radius = 2 * 0.42
            let earlyFlight = travel - 0.085
            var safetyEarly = false
            var safetyAtArrival = false
            var safetyByDistance = false
            var markerEarly = false
            if reachable, let support, support.defender.id != targetMarker?.id {
                let helper = FieldCatchPoint.deepSupport(support, alignment: routeAlignment, shell: matchup.shell,
                    release: actionTime, seed: seed, goal: matchup.yardsToGoal)
                let depth = Double(air)
                let final = helper.drivenToward(width: 0, depth: depth, flight: travel)
                safetyAtArrival = hypot(final.width, final.depth - depth) < radius
                safetyByDistance = helper.distanceAtArrival(width: 0, depth: depth, flight: travel) < radius
                if earlyFlight >= helper.since {
                    let early = helper.drivenToward(width: 0, depth: depth, flight: earlyFlight)
                    safetyEarly = hypot(early.width, early.depth - depth) < radius
                }
            }
            if reachable, earlyFlight > 0, let targetMarker {
                let leverage = FieldCatchPoint.markerLeverage(receiver: catcher, defender: targetMarker, shell: matchup.shell,
                    air: air, vertical: longThrow, lead: lead, seed: seed)
                let gap = leverage.initial + (leverage.room - leverage.initial) * (earlyFlight / travel)
                markerEarly = gap < radius
            }
            DeepSupportRead.sample = DeepSupportRead(originalAir: air, reachable: reachable,
                safetyAssigned: support.map { $0.defender.id != targetMarker?.id } ?? false,
                safetyInRangeEarly: safetyEarly, safetyInRangeAtArrival: safetyAtArrival,
                safetyInRangeByDistanceEstimate: safetyByDistance, markerInRangeEarly: markerEarly)
        }
"""
path.write_text(source.replace(anchor, trace + anchor, 1), encoding="utf-8")
