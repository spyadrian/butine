# PostgreSQL et pgvector pour tout, sans base vectorielle séparée

PostgreSQL dès M1, puis pgvector en M2 pour les embeddings des papers et des prompts, dans la même base que le reste. SQLite gérait mal l'API et le worker en écriture simultanée, et Docker Compose rend Postgres gratuit en local ; une base vectorielle séparée aurait doublé l'infrastructure et la synchronisation pour ~50 k papers par mois, un volume que pgvector tient sans peine.
