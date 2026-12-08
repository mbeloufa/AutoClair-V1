# AutoClair — Release Candidate Android 1.0.0 (8 décembre 2026)

## Références immuables

- Base fonctionnelle : `8611f3c94ff26210c2e432c1af33114b4b3594a3` (24 novembre 2026).
- Première compilation réparée : `65d9335c98d4705cedbb022de973986f4d9a561e`.
- Candidat technique verrouillé : `c9eab102cbd7eca1bafdbe2d8494323d23b47f16`.
- PR commerciale : https://github.com/mbeloufa/AutoClair-V1/pull/1. Aucun merge vers la branche principale, aucun changement Supabase et aucune publication.
- Le présent document est sur la branche de travail RC ; le commit de référence du binaire est celui inscrit dans les preuves du workflow, pas le commit documentaire.

## Décisions

Flutter 3.47.7 (revision abaf9c523780a608bd46686fd5e53740a07077f8), Dart 3.13.5 constaté dans la première passe, Gradle 9.1.0, AGP 9.0.1, Kotlin 2.3.20 et JDK 17 dans les pipelines RC. Flutter stable non versionné avait basculé vers 3.50.1 et exigeait Gradle 9.3.1. Retour à la combinaison auparavant compilée plutôt que migration de l'ensemble de la chaîne. Le lockfile est celui généré par la première compilation réparée (blob Git cd4b97ca0695d90653fed7eaccca694d5da2ebf1) : seulement intl 0.20.3, matcher 0.12.20, meta 1.19.0, test_api 0.7.12 et vector_math 2.4.4 changent. `flutter pub get --enforce-lockfile` et diff vide obligatoires.

Package Android inchangé : fr.autoclair.autoclair_app. Version 1.0.0, versionCode 4, minSdk 24, targetSdk 36. Le code 4 doit être confronté au dernier code effectivement utilisé dans Play Console avant envoi. Aucun fichier Dart métier modifié.

## Preuves de première passe (effectivement constatées)

- Flutter : 492 tests réussis, APK debug compilé et artefact enregistré : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48019163822#artifacts.
- AAB release de test : 74,5 Mo, signature CI vérifiée : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48019163774.
- SQL : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48019163759.
- Deno : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48019163779.

## Recette renforcée du candidat verrouillé

- Flutter complet et APK debug : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48020581707.
- AAB et APK release signés CI, contrôles et deux démarrages émulateur : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48020581482.
- SQL et Deno : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48020581447 et https://github.com/mbeloufa/AutoClair-V1/actions/runs/48020581560.

Vérifier la conclusion et les preuves de chaque run. Le vérificateur de binaires refuse une signature divergente, une identité/une version/une cible modifiée, un bundle débogable, des ABI manquantes, l'absence de PAGE_ALIGNMENT_16K, des segments ELF 64 bits non alignés, un APK mal aligné ou une archive corrompue. Le test émulateur contrôle la taille de page effective, l'installation, le démarrage, l'activité au premier plan et le journal de crash ; il ne remplace ni recette physique ni achat Store.

Les artefacts CI portent la mention NOT-FOR-PLAY. La clé jetable n'est jamais conservée ni jointe aux fichiers. Un nouvel APK signé par une autre clé ne peut pas mettre à jour l'ancien APK installé ; utiliser un téléphone de test ou désinstaller l'ancienne version après sauvegarde des données locales nécessaires. Ne pas diffuser largement ce build connecté à autoclair-dev.

## Signature Google Play (non effectuée)

1. Vérifier l'inscription de l'application, le package, Play App Signing et le dernier versionCode dans Play Console. Vérifier l'empreinte SHA-256 du certificat **d'upload**, distincte de celle de signature de distribution Google.
2. Employer la clé d'upload existante si elle existe. Si la création est nécessaire, la faire dans un environnement privé et sauvegardé après vérification de Play Console. Ne jamais utiliser la clé CI ni une clé debug.
3. Sur Windows, créer `android/key.properties` localement (ignoré par Git), avec storeFile en chemin absolu utilisant des slashs, storePassword, keyAlias et keyPassword. Ne pas communiquer ces valeurs dans le chat, les logs ou un commit. Ne pas ajouter le keystore au dépôt.
4. Sur le commit approuvé, exécuter `flutter --version`, `flutter pub get --enforce-lockfile`, `git diff --exit-code -- pubspec.lock`, `flutter analyze --no-fatal-infos`, `flutter test --no-pub`, `flutter build appbundle --release --no-pub`, puis `flutter build apk --release --no-pub`.
5. Vérifier le véritable AAB avec `jarsigner -verify` et `keytool -printcert -jarfile` ; comparer le SHA-256 du certificat d'upload à Play Console. Exécuter également les contrôles binaires de `scripts/verify_android_rc.sh` dans un environnement Linux sécurisé doté du SDK Android 36 et de RUNNER_TEMP, ou les contrôles officiels équivalents. Calculer le hash de l'AAB exact. Conserver le certificat public, jamais la clé privée dans les preuves.
6. Importer seulement l'AAB réellement signé dans une piste de test Play après fermeture des blocages backend, sécurité et conformité. Aucun achat en production avant recette dédiée.

