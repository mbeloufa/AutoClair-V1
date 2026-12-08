# RoadMap Auto — consolidation UX lots 1 à 8

Version 1.0.0+8. Branche de recette isolée issue de ux-roadmap-auto-lot1-20261208. Ne pas publier avant recette.

## Périmètre réalisé
- 1: palette bleu nuit/bleu doux/blanc, accueil, cinq destinations, compte et bons plans.
- 2: accueil de première utilisation, inscription/connexion directes, préservation validation et consentement.
- 3: identification plaque, formulaire manuel, détails avancés repliables, carnet, libellés, rappels accessibles via le carnet V14 (pas de second contrôle redondant).
- 4: choix du fichier en premier, véhicule principal proposé, options documentaires repliables, consentement IA conservé, résumé et détails.
- 5: offres entretien/achat séparées, catégories et favoris, ajout véhicule depuis état vide.
- 6: choix de proximité compact, achat en sections, accès à l'annonce de vente, rechargement après création véhicule.
- 7: Bilan 360 accès/qualité/action en premier, crédits réels lus même sans clé store, offres payantes seulement si autorisées, pas de tarif provisoire présenté comme réel.
- 8: identité et textes principaux, accessibilité et tests supplémentaires, recette manuelle à effectuer.

## Palette finale de recette (build 8)
Bleu nuit #183653, bleu principal #315D85, bleu secondaire #527A9D, bleu pâle #E7EFF7, fond #F5F7FA. Aucun accent sauge. Vert réservé aux confirmations positives, orange aux vigilances et rouge aux erreurs. Aucun changement de parcours dans ce correctif.

## Invariants
Aucun changement des identifiants package/deep link, des clés de notification, du ledger, des quotas, des RPC ou des Edge Functions. Aucune activation des ventes ou de Promo V7. Aucun changement de données serveur. Ne pas confondre lecture des soldes et activation commerciale. Les résultats acquis doivent rester consultables.

## Recette sur A56
Installation/mise à jour, première utilisation (inscription et connexion), confirmation e-mail, récupération mot de passe, compte existant, garage vide/multiple, plaque réussie et indisponible, données facultatives, ajout carnet/km, rappels avec permission refusée et accordée, capture/import, annulation et reprise analyse, résultat et carnet, crédits indisponibles/confirmés, offre compatible/non confirmée et achat, favoris, retour depuis lien officiel, proximité GPS refusé et ville manuelle, annonce achat/vente, Bilan 360, texte agrandi, retour Android, écran rotation et hors connexion. Aucun paiement réel; tester le store exclusivement en sandbox isolée après configuration.

## Limites
Rebranding secondaire et ressources iOS, mentions légales, e-mails, stores, outputs générés, validation juridique du nom, qualité réelle Promo V7, services fournisseurs, 16 KB Android et validation physique restent des conditions de livraison. Ne jamais présenter l'APK de recette comme une release publique. Les changements UX sont une première consolidation à valider par usage réel.
