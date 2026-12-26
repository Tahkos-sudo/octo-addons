# OctoFarm

Affiche les **herbes, minerais et coffres** d'Octo sur la carte du monde et la minimap,
sur le client **OctoForever**.

pfQuest, qui rendait ce service sur l'ancien client, est écrit pour l'API 1.12 et ne
peut pas tourner sur OctoForever. OctoFarm reprend ses données de récolte et les
affiche avec les mécanismes du client moderne.

## Installation

Décompressez le dossier `OctoFarm` dans :

```
<jeu>\Interface\AddOns\
```

Le dossier doit s'appeler exactement `OctoFarm`, et contenir `OctoFarm.toc` à sa racine.
Relancez le jeu.

## Utilisation

Les herbes et les minerais s'affichent automatiquement. Les coffres sont masqués par
défaut, parce qu'ils sont nombreux et moins utiles au quotidien.

| Commande | Effet |
|---|---|
| `/of herbes` | affiche ou masque les herbes |
| `/of minerais` | affiche ou masque les minerais |
| `/of coffres` | affiche ou masque les coffres |
| `/of minimap` | affiche ou masque les points sur la minimap |
| `/of carte` | affiche ou masque les points sur la carte du monde |
| `/of taille 12` | taille des icônes, entre 4 et 24 |
| `/of etat` | diagnostic : zones chargées, points affichés, filtres actifs |

Couleurs : **vert** pour les herbes, **orange** pour les minerais, **jaune** pour les
coffres. Survolez un point sur la carte du monde pour en connaître le nom.

## Zones custom d'Octo

Les zones ajoutées par Octo (Grim Reaches, Balor, Gilneas, Dragonmaw Retreat,
Crescent Grove, Tel'Abim, Alah'Thalas…) portent dans le client OctoForever des
identifiants de carte qui ne figurent dans aucune base publique.

L'addon les reconnaît tout seul : la première fois que vous entrez dans une de ces
zones, il fait le rapprochement par le nom, l'annonce dans le chat et retient le
résultat. Les points y apparaissent immédiatement, et à la connexion suivante sans
avoir à y repasser.

29 zones sont concernées, pour environ 2 600 points.

## Contenu

- 20 929 points de récolte au total
- 191 types de nœuds différents
- 68 zones reconnues d'emblée, 29 apprises en jeu

## Origine des données

Les positions viennent de la base pfQuest d'Octo (base vanilla plus la surcouche
Turtle/Octo), fusionnées selon la même règle que pfQuest applique lui-même : une
entrée de la surcouche remplace l'entrée vanilla de même identifiant, et la valeur
`"_"` la supprime.

Les coordonnées sont stockées par zone en 0-100. Leur conversion vers les
identifiants de carte du client Forever s'appuie sur
`QuestieDB/support/Forever/Zones/areaIdToUiMapId.lua`, table générée depuis les
fichiers DBC du client Forever (build 1.60.1.70291).

L'affichage utilise HereBeDragons 2.0 et HereBeDragons-Pins 2.0 (Nevcairiel,
licence BSD), dans leur version d'origine.

## Limite connue

Les positions supposent que la géométrie des cartes de Forever est identique à celle
du vanilla. C'est le cas pour les zones classiques, mais si une zone a été redessinée,
ses points seront décalés. Signalez la zone concernée, la correction est simple.

## Version 2

**Icones reelles.** Chaque noeud affiche l'icone de l'objet qu'il donne :
Silverleaf porte l'icone de Silverleaf, un filon de cuivre celle du minerai de
cuivre. La correspondance noeud -> objet est dans `Icons.lua` ; l'icone
elle-meme est demandee au client, donc l'art est toujours celui de ta version
du jeu. Les 27 herbes et 20 des 21 minerais ont leur objet. Les coffres, et le
noeud custom Gemstone Deposit, prennent l'icone de metier correspondante.

L'art de l'objet occupe tout le marqueur, sans cadre ni fond : il se suffit
pour reconnaitre un noeud. Le survol sur la carte du monde donne le nom et la
categorie.

`/of icones` revient aux carres de couleur si tu preferes.

**Bouton minimap.** Clic gauche : le panneau. Clic droit : afficher ou masquer
les marqueurs sur la minimap. Glisser : deplacer le bouton autour du cercle,
sa position est retenue.

**Panneau de filtres.** Les trois categories en haut, puis deux cases pour
choisir ou s'affichent les marqueurs : minimap, carte du monde. Ensuite la liste des types de noeuds presents dans les donnees : 27 herbes, 21 minerais, 145 coffres. Un
champ de recherche pour s'y retrouver, les boutons Tout et Rien qui agissent
sur ce qui est affiche, la molette pour defiler. Les choix sont retenus entre
deux sessions. `/of reset` reaffiche tout.

Le panneau est fait sans aucun modele d'interface du jeu : rien n'est suppose
de ce que ce client expose.
