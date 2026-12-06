/let escaped = escapeDraw < fit.escapeChance\(space: space, zone: zone, tired: tired\)/ {
    print
    print "            let auditFirstWrap = wrap.gained"
    before++
    next
}
/yards = contactDepth \+ wrap.gained \+ afterEscape/ {
    print
    print "            if RedZoneReplay.traceWraps, !escaped, event.down == 1, (6...10).contains(100 - spot),"
    print "               Int(contactDepth.rounded()) >= -spot, Int(contactDepth.rounded()) < 100 - spot {"
    print "                let legacy = fit.carryThroughContact(space: space, stride: stride, angle: angle, tired: tired)"
    print "                let earlierFinish = contactDepth + legacy.gained"
    print "                let earlierDepthAndWrap = firstSupport == nil ? Int((earlierFinish + 1.8 - legacy.neutral).rounded()) : nil"
    print "                let route: String"
    print "                if firstSupport != nil { route = \"secondary defender first\" }"
    print "                else if jointFinish != nil { route = \"later help supplied finish\" }"
    print "                else if wrap.gained != auditFirstWrap { route = \"pursuit adjusted travel\" }"
    print "                else { route = \"unmodified first wrap\" }"
    print "                let trace = HeldWrapTrace(home: record.homeID, away: record.awayID, firstDefender: defender.id,"
    print "                    contact: Int(contactDepth.rounded()), goal: 100 - spot, resolved: Int((jointFinish?.spot ?? yards).rounded()),"
    print "                    earlierWrap: Int(earlierFinish.rounded()), revisedWrap: Int((contactDepth + auditFirstWrap).rounded()),"
    print "                    earlierDepthAndWrap: earlierDepthAndWrap, route: route)"
    print "                precondition(RedZoneReplay.pendingWraps.updateValue(trace, forKey: event.id) == nil)"
    print "            }"
    after++
    next
}
{ print }
END { if (before != 1 || after != 1) exit 1 }
