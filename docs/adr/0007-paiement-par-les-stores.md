# Paiement par les achats intégrés des stores, via RevenueCat

L'offre : plan Free avec 2 drawers, plan Paid avec 10 drawers pour 5 CHF/mois (≈ 4,25 CHF net après 15 % de commission ; ~6 abonnés couvrent ~25 CHF/mois de frais fixes). All ne compte pas dans la limite. Le paiement passe par les achats intégrés des stores, obligatoires pour un abonnement numérique, via RevenueCat ; le backend stocke le plan (`free` / `paid`), mis à jour par webhook RevenueCat, et applique la limite.

Au retour au plan Free, tous les drawers sont conservés : les 2 plus anciens restent actifs, les autres deviennent des frozen drawers. L'état frozen n'est pas stocké, il se déduit du plan et de l'ancienneté : un frozen drawer se réactive dès que le plan le permet (réabonnement, ou suppression d'un drawer actif). Laisser l'utilisateur choisir lesquels restent actifs relève du ticket 04 du backlog.

## Consequences

Une hausse de prix est notifiée aux abonnés et peut en faire partir : le prix doit être juste dès la publication.
