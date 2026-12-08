# Les couleurs ne viennent que du thème, et le miel n'est jamais du texte sur fond clair

Les tokens de `design/palette.json` sont recopiés dans `mobile/lib/ui/core/theme.dart`, seul fichier où une couleur est écrite en dur ; un test vérifie les contrastes AA des paires texte/fond dans les deux thèmes. Le miel est `primaryContainer` (bouton principal, signal New), toujours avec du texte anthracite ; `primary` est anthracite en clair et miel en sombre. Raison : le miel sur fond clair n'a qu'un contraste de 1,9:1, illisible comme texte.

Mis à jour le 2026-12-08 par l'[ADR 0014](0014-fond-gris-et-accent-miel.md) : le miel profond devient l'accent sur fond clair, en gros texte.
