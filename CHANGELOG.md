# Changelog

## OctoQuests 2.1.3

- No more "?" on a quest you just took when the game sends no objectives for it but the database knows some.
- `/oq taille 90` sets the size of the points on the map, in percent (60 at first).
- `/oq journal` says, for each quest in your log, why it has a "?" or not.

## OctoQuests 2.1.2

- A repeatable quest you had already turned in once is followed properly again: its points leave the map and the minimap when it is done, and its "?" shows.
- Every 30 seconds, points left on a finished quest are cleared.

## OctoQuests 2.1.1

- Fixes a Questie error at login (QuestieQuest.lua, "attempt to index field '?'"): the quests of Forever are now hidden before Questie draws anything, instead of asking it to redraw while it was still drawing.

## Cursive Octo 2.5

- Clicking a row to target is gone: the client does not allow it. Pointing at a row still lights its enemy up.

## MotW Raid Queue 1.1.1

- The tank list starts empty. A list you already have is kept.

## v2026.12.26, first set

| Addon | Version |
|---|---|
| Cursive Octo | 2.4 |
| MotW Raid Queue | 1.1.0 |
| OctoFarm | 2.2.0 |
| OctoQuests | 2.1.0 |
| Rinse Octo | 3.0.0 |
| Stockost | 1.2.1, plain and MultiAccount |
| TigerWatch | 5.2.0 |
