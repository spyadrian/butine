# Un match threshold global, réglé côté serveur

Un paper est un match d'un drawer si sa similarité avec le prompt dépasse un seuil unique, `MATCH_THRESHOLD` = 0,84 par défaut (variable d'environnement). L'utilisateur ne règle rien et ne note pas les papers. Au test, 0,84 donne une précision de 0,62 et un rappel de 0,88 (0,82 → 0,50 / 0,96 ; 0,86 → 0,79 / 0,59) ; `scripts/match_preview.py` sert à le réajuster. Le worker enregistre les matches dans la table `matches` quand il embedde un paper ou un drawer : un seuil relevé s'applique tout de suite, un seuil abaissé demande `python -m app.cli rematch`.

## Consequences

Avec un seuil global, le F1 plafonne vers 0,75 quel que soit le modèle : l'échelle des scores varie d'un prompt à l'autre, et un prompt sans paper pertinent laisse passer 1 ou 2 papers hors sujet. Un réglage par drawer ou un juge LLM sur les candidats sont les pistes pour dépasser ce plafond.
