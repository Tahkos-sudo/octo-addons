# OctoQuests

Ajoute les **quêtes custom d'Octo** à Questie, sur le client OctoForever.

Questie connaît les quêtes de Forever officiel, pas celles qu'Octo a ajoutées.
pfQuest, lui, a les quêtes d'Octo mais ne peut pas tourner sur un client moderne.
OctoQuests reprend les données de pfQuest et les injecte dans Questie.

## Installation

Décompressez le dossier `OctoQuests` dans :

```
<jeu>\Interface\AddOns\
```

**Questie et QuestieDB doivent être installés**, OctoQuests en dépend.

## Vérifier que ça marche

À la connexion, un message annonce le nombre de quêtes ajoutées. Sinon :

| Commande | Effet |
|---|---|
| `/oq etat` | état de l'injection |
| `/oq test 41814` | vérifie une quête précise, telle que Questie la voit |
| `/oq reapply` | réenregistre auprès de QuestieDB |

`/oq test 41814` doit répondre `Exists=true  name=The Late Duke Balor`.

## Contenu

- **2 389 quêtes** d'Octo, avec leurs PNJ et objets du décor
- **1 197 objets de quête** et ce qui les lâche ou les vend

## Nouveautés de la 2.1

- **Donneurs de quêtes affichés une seule fois, dans leur vraie zone.** pfQuest
  les recopie sur chaque carte voisine dont le cadre les couvre.
- Une trentaine de donneurs classiques replacés aux positions d'Octo, et les
  gnomes déplacés à l'entrée de Gnomeregan.

## Nouveautés de la 2.0

- **Objectifs reliés par leur nom.** pfQuest les range par identifiant, pas dans
  l'ordre du journal : en finissant l'un, Questie retirait les points de l'autre.
- **Mobs trop forts cachés.** Pour un objet à ramasser, les mobs de plus de
  5 niveaux au-dessus de la quête n'ont plus de points, s'il reste d'autres
  sources. `/oq niveaux` pour tout montrer.
- **Quête rendue.** Si le serveur n'annonce pas la fin d'une quête, ses points
  sont retirés quand même.
- **Cartes recadrées.** Redridge, Eastern Plaguelands, Mulgore et Stonetalon n'ont
  pas le même cadre sur Octo que dans la base de Questie : positions corrigées.
- **Haut-elfes et Gobelins** voient les quêtes ouvertes à toute leur faction.
- Quêtes `[Deprecated]` retirées ; 98 quêtes classiques modifiées par Octo corrigées.

## Les zones custom d'Octo

Questie place ses marqueurs en traduisant un identifiant de zone en carte du
client. Les zones ajoutées par Octo — Gilneas, Grim Reaches, Balor, Northwind,
Tel'Abim, Alah'Thalas, Blackstone Island… — ne figurent pas dans ses tables, ce
qui privait de marqueurs les 607 quêtes qui s'y trouvent.

OctoQuests résout ça tout seul. Le client connaît le nom de ses propres zones
(`C_Map.GetAreaInfo`) : l'addon parcourt les cartes du client, apparie les noms,
et complète Questie avec le résultat. 28 zones sont concernées, et le résultat
est mis en cache pour les connexions suivantes.

Les cartes ne sont lisibles qu'une fois le monde chargé, pas dès la connexion.
L'addon attend donc l'entrée en jeu, puis réessaie à 5, 10 et 15 secondes tant
que des zones manquent. Un résultat vide n'est jamais mis en cache, et chaque
réessai rebalaye les cartes au lieu de relire le cache.

Rien n'est écrit dans les tables de Questie : ses deux fonctions de traduction
sont enveloppées, nos zones passent par nous et tout le reste par Questie.

| Commande | Effet |
|---|---|
| `/oq zones` | correspondances trouvées |
| `/oq rezones` | recalculer, en ignorant le cache |

Si une zone reste introuvable, `/oq etat` la nomme. Dans ce cas la quête et ses
objectifs restent visibles, seuls les marqueurs manquent.

## Comment c'est fait

Les données sont injectées par l'API publique de QuestieDB, prévue pour les
addons tiers : `GetLibQuestieDB(6, "OctoQuests")` puis des **Corrections
dynamiques**. QuestieDB compose ses identifiants comme l'union de ceux de sa base
et de ceux ajoutés par l'overlay, ce qui permet de créer des quêtes qu'il ne
connaissait pas (`src/read/shared.lua`).

Rien n'est modifié dans Questie ni dans QuestieDB : leurs fichiers restent
intacts, et une mise à jour de l'un ou l'autre ne casse pas OctoQuests.

Les données viennent de la base pfQuest d'Octo (base vanilla plus la surcouche
Turtle/Octo), fusionnées selon la règle de pfQuest lui-même : une entrée de la
surcouche remplace celle de même identifiant, et `"_"` la supprime. Seules les
quêtes absentes de la base vanilla sont injectées, pour ne rien écraser de ce que
Questie sait déjà.

## Limite connue

Les quêtes d'Octo ajoutées après le 16 août 2026 ne sont pas incluses : c'est la
date de la base pfQuest utilisée. Sur un échantillon de 20 quêtes relevées en jeu,
18 étaient présentes et 2 manquaient pour cette raison.

## Les quetes de Forever

Questie est livre avec la base de quetes de WoW Forever. OctoQuests y ajoute
celles d'Octo, mais les deux cohabitaient : la carte montrait des quetes que
le serveur ne donne jamais (par exemple *Downstream*, de Ormin Pelford, qui
n'existe ni dans la base vanilla de pfQuest ni dans la surcouche Octo).

`Whitelist.lua` contient les 6 634 identifiants qui existent reellement sur
Octo : la base vanilla de pfQuest (4 433) reunie a la surcouche Turtle/Raven
(5 869), moins les 188 quetes qu'Octo a supprimees. Source : rivi-s/pfQuest
et rivi-s/pfQuest-turtle, etat du 18 decembre 2026.
`Ghosts.lua` inscrit tout le reste dans `QuestieCorrections.hiddenQuests`,
la table que Questie consulte partout.

Trois filets de securite :

- **Les zones propres a Octo.** Forever n'a aucune quete dans une zone qui
  n'existe que sur Octo. Toute quete que Questie y situe est donc gardee,
  meme absente de la liste blanche et meme si le joueur ne l'a jamais eue.
  Seuls les noms propres a la plage de cartes d'Octo comptent : un nom que
  Forever porte aussi (The Deadmines, Blackrock Mountain) est exclu.

- **Le journal du joueur.** La base pfQuest a une date. Si Octo a ajoute des
  quetes depuis, elles ne sont pas dans la liste. Toute quete que tu as dans
  ton journal ou que tu as deja terminee est donc epargnee, quoi qu'en dise
  la liste. Le journal n'etant pas rempli au moment ou le monde se charge, il
  est relu a chaque QUEST_LOG_UPDATE et a chaque quete acceptee : une quete
  masquee a tort redevient visible d'elle-meme.
- **Le garde-fou.** Si plus de 95 % de la base devait etre masquee, le filtre
  refuse d'agir et le dit : c'est le signe que la liste ne correspond pas.

Commandes :

    /oq fantomes         etat du filtre
    /oq fantomes liste   les quetes que tu as et que notre liste ignore
    /oq fantomes <id>    pourquoi cette quete est masquee, ou non
    /oq fantomes off     tout rendre visible (retenu entre deux sessions)
    /oq fantomes on      remasquer
