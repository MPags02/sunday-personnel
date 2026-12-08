/^[[:space:]]*var retainedDepth: \[\[Int\]\] = \[\]$/ {
    print "        OffseasonRosterAudit.observe(\"Season review preparation\", self)"
    prep++
}
/^[[:space:]]*let seasonGains = inSeasonGains$/ {
    print "        OffseasonRosterAudit.observe(\"Reserve players returned\", self)"
    reserves++
}
/^[[:space:]]*inSeasonGains = nil$/ {
    print
    print "        OffseasonRosterAudit.observe(\"Restore opening-season ratings\", self)"
    restore++
    next
}
{ print }
END { if (prep != 1 || reserves != 1 || restore != 1) exit 2 }
