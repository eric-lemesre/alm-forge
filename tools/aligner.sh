#!/bin/sh
# [impl->req~repercussion-outillee~1]
# Répercute les fichiers du gabarit dans les projets qui les ont repris
# (ADR-0024). Propre au gabarit : l'instanciation retire ce script.
#
#   sh tools/aligner.sh etat [dossier…]              # écarts, sans rien écrire
#   sh tools/aligner.sh preparer [dossier…]          # une branche par projet en retard
#   sh tools/aligner.sh aligner <dossier> [chemin…]  # met à jour ce dossier de travail
#   sh tools/aligner.sh inscrire <dossier> [chemin…] # déclare les fichiers repris
#
# Sans dossier, « etat » et « preparer » lisent la liste des projets dans
# ${ALM_AVALS} (défaut : ~/.config/alm-forge/avals), une ligne par projet :
#   <référence git> <dossier du dépôt>       ex. : origin/main /srv/projets/x
#
# La version répercutée est ${ALM_SOURCE} (défaut : origin/main, sinon HEAD) :
# un travail non fusionné ne part pas dans les projets par mégarde.
#
# Rien n'est committé, poussé ni fusionné : chaque projet garde ses règles de
# commit et sa porte complète.
#
# POSIX sh strict ; git, sed, awk.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GABARIT="${ROOT}/tools/gabarit.sh"
MANIFESTE="tools/gabarit.txt"
BRANCHE="chore/aligner-gabarit"
TAB="$(printf '\t')"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT INT TERM

g() { git -C "${ROOT}" "$@"; }
usage() { sed -n '6,9s/^# *//p' "$0" >&2 ; exit 2 ; }

SOURCE="${ALM_SOURCE:-}"
if [ -z "${SOURCE}" ]; then
    if g rev-parse -q --verify origin/main >/dev/null; then SOURCE=origin/main ; else SOURCE=HEAD ; fi
fi
SOURCE="$(g rev-parse --verify "${SOURCE}^{commit}")"

# Le manifeste vient du projet : un chemin qui en sort, ou qui passe par un lien
# symbolique, ferait écrire ailleurs. Il est refusé.
sur() {  # sur <dossier> <chemin>
    case "/$2/" in *//*|*/../*|*/./*) return 1 ;; esac
    _p="$1" ; _reste="$2"
    while [ -n "${_reste}" ]; do
        _p="${_p}/${_reste%%/*}"
        [ ! -L "${_p}" ] || return 1
        case "${_reste}" in */*) _reste="${_reste#*/}" ;; *) _reste="" ;; esac
    done
}
manifeste_sur() { sur "$1" "${MANIFESTE}" || { echo "ERREUR : $1/${MANIFESTE} passe par un lien symbolique." >&2 ; return 1 ; } ; }
version_de() { g rev-parse -q --verify "$1:$2" 2>/dev/null || true; }
# nu <version> <sortie> <chemin> : le contenu tel qu'un projet le reçoit, sans
# lignes de trace ni appels à l'outillage que l'instanciation retire.
nu() {
    g cat-file blob "$1" > "$2.brut"
    sh "${GABARIT}" --denuder "$2.brut" > "$2.nu"
    case "$3" in
        tools/ci.sh) sed '/^test — .*sh tools\/\(init\|aligner\)-test\.sh$/d' "$2.nu" ;;
        templates/orchestrators/justfile)
            awk '{ bloc = bloc $0 "\n" }
                 NF == 0 { if (bloc !~ /tools\/(init|aligner)\.sh/) printf "%s", bloc ; bloc = "" }
                 END { if (bloc !~ /tools\/(init|aligner)\.sh/) printf "%s", bloc }' "$2.nu" ;;
        *) cat "$2.nu" ;;
    esac > "$2"
}
declare_au_manifeste() { awk -F '\t' -v c="$2" '$2 == c { v = 1 } END { exit !v }' "$1/${MANIFESTE}" ; }
perimetre_source() { g ls-tree -r --name-only "${SOURCE}" | sh "${GABARIT}" --perimetre ; }

