# Un paper par `external_id`, mis à jour à chaque version

Chaque paper a un `external_id` unique dans tout le catalog (`arxiv:2410.12345` ou `doi:10.1101/…`) : un paper présent dans plusieurs catégories n'apparaît qu'une fois, et une nouvelle version (`v2`) met à jour l'entrée existante au lieu d'en créer une. Il n'a qu'une source, la première qui l'a apporté, sans table de liaison paper ↔ source ni table d'auteurs. On ne stocke que ce que fournit le flux, abstract complet compris, sans aspirer les PDF.

## Consequences

- Un même paper publié sur arXiv **et** bioRxiv a deux identifiants et n'est pas détecté comme doublon. Une comparaison par titre normalisé reste possible si le cas se présente vraiment.
- « Suivre un auteur » demandera une table d'auteurs.
