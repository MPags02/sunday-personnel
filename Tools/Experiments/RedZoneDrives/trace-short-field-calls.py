import pathlib
import sys


def replace_once(path, original, replacement):
    source = path.read_text()
    assert source.count(original) == 1, (path, original)
    path.write_text(source.replace(original, replacement))


sources = pathlib.Path(sys.argv[1])
football = sources / "Football" / "FootballGame.swift"
career = sources / "League" / "Career.swift"
anchor = """            var exchange: ExchangeFumble?
            if kneel {"""
hook = """            var exchange: ExchangeFumble?
            let passCoin = kneel ? 0 : random.unit()
            if !kneel && (2...5).contains(100 - spot) && (2...4).contains(down) {
                let defaultRate = strength.passCallRate(quarter: quarter, seconds: seconds, margin: margin,
                    down: down, distance: distance, trailingTimeouts: timeouts[trailing ? side : 1 - side],
                    withinKickRange: withinRange, spot: spot)
                RedZoneReplay.traceCall(event, defaultRate: defaultRate, shortRate: situationRate,
                                        packageRate: passRate, shortSetup: shortCall != nil, draw: passCoin,
                                        empty: empty, emptyShare: emptyShare, margin: margin)
            }
            if kneel {"""
replace_once(football, anchor, hook)
replace_once(football, "(random.unit() < chance(passRate) || empty)", "(passCoin < chance(passRate) || empty)")
anchor = """            let fixture = schedule[index]
            let home = weeklyPlan"""
replace_once(career, anchor, """            let fixture = schedule[index]
            RedZoneReplay.beginFixture()
            let home = weeklyPlan""")
