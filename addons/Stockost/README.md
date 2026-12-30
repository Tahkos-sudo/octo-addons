# Stockost

**[Download the latest version](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Stockost.zip)** · **[MultiAccount version](https://github.com/Tahkos-sudo/octo-addons/releases/latest/download/Stockost-MultiAccount.zip)** · [All the addons](https://github.com/Tahkos-sudo/octo-addons)

One window for all your bags, sorted by category, after Bagshui by veechs.

- Really new items glow until you point at them.
- Nothing moves while the window is open: a sold item leaves a hole, the sorting is done when you open it again.
- Opens by itself at a merchant, the bank, the auction house, the mailbox and in a trade, and closes as you leave, unless it was already open.
- Tells you what a visit to a merchant earned or cost.
- Search box, keys, and your bank wherever you are once you have opened it.
- **Persos** tab: the bags, bank and gold of all your characters. Its search tells you who has what.

| Command | |
|---|---|
| `/bs` | open or close |
| `/bs taille 42` | size of the slots, 28 to 60 |
| `/bs colonnes 14` | width, 4 to 24 |
| `/bs vu` | clear the glow of new items |
| `/bs auto hv` | open by itself there or not: `marchand`, `banque`, `hv`, `courrier`, `echange` |
| `/bs bilan` | the merchant summary, on or off |
| `/bs persos` | your characters |
| `/bs supprimer Name` | remove a character from the list |
| `/bs etat` | diagnosis |

If the game's own bags still open, type `/bs apprendre` and open them: the addon learns which window to replace.

## Several accounts: the MultiAccount version

The game keeps saved data per account. `Jouer.bat`, in the MultiAccount zip, gathers the characters of all the accounts **of the same game folder**, then opens the Octo launcher.

1. Install the MultiAccount zip instead of the plain one.
2. Right-click `Jouer.bat`, Send to, Desktop (create shortcut). Leave the file itself in the addon folder.
3. Log in once with each account, close the game, and start it with the shortcut from now on.

It only reads your saved data and writes one file, `Accounts.lua`, in the addon folder. Nothing goes on the Internet. If your launcher is not in `Program Files\OctoLauncher`, edit the `set "LANCEUR=..."` line.

## En français

Tous tes sacs dans une seule fenêtre, rangés par catégories. Elle s'ouvre toute seule chez un marchand, à la banque, à l'HV, au courrier et en échange. L'onglet **Persos** montre les sacs, la banque et l'or de tous tes persos. La version **MultiAccount** réunit aussi ceux de tes autres comptes : fais un raccourci de `Jouer.bat` sur le Bureau et lance le jeu avec.