# --- inscrire ----------------------------------------------------------------
# Une copie connue de l'historique du gabarit est déclarée identique, à la
# version où elle l'était ; une autre, adaptée, depuis la version la plus proche.
inscrire_fichier() {  # inscrire_fichier <dossier> <chemin>
    _d="$1" ; _c="$2"
    sur "${_d}" "${_c}" || { echo "ERREUR : ${_c} sort du projet ou passe par un lien symbolique." >&2 ; return 1 ; }
    ! declare_au_manifeste "${_d}" "${_c}" || return 0
    if [ ! -f "${_d}/${_c}" ]; then
        _v="$(version_de "${SOURCE}" "${_c}")"
        [ -n "${_v}" ] || { echo "ERREUR : ${_c} n'existe pas dans le gabarit." >&2 ; return 1 ; }
        mkdir -p "${_d}/$(dirname "${_c}")"
        nu "${_v}" "${TMP}/neuf" "${_c}"
        cat "${TMP}/neuf" > "${_d}/${_c}"
        case "$(g ls-tree "${SOURCE}" "${_c}")" in 100755*) chmod +x "${_d}/${_c}" ;; esac
        # Code hérité, sans exigence du projet : même déclaration qu'à l'instanciation.
        # Un document n'a pas à l'être : tools/rattachement.sh ne juge que le code.
        case "${_c}" in *.md|*.txt|*.json|*.jsonc|*.yml) _code="" ;; *) _code=1 ;; esac
        if [ -n "${_code}" ] && [ -f "${_d}/tools/rattachement-herites.txt" ] && sur "${_d}" tools/rattachement-herites.txt; then echo "${_c}" >> "${_d}/tools/rattachement-herites.txt" ; fi
    fi
    _e="$(sh "${GABARIT}" --empreinte "${_d}/${_c}")"
    sh "${GABARIT}" --denuder "${_d}/${_c}" > "${TMP}/copie"
    _proche="" ; _min=""
    for _commit in $(g log --format=%H "${SOURCE}" -- "${_c}"); do
        _v="$(version_de "${_commit}" "${_c}")"
        [ -n "${_v}" ] || continue
        nu "${_v}" "${TMP}/v" "${_c}"
        if cmp -s "${TMP}/v" "${TMP}/copie"; then
            printf '=\t%s\t%s\t%s\n' "${_c}" "${_v}" "${_e}" >> "${_d}/${MANIFESTE}"
            return 0
        fi
        _n="$(diff "${TMP}/v" "${TMP}/copie" | grep -c '^[<>]' || true)"
        if [ -z "${_min}" ] || [ "${_n}" -lt "${_min}" ]; then _min="${_n}" ; _proche="${_v}" ; fi
    done
    [ -n "${_proche}" ] || { echo "ERREUR : ${_c} est inconnu du gabarit." >&2 ; return 1 ; }
    printf '~\t%s\t%s\t%s\n' "${_c}" "${_proche}" "adapté au projet avant l'inscription" >> "${_d}/${MANIFESTE}"
}

