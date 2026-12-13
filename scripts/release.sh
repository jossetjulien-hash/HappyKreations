#!/usr/bin/env bash
# Publie une nouvelle version : crée le tag vX.Y.Z et le pousse sur GitHub.
# Le tag déclenche le workflow « Release Apple » qui construit iOS + macOS
# et envoie le tout à App Store Connect.
#
# Usage : scripts/release.sh 1.1.0

set -euo pipefail

VERSION="${1:?Usage: scripts/release.sh <version 1.2.3>}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version invalide : $VERSION (attendu 1.2.3)" >&2; exit 1; }
TAG="v$VERSION"

cd "$(git rev-parse --show-toplevel)"

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
[ "$BRANCH" = "main" ] || { echo "Tu es sur '$BRANCH' : passe sur main d'abord." >&2; exit 1; }

[ -z "$(git status --porcelain)" ] || { echo "Des modifications ne sont pas commitées : commite ou range-les d'abord." >&2; git status -s >&2; exit 1; }

git fetch origin --tags --quiet
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "main local et GitHub diffèrent : fais git pull / git push d'abord." >&2; exit 1; }

if git rev-parse "$TAG" >/dev/null 2>&1; then echo "Le tag $TAG existe déjà." >&2; exit 1; fi

echo "Cela va publier $TAG à partir de :"
git log -1 --format='  %h %s'
read -r -p "Confirmer ? (oui/non) " REP
[ "$REP" = "oui" ] || { echo "Annulé."; exit 1; }

git tag -a "$TAG" -m "HappyKreations $VERSION"
git push origin "$TAG"
echo "Tag $TAG poussé. Suis la construction dans l'onglet Actions de GitHub."
