# Butine

Veille scientifique : chaque matin, l'utilisateur lit les nouveaux papiers qui correspondent aux sujets qu'il suit.

## Catalogue

**Source** :
Un flux RSS/Atom de papiers : une archive arXiv (`cs`, `math`…) ou un sujet bioRxiv.
_Avoid_ : flux RSS, feed

**Catalog** :
L'ensemble fixe des sources, le même pour tous les utilisateurs, qui ne le choisissent pas.
_Avoid_ : abonnements, liste de sources

**Paper** :
Un papier scientifique tel que sa source le décrit (titre, auteurs, abstract, lien), unique dans le catalog quelles que soient ses versions.
_Avoid_ : article, publication

## Suivi

**Drawer** :
Un sujet que l'utilisateur suit, avec un nom court, une icône et un prompt.
_Avoid_ : tiroir, prompt (pour l'objet entier), feed

**Prompt** :
Le texte en anglais d'un drawer, qui décrit en quelques mots le sujet suivi.
_Avoid_ : requête, mots-clés

**Pending drawer** :
Un drawer qui vient d'être créé et dont Butine n'a pas encore cherché les matches.
_Avoid_ : drawer en chargement, drawer vide

**Match** :
Un paper retenu par un drawer parce qu'il est assez proche de son prompt.
_Avoid_ : résultat, hit

**Match threshold** :
La proximité minimale, la même pour tous les drawers, qu'un paper doit atteindre pour être un match.
_Avoid_ : seuil de pertinence, sensibilité

**Backfill** :
Les matches trouvés à la création d'un drawer parmi les papers des derniers jours.
_Avoid_ : rattrapage

## Lecture

**Feed** :
Les matches d'un utilisateur, lus dans All ou drawer par drawer.
_Avoid_ : feed global, feed par prompt

**All** :
La vue du feed qui réunit les matches de tous les drawers de l'utilisateur.
_Avoid_ : feed global, accueil

**New** :
Se dit d'un paper arrivé depuis la dernière ouverture du feed sur cet appareil, nouvelle version comprise.
_Avoid_ : nouveau, non lu, unread

## Offre

**Plan** :
Le niveau d'offre d'un utilisateur, qui fixe combien de drawers il peut avoir : **Free** (2 drawers) ou **Paid** (10 drawers).
_Avoid_ : abonnement, tier

**Frozen drawer** :
Un drawer conservé mais inactif parce que le plan ne le permet plus ; il se réactive quand le plan le permet de nouveau (passage au plan Paid, ou suppression d'un drawer actif).
_Avoid_ : drawer supprimé, drawer archivé
