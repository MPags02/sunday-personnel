# Current development and a dated offer

Lake City DT Noah Russell closed 2026 at 61 OVR. He improved to 62 before the 2027 market opened. The GM offered him one year and $2.55 million guaranteed, and he signed. In spring 2028, Russell was again a free agent and his live card read 65. Reopening the 2027 Round 1 receipt from that same save still showed the 62 filed when the team made its offer.

Across six spring markets and 2,760 free-agent listings, every one of the 111 returning-player listings matched the athlete's current positional overall. There were 56 improvements, 22 declines and 33 unchanged grades. Nineteen prior club members who spent the intervening year elsewhere or unsigned appeared with ranges. Another 19 older exact result cards kept their dated values despite subsequent ability changes. These are occurrences across successive offseason listings. [Named results](../../../docs/playtests/current-progression-and-dated-market-cards.json)

Each run starts a fresh ordinary Windows career. The GM signs a returning player on a funded one-year offer, enters the draft after the settled round, completes camp and the following season, then reopens that receipt from the next spring. The observer checks each live grade against the public weighted formula applied to the saved athlete. The three seed and zero-based job pairs are 47931/0, 65677/1 and 86319/2.

```text
python season.py PersonnelEngine.exe STUDY/career-65677 65677 --job 1 > STUDY/career-65677.json
python departures.py PersonnelEngine.exe STUDY
```

The observer saves the pre-offer market, the resolved round and the next year's market separately. Each saved file can be copied and reopened independently. [Related scouting issue](https://github.com/MPags02/sunday-personnel/issues/57)
