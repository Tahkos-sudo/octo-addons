# OctoQuests

**[Download the latest version](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/OctoQuests.zip)** · [All the addons](https://github.com/Tahkos-sudo/octo-addons)

Adds Octo's custom quests to Questie: **2,389 quests**, with their givers, objectives and 1,197 quest items.

**Needs [Questie](https://github.com/Questie/Questie) and QuestieDB.** Nothing is changed in their files.

- Hides the quests of official Forever that do not exist on Octo.
- Puts markers in Octo's own zones, and fixes the ones that were shifted in Redridge, Eastern Plaguelands, Mulgore and Stonetalon.
- Hides item sources far above the level of the quest when there are others.
- Clears the markers of a quest as soon as it is turned in.

| Command | |
|---|---|
| `/oq status` | diagnosis |
| `/oq niveaux` | show every source again, whatever its level |
| `/oq rezones` | look for Octo's zones again |
| `/oq ghosts on`, `/oq ghosts off` | hide or show the quests that Octo does not have |
| `/oq test 41814` | how Questie sees one quest |

**Known limits**: quests added to Octo after the data was collected are missing, and a few dozen quest givers have no known position.

License: GPLv3, see `LICENSE` and `NOTICE.md`.

## En français

Ajoute les quêtes custom d'Octo à Questie, qui doit être installé. Cache aussi les quêtes de Forever qui n'existent pas sur Octo. `/oq status` pour vérifier que tout va bien. Notes détaillées : `docs/fr/OctoQuests.md` dans le dépôt.
