#!/bin/sh
# [impl->req~prerequis-de-revue~1]
# Pré-requis de revue (R11, ADR-0025) : chaque fiche de docs/revues/ dit
# quels référentiels le relecteur a lus, avec ce qui les identifie.
#
# Format lu, dans la section « Pré-requis » :
#   | Question | Référentiels lus (version) | État |
# Une fiche antérieure à la règle le déclare par une ligne dédiée.
#
# POSIX sh + awk.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}"
. "${ROOT}/tools/lexique.sh"

echecs=0
for f in docs/revues/*.md; do
    case "${f}" in */README.md|*/SUIVI.md|*'*'*) continue ;; esac
    awk -v section="$(lex REVUE_PREREQUIS)" -v anterieure="$(lex REVUE_ANTERIEURE)" \
        -v rendue="$(lex PASSE_RENDUE)" -v perdue="$(lex PASSE_PERDUE)" '
        function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
        function refuser(m) { printf "ÉCHEC : %s — %s\n", FILENAME, m > "/dev/stderr"; refus = 1 }
        /^## / { dedans = ($0 ~ ("^## (" section ")$")); if (dedans) vue = 1; next }
        !dedans { next }
        $0 ~ ("^(" anterieure ")") { ancienne = 1 }
        /^\|/ {
            if (++rang <= 2) next          # en-tête et séparateur
            n = split($0, c, "|"); passes++
            if (n != 5) { refuser("ligne " FNR " : trois colonnes attendues"); next }
            # Une version, une date ou une empreinte portent un chiffre ; un
            # nom seul ne dit pas quel texte a été lu.
            if (c[3] !~ /[0-9]/) refuser("ligne " FNR " : référentiel sans version, date ni empreinte")
            if (trim(c[4]) !~ ("^(" rendue "|" perdue ")$")) refuser("ligne " FNR " : état inconnu")
        }
        END {
            if (!vue) refuser("section des pré-requis absente")
            else if (!passes && !ancienne) refuser("aucune passe consignée")
            exit refus
        }' "${f}" || echecs=$((echecs + 1))
done
if [ "${echecs}" -gt 0 ]; then exit 1; fi
echo "Pré-requis de revue : OK."
