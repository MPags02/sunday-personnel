#!/usr/bin/env bash
set -euo pipefail
path="$1"
marker='            if week <= 18 { game.fileSchemeFilm(home: home.team.plan, away: away.team.plan) }'
count=0
while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "$marker" ]]; then
        cat <<'SWIFT'
            CoachingReplay.record(game, fixture: fixture, home: home.team.plan, away: away.team.plan,
                                  homeDelegates: staffMember(.head, club: fixture.home)?.callsOffense == false,
                                  awayDelegates: staffMember(.head, club: fixture.away)?.callsOffense == false)
SWIFT
        count=$((count + 1))
    fi
    printf '%s\n' "$line"
done < "$path" > "$path.instrumented"
if [[ "$count" != 1 ]]; then
    printf 'Expected one game recorder, found %s\n' "$count" >&2
    exit 1
fi
mv "$path.instrumented" "$path"
