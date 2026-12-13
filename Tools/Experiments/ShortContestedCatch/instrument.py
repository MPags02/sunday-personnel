from pathlib import Path
import sys


resolver = Path(sys.argv[1])
source = resolver.read_text()
anchor = "            return incomplete\n"
if source.count(anchor) != 1:
    raise SystemExit("Expected exactly one return from the catchable drop decision")

observation = """            if ShortCatchTrace.measuring, !adjustedToShortThrow, matchup.screen == nil,
               (6..<FieldCatchPoint.markerChartDepth).contains(air), [.wr, .te].contains(catcher.position),
               let marker = targetMarker {
                let leverage = FieldCatchPoint.markerLeverage(receiver: catcher, defender: marker,
                    shell: matchup.shell, air: air, vertical: longThrow, lead: lead, seed: seed)
                ShortCatchTrace.sample = .init(marker: marker.id, position: marker.position.rawValue,
                    room: leverage.room, draw: catchDraw, ownDropRate: uncontestedDropRate,
                    contestedDropRate: dropRate, contested: contested, arrival: arrival?.defender.id)
            }
"""
resolver.write_text(source.replace(anchor, observation + anchor))
