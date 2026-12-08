# L'API arXiv à la place des flux RSS, sans bioRxiv ni révisions

Le catalog ne lit plus que arXiv, par son API de recherche (`export.arxiv.org/api/query`) au lieu des flux RSS, et bioRxiv est abandonné pour l'instant. Raison : le RSS ne donne que l'annonce du jour, alors que l'API donne l'historique (un backfill réel à la première lecture d'une source), la catégorie principale et le champ `comment` ; faire ce changement tôt évite qu'il bloque la suite. Une source reste une archive arXiv, avec sa requête, son backoff et ses statistiques (ADR 0002), et les `external_id` ne changent pas.

Cela amende l'ADR 0002 : le catalog n'a plus de sources bioRxiv, seulement une source par archive arXiv (~20). Cela amende aussi l'ADR 0004 : le worker lit chaque source toutes les 3 heures au lieu de 30 minutes, et les requêtes conditionnelles (`ETag` / `If-Modified-Since`) laissent place à un repère par source, la date de soumission la plus récente déjà lue, avancé seulement quand la lecture a réussi en entier. Le backoff, la désactivation et la règle de bascule de l'ADR 0004 ne changent pas.

Butine ne lit un paper qu'à sa première soumission et ignore ses révisions, ce qui amende l'ADR 0003 : chaque nouvelle version aurait demandé un nouveau headline, donc un appel LLM de plus, pour un texte qui change rarement sur le fond.

## Considered Options

- **Garder bioRxiv à côté de l'API arXiv** : écarté pour l'instant. Deux parsers et deux rythmes de lecture pour une source que rien ne rend nécessaire aujourd'hui ; son API JSON (`api.biorxiv.org`) reste la voie pour la reprendre.
- **OAI-PMH** : écarté. Pensé pour moissonner tout arXiv, alors qu'une requête par archive triée par date de soumission suffit.

## Consequences

- L'API demande au plus une requête toutes les 3 secondes, sur une seule connexion, et rend 2 000 résultats par page au plus.
- À sa première lecture, une source remonte de `BACKFILL_DAYS` jours ; ensuite chaque passage s'arrête au dernier paper connu.
- Les papers bioRxiv déjà en base disparaissent avec la purge, sans suppression immédiate.
- Un paper corrigé garde le texte de sa première version : son abstract affiché peut être en retard sur arXiv.