## Recette physique minimale (non réalisée par CI)

Installation propre et mise à jour si même signature ; lancement hors ligne et retour réseau ; onboarding ; inscription/connexion/déconnexion/réinitialisation ; création/édition de véhicule ; scan et import PDF ; vérification d'une analyse existante ; permissions caméra/micro/GPS refusées puis accordées ; notifications avec ouverture à froid ; rotation/petit écran ; navigation promo (sans exiger V7 active) ; suppression d'un compte de test uniquement. Après déploiement du backend commercial : achats sandbox, restauration, remboursement et isolation entre deux comptes. Documenter appareil, Android, build, résultat, étapes et preuve pour chaque échec.

## Retour arrière

Le commit antérieur est conservé. Ne jamais réécrire la branche principale ni effacer les données. Les corrections RC sont circonscrites à la compilation, au lockfile, à la version et à la recette. En cas d'échec, arrêter l'autorisation de diffusion et corriger le défaut précis ; ne pas neutraliser les contrôles. Les migrations commerciales et le modèle économique sont le lot suivant.

## Décision de recette du binaire verrouillé (8 décembre 2026)

- Run Flutter final 48020581707 : 492 tests réussis, aucune erreur d'analyse statique, compilation APK réussie. SQL 48020581447 : réussi, notamment réservations concurrentes, RLS et idempotence. Deno 48020581560 : 25 tests réussis. Vérificateur binaire : 8/8 tests.
- Build 48020581482 : contrôle de signature CI, bundletool, manifestes, ABI, ELF et ZIP 16 Ko réussi. Démarrage Android 16 / 4 Ko réussi. Le job Android 15 / 16 Ko de ce run a échoué ; le run complet reste donc en échec.
- Diagnostic exact APK 48022744243 : arrêt documenté par Android avec reason=3 (LOW_MEMORY), lowmemorykiller a libéré 232188 kB RSS, journal de crash AutoClair vide. D'autres processus système ont également été tués.
- Retest exact APK 48023203325 : réussi sur Android 15 / 16 Ko avec 4096M de RAM invitée, 30 observations du même PID 2539 sur 60 secondes et activité au premier plan. Pas d'arrêt ni crash AutoClair. Le journal contient une exception du processus Google Play Services, distincte d'AutoClair. Preuves : https://github.com/mbeloufa/AutoClair-V1/actions/runs/48023203325/artifacts/16150826560.
- APK SHA-256 : 2cd0272a539c9cac96a9bedb397646cedadb7458c49fc2d22dfba321c898bc40. AAB SHA-256 : 3ee8b38089384c807570b3da5399d75b3613d15a4c3b9b39830599b6673459cc. Le checkout CI est le merge commit b4777ce917c52973a387b1124264ebcd0c9d16b5, sans diff de fichiers avec c9eab102cbd7eca1bafdbe2d8494323d23b47f16.
- La PR #2 garde la configuration de recette RAM corrigée (commit 9a98eb37a17561af3aa00a66803eccd3603ac702) et la documentation ; elle ne change pas le code de l'application. Ne pas confondre les résultats du binaire déjà vérifié avec un nouveau build sur un autre commit. Le workflow global de la PR #2 doit être contrôlé avant intégration.

**GO pour recette interne limitée du binaire exact ; NO-GO pour diffusion Google Play.** Restent la recette physique, particulièrement sur appareils peu dotés en mémoire et ARM64 16 Ko, la signature d'upload Play réelle, la validation commerciale/backend et conformité. Aucun achat en production ni publication n'est autorisé par ce dossier.
