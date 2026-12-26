# Octo Addons

Addons for **OctoWoW** on the **OctoForever** client (interface 16001), by Tahkos.

[Français plus bas](#en-français)

| Addon | What it does | Download |
|---|---|---|
| [Cursive Octo](addons/Cursive) | Your DoTs and curses on every enemy, with haste. Warlocks | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Cursive.zip) |
| [MotW Raid Queue](addons/MotWRaidQueue) | One key to buff the whole raid. Druids | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/MotWRaidQueue.zip) |
| [OctoFarm](addons/OctoFarm) | Herbs, ore and chests on the map, custom zones included | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/OctoFarm.zip) |
| [OctoQuests](addons/OctoQuests) | Octo's custom quests in Questie | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/OctoQuests.zip) |
| [Rinse Octo](addons/Rinse) | Click to dispel, parties and raids | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Rinse.zip) |
| [Stockost](addons/Stockost) | Sorted bags; bank and gold of all your characters | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Stockost.zip), [MultiAccount](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Stockost-MultiAccount.zip) |
| [TigerWatch](addons/TigerWatch) | Tiger's Fury, Rake and Rip timers. Feral druids | [zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/TigerWatch.zip) |

## Install

1. Download the zips you want from the table above, or [Octo-Addons-ALL.zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Octo-Addons-ALL.zip) for everything. Click the name of an addon to read its page.
2. Unzip into `Interface\AddOns`. You must get `AddOns\Stockost\Stockost.toc`, not one folder deeper.
3. Restart the game.

**Stockost comes in two versions**: the plain one, and `Stockost-MultiAccount` for people with several accounts. Install only one of them. OctoQuests also needs Questie.

## Found a bug?

Open an issue with the name of the addon, a screenshot, and what its diagnosis command prints (`/cursive debug`, `/tw debug`, `/rinse debug`, `/motw debug`, `/oq status`, `/of status`, `/bs etat`).

## For developers

    pip install -r tests/requirements.txt
    python tests/test_cursive.py     # each test runs the addon in a fake client
    python tools/build.py            # checks everything, makes the zips in dist/

The tests cannot replace the game: a change is done when it has been tried on Octo. Publishing a release with a new tag such as `v2026.12.26` (Releases, Draft a new release) adds all the zips to it a minute later.

## Credits and licenses

These addons stand on the work of others. Each folder has its own `LICENSE`.

- Cursive: Shagu, Pepopo, Wayoff333, OEVG (MIT)
- Rinse: Spit / Otari (MIT)
- Bagshui, for the categories of Stockost: veechs (MIT)
- pfQuest and its Turtle overlay, for quest and gathering data: Shagu and contributors (MIT)
- QuestieDB, for some corrected positions: the Questie team. **OctoQuests is under the GPLv3** for that reason
- HereBeDragons: Nevcairiel. LibStub, CallbackHandler: the Ace3 community

The rest is under the MIT license. Not affiliated with Blizzard Entertainment, OctoWoW or the Questie team.

---

## En français

Des addons pour **OctoWoW** sur le client **OctoForever**.

- **Cursive Octo** : tes DoTs et malédictions sur tous les ennemis (démoniste)
- **MotW Raid Queue** : une touche pour buffer tout le raid (druide)
- **OctoFarm** : herbes, minerais et coffres sur la carte
- **OctoQuests** : les quêtes custom d'Octo dans Questie
- **Rinse Octo** : dispell en un clic, en groupe et en raid
- **Stockost** : sacs rangés, avec la banque et l'or de tous tes persos
- **TigerWatch** : chronos de Tiger's Fury, Rake et Rip (druide féral)

**Installation** : télécharge les zips dans le tableau du haut (ou [Octo-Addons-ALL.zip](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Octo-Addons-ALL.zip) pour tout avoir). Clique sur le nom d'un addon pour lire sa fiche. Décompresse les zips dans `Interface\AddOns`, puis relance le jeu.

**Stockost existe en deux versions** : la simple, et `Stockost-MultiAccount` si tu as plusieurs comptes. N'en installe qu'une seule.

**Un bug ?** Ouvre une « issue » avec le nom de l'addon, une capture et le résultat de sa commande de diagnostic.
