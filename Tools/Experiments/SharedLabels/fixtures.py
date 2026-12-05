import lzma
import plistlib
from pathlib import Path

fixtures = Path("UITests/Fixtures")


def read(name):
    return plistlib.loads(lzma.decompress((fixtures / (name + ".career.lzma")).read_bytes()))


def write(name, save):
    encoded = plistlib.dumps(save, fmt=plistlib.FMT_BINARY, sort_keys=False)
    (fixtures / (name + ".career.lzma")).write_bytes(lzma.compress(encoded, format=lzma.FORMAT_XZ, check=lzma.CHECK_NONE))


# Exercise a legacy round entry without either an offer or a signing.
bidding = read("draft-731")
market = bidding["career"]["market"]
entries = market["lastBiddingRound"]["entries"]
already_listed = {entry["player"]["id"] for entry in entries}
agent = next(player for player in market["freeAgents"] if player["id"] not in already_listed)
entries.insert(0, {"player": agent})
write("shared-labels-bidding", bidding)

# Older film can name the interceptor without recording his return distance.
film = read("week2-918-first")
pick = next(play for play in film["career"]["latestGame"]["events"] if play["kind"] == "interception")
pick.pop("returnYards", None)
write("shared-labels-film", film)