inscrire() {
    _dossier="$1" ; shift
    [ -d "${_dossier}/tools" ] || { echo "ERREUR : ${_dossier}/tools n'existe pas." >&2 ; exit 1 ; }
    manifeste_sur "${_dossier}" || exit 1
    if [ ! -f "${_dossier}/${MANIFESTE}" ]; then
        {
            echo "# Fichiers repris du gabarit alm-forge. Tenu par tools/aligner.sh du"
            echo "# gabarit ; format et règles : tools/gabarit.sh."
        } > "${_dossier}/${MANIFESTE}"
    fi
    if [ $# -eq 0 ]; then
        perimetre_source > "${TMP}/perimetre"
        while IFS= read -r c; do
            if [ -f "${_dossier}/${c}" ]; then printf '%s\n' "${c}" ; fi
        done < "${TMP}/perimetre" > "${TMP}/chemins"
    else
        printf '%s\n' "$@" > "${TMP}/chemins"
    fi
    # La porte vient avec son test, et le chapitre qui l'explique.
    printf '%s\n' tools/gabarit.sh tools/gabarit-test.sh >> "${TMP}/chemins"
    [ ! -d "${_dossier}/docs/methode" ] || echo docs/methode/18-repercussion-du-gabarit.md >> "${TMP}/chemins"
    while IFS= read -r c; do inscrire_fichier "${_dossier}" "${c}" ; done < "${TMP}/chemins"
    # Ce que le projet n'a pas : déclaré non repris, pour qu'un fichier ajouté
    # ensuite au gabarit se distingue d'un fichier que le projet a écarté.
    if [ $# -gt 0 ]; then
        declare_au_manifeste "${_dossier}" '*' || printf -- '-\t*\t-\tseuls les fichiers déclarés ici sont repris\n' >> "${_dossier}/${MANIFESTE}"
    else
        while IFS= read -r c; do
            declare_au_manifeste "${_dossier}" "${c}" || printf -- '-\t%s\t-\tabsent du projet à son inscription\n' "${c}" >> "${_dossier}/${MANIFESTE}"
        done < "${TMP}/perimetre"
    fi
    awk -F '\t' '$1 == "=" { i++ } $1 == "~" { a++ } END { printf "%d fichier(s) identique(s) à une version du gabarit, %d adapté(s).\n", i, a }' "${_dossier}/${MANIFESTE}"
}

# --- aligner -----------------------------------------------------------------
# Les lignes de trace du projet reviennent là où il les avait écrites. Elles
# doivent former un seul bloc en tête : au-delà, leur place ne se devine pas.
retracer() {  # retracer <copie du projet> <nouveau contenu dénudé>
    sh "${GABARIT}" --denuder "$1" > "${TMP}/nu"
    diff "${TMP}/nu" "$1" | sed -n 's/^> //p' > "${TMP}/traces"
    if [ ! -s "${TMP}/traces" ]; then cat "$2" ; return 0 ; fi
    _pos="$(diff "${TMP}/nu" "$1" | awk '/^[0-9]/ { n++ ; split($0, p, "a") } END { if (n == 1 && p[1] ~ /^[0-9]+$/ && p[1] < 12) print p[1] }')"
    [ -n "${_pos}" ] || return 1
    sed -n "1,${_pos}p" "$2" | if [ "${_pos}" -gt 0 ]; then cat ; else : ; fi
    cat "${TMP}/traces"
    sed "1,${_pos}d" "$2"
}

# juger <dossier> : une ligne « verdict<TAB>chemin » par fichier à regarder ;
# avec $2 = ecrire, met à jour ceux qui peuvent l'être et le manifeste ; les
# chemins qui suivent restreignent le travail à ces fichiers.
juger() {
    _d="$1" ; _ecrire="${2:-}"
    manifeste_sur "${_d}" || return 1
    [ $# -lt 2 ] || shift
    shift
    printf '%s\n' "$@" > "${TMP}/choix"
    _choix=$#
    : > "${TMP}/manifeste"
    while IFS= read -r entree || [ -n "${entree}" ]; do
        case "${entree}" in
            "=${TAB}"*|"~${TAB}"*) ;;
            *) printf '%s\n' "${entree}" >> "${TMP}/manifeste" ; continue ;;
        esac
        IFS="${TAB}" read -r genre chemin version reste <<EOF
${entree}
EOF
        if [ "${_choix}" -gt 0 ] && ! grep -qxF -- "${chemin}" "${TMP}/choix"; then
            printf '%s\t%s\t%s\t%s\n' "${genre}" "${chemin}" "${version}" "${reste}" >> "${TMP}/manifeste" ; continue
        fi
        verdict="" ; nouvelle="$(version_de "${SOURCE}" "${chemin}")"
        if ! sur "${_d}" "${chemin}"; then verdict="chemin refusé"
        elif [ -z "${nouvelle}" ]; then verdict="retiré du gabarit"
        elif [ ! -f "${_d}/${chemin}" ]; then verdict="absent du projet"
        elif [ "${genre}" = "=" ] && [ "$(sh "${GABARIT}" --empreinte "${_d}/${chemin}")" != "${reste}" ]; then
            verdict="modifié sur place"
        elif [ "${nouvelle}" != "${version}" ]; then
            nu "${nouvelle}" "${TMP}/nouveau" "${chemin}"
            if [ "${genre}" = "=" ]; then
                if retracer "${_d}/${chemin}" "${TMP}/nouveau" > "${TMP}/resultat"; then verdict="à jour possible"
                else verdict="traces hors en-tête" ; fi
            elif ! g cat-file -e "${version}" 2>/dev/null; then verdict="version d'origine inconnue"
            else
                nu "${version}" "${TMP}/base" "${chemin}"
                if git merge-file -p "${_d}/${chemin}" "${TMP}/base" "${TMP}/nouveau" > "${TMP}/resultat" 2>/dev/null
                then verdict="à relire" ; else verdict="conflit" ; fi
            fi
            case "${verdict}" in "à jour possible"|"à relire")
                version="${nouvelle}"
                if [ -n "${_ecrire}" ]; then
                    cat "${TMP}/resultat" > "${_d}/${chemin}"
                    [ "${genre}" != "=" ] || reste="$(sh "${GABARIT}" --empreinte "${_d}/${chemin}")"
                fi ;;
            esac
        fi
        printf '%s\t%s\t%s\t%s\n' "${genre}" "${chemin}" "${version}" "${reste}" >> "${TMP}/manifeste"
        [ -z "${verdict}" ] || printf '%s\t%s\n' "${verdict}" "${chemin}"
    done < "${_d}/${MANIFESTE}"
    if [ -n "${_ecrire}" ]; then cat "${TMP}/manifeste" > "${_d}/${MANIFESTE}" ; fi
    # Fichiers ajoutés au gabarit depuis : le projet ne les a ni repris ni écartés.
    if [ "${_choix}" -eq 0 ] && ! declare_au_manifeste "${_d}" '*'; then
        perimetre_source > "${TMP}/perimetre"
        while IFS= read -r c; do
            declare_au_manifeste "${_d}" "${c}" && continue
            printf 'nouveau\t%s\n' "${c}"
            [ -z "${_ecrire}" ] || inscrire_fichier "${_d}" "${c}"
        done < "${TMP}/perimetre"
    fi
}

