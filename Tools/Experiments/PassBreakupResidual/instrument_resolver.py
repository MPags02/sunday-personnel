from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
hooks = (
    ("                return miss\n", '''                if ResidualCreditTrace.measuring && miss.result == .incomplete && miss.breakupByID == nil {
                    let outside = ball >= openWindow
                    let missSpot: (back: Double, across: Double)
                    if outside {
                        missSpot = FieldCatchPoint.offTargetBall(geometry: geometry, quarterback: qb,
                            miss: (ball - openWindow) / (1 - openWindow), elements: matchup.throwScatter, seed: seed)
                    } else {
                        let offset = FieldCatchPoint.ballOffset(placement: ball / openWindow, seed: seed)
                        missSpot = (offset.short, offset.across)
                    }
                    var reachableMarker: Position?
                    var reachableSupport: Position?
                    if !outlet, matchup.screen == nil, targetBracket == nil, let marker = targetMarker {
                        let leverage = FieldCatchPoint.markerLeverage(receiver: catcher, defender: marker,
                            shell: matchup.shell, air: air, vertical: longThrow, lead: lead, seed: seed)
                        if leverage.sawFlight && leverage.room < leverage.initial {
                            let geometryAtBall = FieldCatchPoint.marker(receiver: catcher, defender: marker,
                                shell: matchup.shell, air: air, vertical: longThrow, lead: lead, seed: seed)
                            if FieldCatchPoint.reachesBallFirst(geometryAtBall.arrival.position, defender: marker,
                                receiver: catcher, short: missSpot.back, across: missSpot.across) {
                                reachableMarker = marker.position
                            }
                        }
                    }
                    if outside, !outlet, matchup.screen == nil, targetBracket == nil, let support, let help = matchup.catchHelp,
                       !help.pursuers.contains(where: { $0.defender.id == support.defender.id }) {
                        let sign = help.sign(of: catcher, seed: seed)
                        let pursuer: ReceptionPursuer
                        if longThrow || air >= 20 {
                            pursuer = FieldCatchPoint.deepSupport(support, alignment: routeAlignment, shell: matchup.shell,
                                release: actionTime, seed: seed, goal: matchup.yardsToGoal)
                                .atReceiver(width: geometry.lateralDistance, sign: sign)
                        } else {
                            pursuer = ReceptionHelpAssignments.safetyLandmark(support, catchWidth: geometry.lateralDistance,
                                sign: sign, alignment: routeAlignment, shell: matchup.shell, release: actionTime,
                                seed: seed, yardsToGoal: matchup.yardsToGoal)
                        }
                        let supportOnly = ReceptionHelpAssignments(pursuers: [pursuer], leftReceivers: help.leftReceivers,
                                                                   backID: help.backID)
                        if supportOnly.defenderAtOffTargetBall(receiver: catcher, geometry: geometry, flight: travel,
                             miss: missSpot, yardsToGoal: matchup.yardsToGoal, seed: seed) != nil {
                            reachableSupport = support.defender.position
                        }
                    }
                    let kind = outside ? "Outside the open catch window" :
                        (!catchWindow ? "Inside an open window but receiver covered" : "Other unresolved miss")
                    ResidualCreditTrace.sample = .init(kind: kind, air: air, markerTouch: reachableMarker,
                                                       supportTouch: reachableSupport, closeDropMarker: nil)
                }
'''),
    ("            return incomplete\n", '''            if ResidualCreditTrace.measuring && incomplete.drop == true {
                let contestOnly = contested && catchDraw >= uncontestedDropRate
                var closeMarker: Position?
                if contestOnly, !outlet, matchup.screen == nil, let marker = targetMarker {
                    let leverage = FieldCatchPoint.markerLeverage(receiver: catcher, defender: marker,
                        shell: matchup.shell, air: air, vertical: longThrow, lead: lead, seed: seed)
                    if leverage.room < FieldCatchPoint.contestReach { closeMarker = marker.position }
                }
                ResidualCreditTrace.sample = .init(kind: contestOnly ? "Contest-raised drop threshold" : "Independent receiver drop",
                                                   air: air, markerTouch: nil, supportTouch: nil, closeDropMarker: closeMarker)
            }
'''),
)
for anchor, observation in hooks:
    if source.count(anchor) != 1:
        raise SystemExit(f"Expected one resolver return matching {anchor!r}")
    source = source.replace(anchor, observation + anchor, 1)
path.write_text(source, encoding="utf-8")
