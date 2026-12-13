#!/usr/bin/env bash
# Applique une version et un numéro de build à app/project.yml (app + widget).
# Utilisé par le workflow de release ; sans effet si on ne le lance pas.
#
# Usage : scripts/set-version.sh 1.1.0 105

set -euo pipefail

VERSION="${1:?Usage: scripts/set-version.sh <version 1.2.3> <build>}"
BUILD="${2:?Usage: scripts/set-version.sh <version 1.2.3> <build>}"

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version invalide : $VERSION" >&2; exit 1; }
[[ "$BUILD" =~ ^[0-9]+$ ]]                    || { echo "Build invalide : $BUILD" >&2; exit 1; }

FILE="$(cd "$(dirname "$0")/.." && pwd)/app/project.yml"
[ -f "$FILE" ] || { echo "Introuvable : $FILE" >&2; exit 1; }

V="$VERSION" B="$BUILD" perl -pi -e '
  s/^(\s*CFBundleShortVersionString:\s*)"[^"]*"/$1"$ENV{V}"/;
  s/^(\s*CFBundleVersion:\s*)"[^"]*"/$1"$ENV{B}"/;
' "$FILE"

# Vérification : l'app et le widget doivent porter exactement la nouvelle valeur.
NV=$(grep -c "CFBundleShortVersionString: \"$VERSION\"" "$FILE" || true)
NB=$(grep -c "CFBundleVersion: \"$BUILD\"" "$FILE" || true)
if [ "$NV" -lt 1 ] || [ "$NB" -lt 1 ]; then
  echo "Échec : la version n'a pas pu être appliquée dans $FILE" >&2
  exit 1
fi
echo "project.yml -> version $VERSION, build $BUILD ($NV cible(s))"
