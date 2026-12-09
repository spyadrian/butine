# Le texte complet lu pour les seuls top picks, sans le stocker

Pour un top pick, le worker lit le texte complet du paper (sa version HTML sur arXiv) et n'en garde que les key figures, l'affiliation du premier auteur et la présence d'un lien vers le code. Le texte n'est ni stocké ni resservi, et l'app renvoie toujours le lecteur vers arXiv. Cela amende l'ADR 0003 (« sans aspirer les PDF ») : l'abstract seul ne donne rien de plus que ce que le lecteur voit déjà, et l'affiliation n'est presque jamais dans les métadonnées.

La lecture est limitée aux top picks parce que le volume reste faible : lire le texte de chaque match coûterait trop en appels LLM et en requêtes vers arXiv.

## Considered Options

- **Extraire depuis l'abstract seul** : écarté comme choix de départ, gardé comme repli. C'est ce que devient la lecture si la vérification juridique refuse l'usage du texte complet, et celle d'un paper sans version HTML.

## Consequences

- Les conditions d'utilisation d'arXiv autorisent de récupérer le contenu des e-prints « for your own personal use, or for research purposes » et interdisent de le stocker ou de le resservir. L'usage commercial du texte complet n'est donc pas acquis : il rejoint la vérification du ticket 07 du backlog et bloque la publication sur les stores, pas le développement.
- Un paper sans version HTML est lu depuis son abstract : ses key figures, quand il en a, sont celles de l'abstract, et son affiliation reste celle des métadonnées si l'abstract ne la donne pas.
