/^[[:space:]]*event\.yards = min\(99 - spot, depth\)$/ {
    print
    print "            if InterferenceAudit.enabled {"
    print "                InterferenceAudit.record(event, original: originalKind, preEnforcementSpot: spot)"
    print "            }"
    matched++
    next
}
{print}
END {if (matched != 1) exit 2}
