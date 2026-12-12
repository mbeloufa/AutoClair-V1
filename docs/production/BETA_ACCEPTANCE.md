# Recette commerciale — protocole
Base de test: build 9 en DEV, aucun achat réel ni document réel. Testeurs: profils non experts, petits/grands Android, A56, iPhone, Chrome/Edge. Recruter selon les exigences du compte store.
Pour chaque scénario enregistrer appareil/OS/build, résultat PASS/FAIL/BLOCKED, temps, clics, capture anonymisée et gravité. P0 = sécurité, perte données, achat erroné, crash systématique; P1 = parcours principal bloqué; P2 = gêne sans blocage. Aucun P0/P1 ouvert avant release.
1. Première utilisation, connexion, confirmation email, erreur mot de passe, reset; accès direct à une fonctionnalité courante.
2. Garage vide, ajout manuel ou plaque, ajout multi, modification, suppression confirmée, retour et refresh, km/entretien/rappels.
3. Analyse: refus permission, photo/import, annulation, fichier invalide, réseau coupé, reprise sans doublon ni double débit, résultat et ajout carnet; ancien résultat consultable.
4. Bons plans: offres expirées non affichées, catégorie, prix et portée exacts, compatibilité jamais confirmée sans preuve; favoris, séparation achat/entretien, liens officiels.
5. Services proches: refus localisation et recherche manuelle; résultats corrects et absence de données exposées.
6. Achat/vente: annonce, vérifications et avertissements, aucune garantie de cote; Bilan 360: droit connu/inconnu, essai/crédit/résultat.
7. Paiements QA isolée: produit correct, prix store, annulation, réseau, renouvellement, remboursement, restauration, compte différent, accès acquis après résiliation. Aucun paiement réel.
8. Compte, support, export/droits, suppression, retour depuis lien; contrôle backend absence de fuite et purge. Accessibilité: taille police 160%, mode paysage, contraste, cible tactile, retour système.
Mesures proposées (non garanties): >=90% testeurs terminent inscription+ajout manuel sans aide; >=90% trouvent le bouton document; aucune erreur critique non corrigée; mesurer latences p50/p95 sur réseau normal et faible. Recette sur binaires signés exacts et version PROD distincte avant publication. 
