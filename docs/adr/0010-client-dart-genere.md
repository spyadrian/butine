# Client Dart généré par swagger_parser, commité et vérifié en CI

L'app parle à l'API par un client généré depuis le schéma OpenAPI par swagger_parser 2 : un client `http` avec des modèles en Dart pur, une seule dépendance, sans build_runner, et du code généré lisible. Le schéma (`mobile/openapi.json`) et le client (`mobile/lib/data/api/`) sont commités ; la CI réexporte le schéma depuis le backend et lance `swagger_parser --check`, donc un changement d'API sans régénération fait échouer la CI.

## Consequences

Aucun paramètre de route n'est déclaré nullable (`uuid.UUID = None` plutôt que `uuid.UUID | None = None`) : swagger_parser ignore toute route dont un paramètre a un schéma `anyOf [..., null]`. Un test backend le vérifie.

## Considered Options

- **Retrofit + Dio** : écarté, 6 paquets et une génération en deux étapes sans rien apporter de plus ici.
