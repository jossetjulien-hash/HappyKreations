# Brief Claude Code : écran « Mise à jour requise »

À exécuter sur le Mac de Joss, dans `app/`, avec Xcode (compilation obligatoire).

## Objectif

Au lancement, avant toute connexion, l'app lit `version_min_ios` / `version_min_macos` dans la table `config` de Supabase et se bloque si sa version est plus ancienne.

## Prérequis déjà prêts

- La migration `supabase/migrations/00000000000023_version_minimale_app.sql` crée les deux clés et les rend lisibles par le rôle `anon`. **Ne pas l'appliquer toi-même : la signaler à Joss, qui l'applique à la main.**

## À faire

1. **Service** (dans `Sources/Services/`, à côté de `SupabaseService.swift`) : une fonction qui lit `version_min_ios` ou `version_min_macos` selon la plateforme (`#if os(macOS)`), via le client Supabase existant, **sans session** (rôle anon).
2. **Comparaison** : comparer `CFBundleShortVersionString` du bundle à la valeur lue, en comparaison numérique par composants (1.10.0 > 1.9.0), pas en texte.
3. **Écran bloquant** : nouvelle vue plein écran en français « Mise à jour requise », style du thème existant (`Theme.swift`, polices Fraunces / Caveat), avec un bouton ouvrant la fiche App Store de l'app. Aucune action possible derrière tant que la version est insuffisante.
4. **Branchement** : dans `RootView.swift`, avant la branche `!auth.isAuthenticated`. Vérifier au démarrage et au retour au premier plan.
5. **Échec réseau ou valeur absente/illisible : ne JAMAIS bloquer.** En cas de doute, laisser passer. Un bug de ce garde-fou ne doit pas pouvoir verrouiller l'app.

## Contraintes

- Ne pas modifier le schéma de base ni les Edge Functions.
- Ne pas toucher à `project.yml` (la version est pilotée par `scripts/set-version.sh`).
- Compiler les deux destinations (iOS et macOS) et lancer l'app avant de rendre la main.
- Montrer le diff à Joss avant tout commit. Ne rien pousser.

## Vérification

- Avec `version_min_*` = `1.0.0` : l'app s'ouvre normalement.
- En mettant temporairement `99.0.0` dans la base : l'écran bloquant s'affiche, sur iPhone et sur Mac. Remettre `1.0.0` ensuite.
- Réseau coupé : l'app s'ouvre quand même.
