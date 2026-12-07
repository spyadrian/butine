# Versionnage de l'API par préfixe `/v1`, `/v2`

Toutes les routes REST/JSON sont sous `/v1`, car les anciennes apps restent installées et doivent continuer à fonctionner. Un changement cassant (renommer ou supprimer un champ, nouveau paramètre obligatoire) crée `api/v2/` à côté de `api/v1/`, et les deux appellent les mêmes `services/` : jamais de `if v1` dans la logique. Tant qu'aucune app n'est publiée, `/v1` est modifié sur place ; `/v2` n'apparaît qu'après la première publication.
