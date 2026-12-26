#!/bin/sh
# [utest->req~repercussion-outillee~1]
# Test de la répercussion du gabarit, sur un gabarit et un projet jetables :
# inscription, mise à jour d'une copie identique (traces du projet gardées),
# fusion d'une copie adaptée, conflit, copie modifiée sur place, arbre de
# travail et branche du projet intacts, refus d'une branche déjà là.
# POSIX sh strict.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT INT TERM
fail=0
G="${TMP}/gabarit" ; P="${TMP}/projet"
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
ALM_AVALS="${TMP}/avals" ; ALM_ALIGNEMENT="${TMP}/alignement" ; export ALM_AVALS ALM_ALIGNEMENT
unset ALM_SOURCE
valider() { git -C "$1" add -A && git -C "$1" -c commit.gpgsign=false commit -q --no-verify -m "$2" ; }
aligner() { sh "${G}/tools/aligner.sh" "$@" 2>&1 ; }
echec() { echo "ÉCHEC [$1] : $2" >&2 ; fail=1 ; }
dit() { if ! printf '%s' "$2" | grep -qF -- "$3"; then echec "$1" "ne dit pas « $3 » — $2" ; fi ; }

mkdir -p "${G}/tools" ; cp "${ROOT}/tools/gabarit.sh" "${ROOT}/tools/aligner.sh" "${G}/tools/"
for f in suivi adapte conflit place; do printf '#!/bin/sh\n# [impl->%s]\n# aide\necho un\necho deux\necho trois\necho quatre\n' 'req~x~1' > "${G}/tools/${f}.sh" ; done
cp "${ROOT}/tools/gabarit-test.sh" "${G}/tools/" ; echo echo > "${G}/tools/ecarte.sh"
printf 'test — a\tsh tools/a-test.sh\n' > "${G}/tools/ci.sh"
git init -q "${G}" ; valider "${G}" v1
printf 'test — alignement\tsh tools/aligner-test.sh\n' >> "${G}/tools/ci.sh" ; valider "${G}" v1b

mkdir -p "${P}/tools" ; git init -q "${P}" ; printf 'test — a\tsh tools/a-test.sh\n' > "${P}/tools/ci.sh" ; : > "${P}/tools/rattachement-herites.txt"
for f in suivi place conflit; do printf '#!/bin/sh\n# Exigence servie : EXG-1.\n# aide\necho un\necho deux\necho trois\necho quatre\n' > "${P}/tools/${f}.sh" ; done
printf '#!/bin/sh\n# aide\necho UN\necho deux\necho trois\necho quatre\n' > "${P}/tools/adapte.sh"
sed 's/quatre/QUATRE/' "${P}/tools/conflit.sh" > "${P}/tools/c" ; mv "${P}/tools/c" "${P}/tools/conflit.sh"

echo "aligner-test — [A] inscription : identiques, adaptées, porte fournie"
aligner inscrire "${P}" > /dev/null
m="$(cat "${P}/tools/gabarit.txt")"
for f in suivi place gabarit gabarit-test ci; do dit A "${m}" "=	tools/${f}.sh	" ; done
for f in adapte conflit; do dit A "${m}" "~	tools/${f}.sh	" ; done
if ! grep -qx tools/gabarit.sh "${P}/tools/rattachement-herites.txt"; then echec A "porte fournie, non déclarée héritée" ; fi
if ! sh "${P}/tools/gabarit.sh" >/dev/null; then echec A "la porte refuse un projet qui vient d'être inscrit" ; fi
aligner inscrire "${P}" > /dev/null
dit A "${m}" "-	tools/ecarte.sh	-	"
if [ "${m}" != "$(cat "${P}/tools/gabarit.txt")" ]; then echec A "réinscrire change le manifeste" ; fi
mkdir -p "${P}/docs/methode" ; valider "${P}" inscription
ref="$(git -C "${P}" symbolic-ref --short HEAD)" ; printf '# projets\n%s %s\n' "${ref}" "${P}" > "${ALM_AVALS}"
dit A2 "$(aligner etat)" 'à jour.'

echo "aligner-test — [B] état : chaque écart est nommé, rien n'est écrit"
for f in suivi adapte conflit place; do sed 's/echo quatre/echo quatre corrigé/' "${G}/tools/${f}.sh" > "${G}/x" ; mv "${G}/x" "${G}/tools/${f}.sh" ; done
echo "echo neuf" > "${G}/tools/neuf.sh" ; mkdir -p "${G}/docs/methode" ; echo neuf > "${G}/docs/methode/neuf.md"
valider "${G}" v2
echo 'echo local' >> "${P}/tools/place.sh" ; valider "${P}" retouche
echo brouillon > "${P}/brouillon"
avant="$(git -C "${P}" status --porcelain ; git -C "${P}" rev-parse HEAD)"
s="$(aligner etat)"
for v in 'à jour possible' 'à relire' 'conflit' 'modifié sur place' 'nouveau'; do dit B "${s}" "  ${v} — " ; done

