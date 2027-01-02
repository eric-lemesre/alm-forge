#!/bin/sh
# Test de la porte des pré-requis de revue, cas d'échec compris (R3).
# [utest->req~prerequis-de-revue~1]
# POSIX sh strict.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT INT TERM
fail=0
mkdir -p "${TMP}/tools" "${TMP}/docs/revues"
cp "${ROOT}/tools/revue-prerequis.sh" "${ROOT}/tools/lexique.sh" "${TMP}/tools/"
[ ! -f "${ROOT}/.langue" ] || cp "${ROOT}/.langue" "${TMP}/"

essai() {   # essai <attendu : 0|1> <titre> ; la fiche arrive sur l'entrée
    cat > "${TMP}/docs/revues/2027-01-01-essai.md"
    if sh "${TMP}/tools/revue-prerequis.sh" >/dev/null 2>&1; then rendu=0; else rendu=1; fi
    if [ "${rendu}" -eq "$1" ]; then echo "  ok — $2"; else echo "  ÉCHEC — $2" >&2; fail=1; fi
}
entete='## Pré-requis

| Question | Référentiels lus (version) | État |
| --- | --- | --- |'

echo "revue-prerequis-test"
printf '%s\n| A1 | guide interne 2.1 | rendue |\n' "${entete}" | essai 0 "fiche complète acceptée"
printf '## Constats\n' | essai 1 "section absente refusée"
printf '%s\n' "${entete}" | essai 1 "aucune passe refusée"
printf '%s\n| A1 | guide interne | rendue |\n' "${entete}" | essai 1 "référentiel sans version refusé"
printf '%s\n| A1 | guide interne 2.1 | presque |\n' "${entete}" | essai 1 "état inconnu refusé"
printf '## Pré-requis\n\nAucun : revue antérieure à la règle.\n' | essai 0 "revue antérieure déclarée acceptée"
exit "${fail}"
