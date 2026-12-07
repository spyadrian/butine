# Les couleurs ne viennent que du thème, et le miel n'est jamais du texte sur fond clair

Les tokens de `design/logo/palette.json` sont recopiés dans `mobile/lib/ui/core/theme.dart`, seul fichier où une couleur est écrite en dur ; un test vérifie les contrastes AA des paires texte/fond dans les deux thèmes. Le miel est `primaryContainer` (bouton principal, signal New), toujours avec du texte anthracite ; `primary` est anthracite en clair et miel en sombre. Raison : le miel sur fond clair n'a qu'un contraste de 1,9:1, illisible comme texte.