echo "aligner-test — [C] préparation : une branche à part, ce qui peut l'être et rien d'autre"
s="$(aligner preparer || true)" ; T="${ALM_ALIGNEMENT}/projet"
dit C "${s}" "prêt dans ${T}"
dit C "$(cat "${T}/tools/suivi.sh")" 'quatre corrigé'
dit C "$(sed -n 2p "${T}/tools/suivi.sh")" '# Exigence servie : EXG-1.'
dit C "$(cat "${T}/tools/adapte.sh")" 'quatre corrigé' ; dit C "$(cat "${T}/tools/adapte.sh")" 'echo UN'
dit C "$(cat "${T}/tools/neuf.sh")" 'echo neuf' ; dit C "$(cat "${T}/tools/rattachement-herites.txt")" tools/neuf.sh
if [ ! -f "${T}/docs/methode/neuf.md" ] || grep -q 'neuf.md' "${T}/tools/rattachement-herites.txt"; then echec C "document nouveau absent, ou déclaré comme du code" ; fi
if [ -e "${T}/tools/ecarte.sh" ]; then echec C "un fichier écarté par le projet revient" ; fi
if grep -q aligner "${T}/tools/ci.sh"; then echec C "un appel propre au gabarit passe au projet" ; fi
for f in conflit place; do if ! cmp -s "${P}/tools/${f}.sh" "${T}/tools/${f}.sh"; then echec C "${f}.sh a été touché" ; fi ; done
if [ "${avant}" != "$(git -C "${P}" status --porcelain ; git -C "${P}" rev-parse HEAD)" ]; then echec C "l'arbre de travail du projet a changé" ; fi
if [ "$(git -C "${T}" rev-parse HEAD)" != "$(git -C "${P}" rev-parse HEAD)" ]; then echec C "un commit a été créé" ; fi
if s="$(sh "${T}/tools/gabarit.sh" 2>&1)"; then echec C "la porte accepte la retouche sur place" ; fi
if printf '%s' "${s}" | grep -q 'suivi.sh\|incomplète'; then echec C "la porte refuse un fichier aligné" ; fi
if s="$(aligner preparer)"; then echec C2 "une branche déjà là est réutilisée" ; fi ; dit C2 "${s}" 'existe déjà'

echo "aligner-test — [D] une fois fusionné, seuls restent les écarts à traiter à la main"
valider "${T}" aligner ; git -C "${P}" merge -q --ff-only chore/aligner-gabarit
s="$(aligner etat)" ; dit D "${s}" 'conflit — ' ; dit D "${s}" 'modifié sur place — '
if printf '%s' "${s}" | grep -q 'suivi.sh\|adapte.sh\|neuf.sh'; then echec D "un fichier aligné reste en écart" ; fi

echo "aligner-test — [D2] inscription partielle : seuls les fichiers nommés comptent, un seul à la demande"
Q="${TMP}/partiel" ; mkdir -p "${Q}/tools"
git -C "${G}" show HEAD~1:tools/suivi.sh > "${Q}/tools/suivi.sh" ; git -C "${G}" show HEAD~1:tools/place.sh > "${Q}/tools/place.sh"
aligner inscrire "${Q}" tools/suivi.sh tools/place.sh > /dev/null
s="$(aligner aligner "${Q}" tools/suivi.sh)" ; dit D2 "${s}" 'suivi.sh'
if printf '%s' "${s}" | grep -q 'place.sh\|neuf.sh'; then echec D2 "le choix de fichiers est ignoré — ${s}" ; fi
s="$(aligner aligner "${Q}")" ; dit D2 "${s}" 'place.sh'
if printf '%s' "${s}" | grep -q 'neuf.sh'; then echec D2 "un fichier non repris est imposé" ; fi

echo "aligner-test — [D3] un lien symbolique ou un chemin sortant n'est ni suivi ni écrit"
echo dehors > "${TMP}/dehors" ; rm "${Q}/tools/suivi.sh" ; ln -s "${TMP}/dehors" "${Q}/tools/suivi.sh"
sed 's/^\(=\ttools\/suivi.sh\t\)[^\t]*/\1ancienne/' "${Q}/tools/gabarit.txt" > "${TMP}/m"
printf '~\ttools/../../dehors\tx\ty\n' >> "${TMP}/m" ; cat "${TMP}/m" > "${Q}/tools/gabarit.txt"
s="$(aligner aligner "${Q}")" ; dit D3 "${s}" 'chemin refusé' ; dit D3 "${s}" 'tools/../../dehors' ; dit D3 "${s}" 'tools/suivi.sh'
if [ "$(cat "${TMP}/dehors")" != dehors ]; then echec D3 "un fichier hors du projet a été écrit" ; fi
mv "${Q}/tools/gabarit.txt" "${TMP}/vrai" ; ln -s "${TMP}/vrai" "${Q}/tools/gabarit.txt"
if aligner aligner "${Q}" > /dev/null; then echec D3 "un manifeste en lien symbolique est suivi" ; fi

echo "aligner-test — [E] projet non inscrit, référence introuvable : échec dit, les autres projets sont traités"
printf 'absente %s\n%s %s\n' "${P}" "${ref}" "${P}" > "${ALM_AVALS}"
if s="$(aligner etat)"; then echec E "la référence introuvable passe" ; fi
dit E "${s}" 'introuvable' ; dit E "${s}" 'conflit — '

if [ "${fail}" -ne 0 ]; then echo "aligner-test : ÉCHEC." >&2 ; exit 1 ; fi
echo "aligner-test : OK."