# Chaque verdict, expliqué une fois, avec ses fichiers.
rendre() {  # rendre <fichier de verdicts>
    if [ ! -s "$1" ]; then echo "  à jour." ; return 0 ; fi
    awk -F '\t' '
        BEGIN {
            aide["à jour possible"] = "copie en retard, reprise telle quelle"
            aide["à relire"] = "copie adaptée, la correction du gabarit s y fusionne sans conflit : relire"
            aide["chemin refusé"] = "sort du projet ou passe par un lien symbolique (non touché)"
            aide["nouveau"] = "ajouté au gabarit, fourni au projet ; s il n en veut pas : le retirer et le déclarer « - »"
            aide["conflit"] = "copie adaptée, à reporter à la main (non touchée)"
            aide["modifié sur place"] = "à corriger dans le gabarit, ou à déclarer adaptée (non touchée)"
            aide["traces hors en-tête"] = "à reporter à la main (non touchée)"
            aide["retiré du gabarit"] = "à retirer du manifeste, et du projet s il ne sert plus"
            aide["absent du projet"] = "à retirer du manifeste"
            aide["version d\047origine inconnue"] = "à reporter à la main (non touchée)"
        }
        !($1 in f) { ordre[++n] = $1 }
        { f[$1] = f[$1] "\n      " $2 }
        END { for (i = 1; i <= n; i++) printf "  %s — %s :%s\n", ordre[i], aide[ordre[i]], f[ordre[i]] }
    ' "$1"
}
modifiable() { grep -qE "^(à jour possible|à relire|nouveau)${TAB}" "$1"; }

