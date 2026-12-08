# Un match threshold global, réglé côté serveur

Un paper est un match d'un drawer si sa similarité avec le prompt dépasse un seuil unique, `MATCH_THRESHOLD` = 0,81 par défaut (variable d'environnement). L'utilisateur ne règle rien et ne note pas les papers. Au test, 0,84 donnait une précision de 0,62 et un rappel de 0,88 (0,82 → 0,50 / 0,96 ; 0,86 → 0,79 / 0,59) ; `scripts/match_preview.py` sert à le réajuster. Le worker enregistre les matches dans la table `matches` quand il embedde un paper ou un drawer : un seuil relevé s'applique tout de suite, un seuil abaissé demande `python -m app.cli rematch`.

Un second seuil global, le top pick threshold (`TOP_PICK_THRESHOLD` = 0,86), désigne les top picks parmi les matches. Les deux valeurs ont été posées le 2026-12-08 sans nouveau calibrage : le seuil des matches a été abaissé de 0,84 à 0,81 pour laisser passer plus de papers, et celui des top picks placé un peu au-dessus de l'ancien. Elles sont à réajuster sur des données réelles.

## Consequences

Avec un seuil global, le F1 plafonne vers 0,75 quel que soit le modèle : l'échelle des scores varie d'un prompt à l'autre, et un prompt sans paper pertinent laisse passer 1 ou 2 papers hors sujet. Un réglage par drawer ou un juge LLM sur les candidats sont les pistes pour dépasser ce plafond.

Le top pick threshold hérite du même défaut : un prompt aux scores naturellement hauts aura beaucoup de top picks, un autre aucun.
