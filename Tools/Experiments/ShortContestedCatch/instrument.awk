$0 == "            return incomplete" {
    found++
    print "            if ShortCatchTrace.measuring, !adjustedToShortThrow, matchup.screen == nil,"
    print "               (6..<FieldCatchPoint.markerChartDepth).contains(air), [.wr, .te].contains(catcher.position),"
    print "               let marker = targetMarker {"
    print "                let leverage = FieldCatchPoint.markerLeverage(receiver: catcher, defender: marker,"
    print "                    shell: matchup.shell, air: air, vertical: longThrow, lead: lead, seed: seed)"
    print "                ShortCatchTrace.sample = .init(marker: marker.id, position: marker.position.rawValue,"
    print "                    room: leverage.room, draw: catchDraw, ownDropRate: uncontestedDropRate,"
    print "                    contestedDropRate: dropRate, contested: contested, arrival: arrival?.defender.id)"
    print "            }"
}
{ print }
END { if (found != 1) exit 1 }
