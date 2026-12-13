# Déploiement permanent et mises à jour

État des lieux au 13 décembre 2026, établi à partir du dépôt réel (`origin/main`).

## Pourquoi la version TestFlight s'est arrêtée

TestFlight sert à tester : chaque build y expire au bout de **90 jours**. Le dernier build (n°5) date du 7 septembre. Pour une installation durable qui se met à jour toute seule, il faut passer par l'**App Store**.

## Choix retenu : App Store non répertorié, pour iPhone ET Mac

- L'app est publiée sur l'App Store mais **absente des recherches** : seules les personnes qui ont le lien peuvent l'installer (Joss et sa compagne).
- Une fois installée depuis l'App Store, elle **n'expire jamais** et se **met à jour automatiquement**.
- Un seul identifiant (`com.happykreations.app`) pour iPhone et Mac : une seule fiche, un seul lien.
- Contrepartie : chaque nouvelle version passe la **revue Apple** (en général un à deux jours).

Pourquoi pas Developer ID + Sparkle pour le Mac (envisagé au départ) : le projet embarque des droits restreints (notifications push, App Group) dans une cible partagée avec l'iPhone. En distribution hors App Store, ils exigent des profils de signature supplémentaires et un montage plus fragile. Passer par l'App Store pour les deux plateformes est plus simple et déjà éprouvé par vos builds TestFlight.

## Procédure de publication d'une version

1. Commiter et pousser les changements sur `main`.
2. Lancer `scripts/release.sh 1.1.0` : le script vérifie que tout est propre, puis crée et pousse le tag `v1.1.0`.
3. GitHub Actions construit l'iPhone **et** le Mac, signe, puis envoie à App Store Connect (onglet *Actions*, workflow « Release Apple »).
4. Dans App Store Connect, la version apparaît dans l'onglet de l'app : ajouter les notes de version et **soumettre à la revue**.
5. Après approbation, les deux appareils se mettent à jour automatiquement.

Le numéro de build est calculé automatiquement (numéro d'exécution + 100). Le numéro de version vient du tag. Rien à modifier à la main dans `project.yml`.

## Garde-fou « mise à jour requise »

Quand un changement de base de données rend les anciennes versions incompatibles, la base peut les bloquer :

- deux valeurs dans la table `config` : `version_min_ios` et `version_min_macos` (migration `00000000000023_version_minimale_app.sql`, valeur initiale `1.0.0` = personne n'est bloqué) ;
- au lancement, l'app compare sa version à cette valeur. Si elle est plus ancienne, un écran bloquant invite à mettre à jour ;
- pour bloquer : `update config set valeur = '1.2.0' where cle = 'version_min_ios';`

Ces deux clés sont lisibles avant connexion, pour que l'écran s'affiche même si l'ancienne version ne peut plus se connecter.

**Statut : la migration et le workflow sont prêts ; l'écran dans l'app reste à coder** (voir `docs/brief-claude-code-mise-a-jour-requise.md`).

## À faire une seule fois

### Secrets GitHub (Settings → Secrets and variables → Actions)

| Secret | Contenu |
|---|---|
| `ASC_KEY_ID` | Identifiant de la clé API App Store Connect (`U9TDN5R9QC`, visible dans le nom du fichier `.p8`) |
| `ASC_ISSUER_ID` | « Issuer ID » affiché en haut de la page *Utilisateurs et accès → Intégrations → App Store Connect API* |
| `ASC_KEY_P8_BASE64` | Contenu du fichier `.p8` encodé en base64 : `base64 -i ~/.appstoreconnect/AuthKey_U9TDN5R9QC.p8 \| pbcopy` puis coller |
| `SUPABASE_ACCESS_TOKEN` | Jeton personnel Supabase (workflow backend, optionnel) |
| `SUPABASE_DB_PASSWORD` | Mot de passe de la base (workflow backend, optionnel) |

Le dépôt est **public** : ne jamais mettre ces valeurs ailleurs que dans les secrets, et ne jamais faire déclencher un workflow par une `pull_request`.

La clé API doit avoir le rôle **Admin** (ou *App Manager* avec accès aux certificats), sinon Apple refuse de gérer la signature à distance.

### Chez Apple

- [ ] App Store Connect : demander la **distribution non répertoriée** (Unlisted App Distribution) pour l'app. Formulaire Apple, validé par eux avant la première mise en ligne.
- [ ] Vérifier que la fiche de l'app contient bien les **deux plateformes** (iOS et macOS) sous le même identifiant.
- [ ] Renseigner la fiche minimale : description, captures d'écran, URL de politique de confidentialité, informations de revue.
- [ ] Notes de revue : expliquer à Apple les usages de Face ID, Calendrier, Rappels et notifications (l'app est un outil de gestion à deux utilisateurs, avec un compte fourni pour la revue).

## Premier essai : à blanc

Avant la vraie première version, lancer un essai qui construit et signe **sans rien envoyer** :

GitHub → *Actions* → « Release Apple » → *Run workflow* → version `1.0.1`, case « Envoyer » **décochée**.

Si les deux jobs (iOS, macOS) passent au vert, la chaîne de signature est bonne. Sinon, le journal indique l'étape qui bloque. Ces workflows n'ont **pas encore été exécutés** : prévoir un ou deux essais pour les ajuster.

## Backend Supabase

Volontairement **manuel** (workflow « Backend Supabase (manuel) ») :

- **Migrations SQL** : appliquées à la main, comme aujourd'hui. Le workflow ne fait que *lister leur état*. Raison : les migrations du dépôt ont été appliquées hors de la commande `supabase db push` ; un `db push` automatique risquerait de vouloir les rejouer.
- **Edge Functions** : déploiement possible depuis le workflow, mais uniquement si `supabase/config.toml` existe, avec le réglage `verify_jwt` de chaque fonction (webhooks Stripe et Resend, formulaire public). Ce fichier n'existe pas encore : à créer en relevant les réglages réels de chaque fonction dans le tableau de bord Supabase.
- **Formulaire web** : se déploie tout seul sur Vercel à chaque push, rien à ajouter.

## Points à vérifier au moment de la mise en place

- Version d'Xcode du runner GitHub : Apple exige un SDK récent pour les envois ; le workflow affiche la version utilisée et avertit si elle paraît trop ancienne.
- Valeur du paramètre `method` de l'export (`app-store-connect` pour les Xcode récents, `app-store` pour les anciens).
- Disponibilité de la distribution non répertoriée pour le Mac : à confirmer dans le formulaire d'Apple.
