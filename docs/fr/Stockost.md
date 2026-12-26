# Stockost

(Anciennement Bagshui pour OctoForever.)

Reecriture moderne de l'addon Bagshui de veechs. L'original est en Lua 5.0 /
API 1.12 (43 770 lignes) et ne peut pas tourner ici : ce n'est pas un portage,
c'est une reecriture pour l'API de ce client.

**Ce qui vient de l'original** : les 41 categories et leurs regles, portees en
EVALUANT son `Config/Categories.lua` avec sa traduction anglaise, pas en le
recopiant. Sa curation est conservee intacte, listes d'objets comprises.

## Ce que la sonde a tranche

Le client (interface 16001, build 2026.12.19) expose :

- `C_Container` uniquement, aucun global herite. `GetContainerItemInfo`
  renvoie une TABLE (`itemID`, `itemName`, `quality`, `iconFileID`,
  `isLocked`, `isBound`, `hasLoot`...).
- `ContainerFrameItemButtonTemplate` utilisable : clic, clic droit, glisser et
  infobulles suivent le comportement natif.
- Taxonomie d'objets vanilla (`0=Consumable` ... `15=Miscellaneous`), celle que
  les regles de Bagshui attendent.
- `C_TooltipInfo.GetBagItem`, donc les 9 regles a base d'infobulle fonctionnent.
- Sacs : `0` sac a dos, `1-4` sacs, `5` sac a composants, `-1` porte-cles.

## Trouver les sacs du client

Deviner le nom des frames de Blizzard ne marche pas : ce client est une
construction maison. L'addon observe plutot que de supposer.

    /bs apprendre    note ce qui est a l'ecran, tu ouvres tes sacs,
                     il note ce qui est apparu. La difference EST la
                     fenetre de sacs, quel que soit son nom. Retenu
                     entre deux sessions.

    /bs balayage     liste les frames filles de UIParent dont le nom
                     evoque un conteneur. Informatif : rien n'est
                     masque sur la foi d'un nom.

    /bs avaler <nom> designer explicitement une fenetre a masquer.

    /bs oublier      effacer ce qui a ete appris.

## Commandes

    /bs                 ouvrir ou fermer
    /bs colonnes 14     largeur de la grille (4-24)
    /bs taille 42       taille des cases (28-60)
    /bs vu              eteindre le halo de tous les objets nouveaux
    /bs persos          sacs, banque et or de tous les persos
    /bs supprimer Nom   retirer un perso de la liste
    /bs vides           afficher ou non les cases vides
    /bs cles            inclure le porte-cles
    /bs etat            diagnostic : sacs lus, sections, regles en echec

## Plusieurs comptes

`Jouer.bat` (dans ce dossier) rassemble les sauvegardes de tous les comptes du
meme dossier de jeu dans `Accounts.lua`, puis ouvre le lanceur d'Octo.

## Pas encore fait

- `PeriodicTable()`, `ProfessionCraft()`, `ProfessionReagent()` renvoient faux :
  elles demandent les tables de metiers de l'original. Les categories
  concernees restent simplement vides, rien ne plante.
- Categories personnalisees et fenetre de reglages.
