# Un catalog fixe et imposé

Les sources sont listées dans `backend/sources.yaml` et synchronisées en base par `sync-sources` : une source retirée est désactivée, jamais supprimée, et il n'existe aucun endpoint pour en ajouter. L'utilisateur ne choisit pas ses sources : chaque prompt est comparé à tous les papers du catalog. Les sources sont récupérées une seule fois pour tout le monde.

Une source par archive arXiv (~20) et par sujet bioRxiv (~27) plutôt qu'un flux global : une source en panne n'affecte que son archive, avec son propre backoff et ses statistiques. Chaque flux bioRxiv ne contient que ses 30 derniers papers ; si un sujet en publie davantage entre deux passages, l'API JSON `api.biorxiv.org` est le recours.

## Considered Options

- **Abonnement par l'utilisateur à ses sources** : écarté. Le matching par prompt rend ce choix inutile, et il aurait demandé une table de liaison et un écran de plus.
