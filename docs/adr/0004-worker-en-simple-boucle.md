# Un worker en simple boucle Python, sans file de tâches

Le worker est une boucle Python dans son propre conteneur, sans Celery ni Redis : il interroge chaque source toutes les 30 minutes avec des requêtes conditionnelles (`ETag` / `If-Modified-Since`), dédoublonne par `external_id`, applique un backoff progressif et désactive une source après ~10 échecs consécutifs. Chaque cycle écrit une ligne de log structurée, et `GET /v1/stats` donne les mêmes chiffres.

**Règle de bascule** : si un cycle dépasse ~50 % de l'intervalle, ou si la file d'embeddings grossit d'un cycle à l'autre, on passe à une file de tâches (Celery + Redis).