# --- Projets ------------------------------------------------------------------
# « référence<TAB>dossier » par projet : la liste du poste, ou les arguments
# (branche principale distante, sinon HEAD).
projets() {
    if [ $# -gt 0 ]; then
        for d in "$@"; do
            r="$(git -C "${d}" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)"
            printf '%s\t%s\n' "${r:-HEAD}" "$(cd "${d}" && pwd)"
        done
        return 0
    fi
    _liste="${ALM_AVALS:-${XDG_CONFIG_HOME:-${HOME}/.config}/alm-forge/avals}"
    [ -f "${_liste}" ] || { echo "ERREUR : aucun projet donné, et ${_liste} n'existe pas." >&2 ; return 1 ; }
    awk '!/^[[:space:]]*(#|$)/ { r = $1 ; sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, "") ; print r "\t" $0 }' "${_liste}"
}

parcourir() {  # parcourir etat|preparer [dossier…]
    _mode="$1" ; shift
    projets "$@" > "${TMP}/projets"
    _echecs=0
    while IFS="${TAB}" read -r ref depot; do
        echo "• $(basename "${depot}") (${ref})"
        if ! git -C "${depot}" rev-parse -q --verify "${ref}^{commit}" >/dev/null 2>&1; then
            echo "  ÉCHEC : référence ou dépôt introuvable (${depot})." >&2 ; _echecs=$((_echecs + 1)) ; continue
        fi
        if ! git -C "${depot}" cat-file -e "${ref}:${MANIFESTE}" 2>/dev/null; then
            echo "  ÉCHEC : pas de ${MANIFESTE} à cette référence (sh tools/aligner.sh inscrire)." >&2 ; _echecs=$((_echecs + 1)) ; continue
        fi
        # Lecture dans une copie jetable : l'arbre de travail du projet, où une
        # autre personne travaille peut-être, n'est ni lu ni touché.
        rm -rf "${TMP}/copie-projet" ; mkdir "${TMP}/copie-projet"
        git -C "${depot}" archive "${ref}" | tar -xf - -C "${TMP}/copie-projet"
        juger "${TMP}/copie-projet" > "${TMP}/verdicts"
        rendre "${TMP}/verdicts"
        [ "${_mode}" = "preparer" ] && modifiable "${TMP}/verdicts" || continue
        if git -C "${depot}" rev-parse -q --verify "refs/heads/${BRANCHE}" >/dev/null; then
            echo "  ÉCHEC : la branche ${BRANCHE} existe déjà — la fusionner ou la retirer d'abord." >&2 ; _echecs=$((_echecs + 1)) ; continue
        fi
        travail="${ALM_ALIGNEMENT:-${XDG_CACHE_HOME:-${HOME}/.cache}/alm-forge/alignement}/$(basename "${depot}")"
        if ! git -C "${depot}" worktree add -q --no-track -b "${BRANCHE}" "${travail}" "${ref}"; then
            _echecs=$((_echecs + 1)) ; continue
        fi
        juger "${travail}" ecrire > /dev/null
        git -C "${travail}" add -A
        sh "${GABARIT}" --racine "${travail}" 2>&1 | sed 's/^/  /'
        echo "  → prêt dans ${travail} (branche ${BRANCHE}) : relire, jouer la porte du projet, committer."
    done < "${TMP}/projets"
    [ "${_echecs}" -eq 0 ] || { echo "aligner : ${_echecs} projet(s) non traité(s)." >&2 ; exit 1 ; }
}

echo "gabarit : $(g log -1 --format='%h du %cs' "${SOURCE}")"
case "${1:-}" in
    etat|preparer) parcourir "$@" ;;
    inscrire) [ $# -ge 2 ] || usage ; shift ; inscrire "$@" ;;
    aligner)
        [ $# -ge 2 ] || usage
        [ -f "$2/${MANIFESTE}" ] || { echo "ERREUR : $2/${MANIFESTE} n'existe pas (sh tools/aligner.sh inscrire)." >&2 ; exit 1 ; }
        dossier="$2" ; shift 2
        juger "${dossier}" ecrire "$@" > "${TMP}/verdicts" ; rendre "${TMP}/verdicts" ;;
    *) usage ;;
esac
