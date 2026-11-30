"""Count reported draft-day acquisitions from NFL.com's 2022–25 transactions pages.

Run with a cache directory to reuse the four public pages. Supply the ordinary
nflverse draft_picks.csv with --selections for denominators by actual round.
The optional JSON output contains pick terms only.
"""
import argparse
import csv
import json
import re
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
from statistics import median
from urllib.request import Request, urlopen


def source_url(year):
    ending = "star" if year <= 2023 else "start-of-new-league-year"
    return f"https://www.nfl.com/news/{year}-nfl-draft-trade-tracker-full-details-on-every-draft-related-move-since-{ending}"


class Article(HTMLParser):
    def __init__(self):
        super().__init__()
        self.elements = []
        self.active = []

    def handle_starttag(self, tag, attrs):
        if tag in ("h2", "h3", "h4", "p", "li"):
            self.active.append((tag, []))

    def handle_data(self, data):
        for _, parts in self.active:
            parts.append(data)

    def handle_endtag(self, tag):
        if self.active and tag == self.active[-1][0]:
            _, parts = self.active.pop()
            text = " ".join("".join(parts).replace("\u200b", "").replace("\ufeff", "").split())
            if text:
                self.elements.append((tag, text))


ROUND_WORDS = "first second third fourth fifth sixth seventh".split()


def pick(text):
    number = re.search(r"Round\s+([1-7])\s*,\s*(20\d\d)", text, re.I)
    spelled = re.search(r"(20\d\d)\s+(" + "|".join(ROUND_WORDS) + r"|[1-7](?:st|nd|rd|th))[- ]round", text, re.I)
    if number:
        rd, year = map(int, number.groups())
    elif spelled:
        year = int(spelled[1])
        name = spelled[2].lower()
        rd = int(name[0]) if name[0].isdigit() else 1 + ROUND_WORDS.index(name)
    else:
        return {"veteran": True}
    slot = re.search(r"(?:No\.?|Overall selection|pick)\s*#?\s*(\d+)\b", text, re.I)
    forwarded = re.search(r"(?:pick |selection )?(?:was )?traded (?:back )?to", text, re.I)
    return {"year": year, "round": rd, "slot": int(slot[1]) if slot else None, "forwarded": bool(forwarded)}


def tracker(year, cache):
    page = cache / f"league-tracker-{year}.html"
    if not page.exists():
        request = Request(source_url(year), headers={"User-Agent": "SundayPersonnel-DraftResearch/1.0"})
        with urlopen(request, timeout=40) as response:
            page.write_bytes(response.read())
    parser = Article()
    parser.feed(page.read_text(encoding="utf8"))
    day, deal, receiver = 0, None, None
    deals = []
    for tag, text in parser.elements:
        if tag == "h2":
            header = re.search(r"day ([1-3]) trades", text, re.I)
            day = int(header[1]) if header else 0
            deal = receiver = None
        elif day and tag == "h3":
            deal = {"year": year, "day": day, "receipts": {}}
            deals.append(deal)
            receiver = None
        elif deal is not None and tag in ("p", "h4") and re.match(r"^[A-Z0-9 .'’\-]+ rec(?:ei|ie)ves?[:\s]*$", text, re.I):
            receiver = text.rstrip(": ").rsplit(" ", 1)[0]
            deal["receipts"][receiver] = []
        elif receiver is not None and tag == "li":
            deal["receipts"][receiver].append(pick(text))
    return deals


def direct_selection(deal):
    year, receipts = deal["year"], deal["receipts"]
    if len(receipts) != 2 or not all(receipts.values()):
        raise ValueError(f"Unrecognized asset sections in {year}, day {deal['day']}")
    current = [(p["slot"], club, p) for club, picks in receipts.items() for p in picks if p.get("year") == year]
    if any(slot is None for slot, _, _ in current):
        raise ValueError(f"Unnumbered current-year right in {receipts}")
    if not current:
        return "no current selection"
    slot, buyer, lead = min(current, key=lambda row: row[0])
    rd = lead["round"]
    if deal["day"] != (1 if rd == 1 else 2 if rd <= 3 else 3):
        return "before targeted round"
    if lead["forwarded"]:
        return "lead pick traded on"
    seller = next(club for club in receipts if club != buyer)
    back = min((n for n, club, _ in current if club == seller), default=None)
    all_picks = all("year" in p for picks in receipts.values() for p in picks)
    return {**deal, "buyer": buyer, "seller": seller, "round": rd, "target": slot, "back": back,
            "pickOnlySwap": all_picks and back is not None,
            "oneForTwo": all_picks and back is not None and len(receipts[buyer]) == 1 and len(receipts[seller]) == 2}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path)
    parser.add_argument("--selections", type=Path)
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    raw = [deal for year in range(2022, 2026) for deal in tracker(year, args.cache)]
    parsed = [direct_selection(deal) for deal in raw]
    rows = [row for row in parsed if isinstance(row, dict)]
    totals = Counter()
    if args.selections:
        with args.selections.open(encoding="utf8", newline="") as selections:
            totals.update(int(row["round"]) for row in csv.DictReader(selections) if 2022 <= int(row["season"]) <= 2025)
    print("Transactions", len(raw), "used", len(rows), "excluded", dict(Counter(x for x in parsed if isinstance(x, str))))
    print("Round | direct acquisitions / selections | pick-only swaps | median move | median net extra picks | simple one for two")
    for rd in range(1, 8):
        leading = [r for r in rows if r["round"] == rd]
        swaps = [r for r in leading if r["pickOnlySwap"]]
        moves = [r["back"] - r["target"] for r in swaps]
        net = [len(r["receipts"][r["seller"]]) - len(r["receipts"][r["buyer"]]) for r in swaps]
        print(rd, f"{len(leading)}/{totals[rd] or '?'}", len(swaps), median(moves) if moves else "—",
              median(net) if net else "—", sum(r["oneForTwo"] for r in swaps), sep=" | ")
    if args.json:
        args.json.write_text(json.dumps(rows, indent=2), encoding="utf8")


if __name__ == "__main__":
    main()
