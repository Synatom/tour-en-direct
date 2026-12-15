#!/bin/bash
# test-garde-public.sh : prouve que la garde REFUSE quand la liste locale des mots interdits manque (absente, vide,
# illisible), et qu'elle juge encore les mots quand la liste est là, dans ses trois modes.
# Tout se passe dans des dépôts jetables, avec une liste FICTIVE : HOME et la config git globale sont remplacés,
# la vraie liste n'est jamais lue.
#
#   bash outils/test-garde-public.sh      code 0 si tout passe, 1 sinon
set -u
# Lancé par le crochet d'un worktree lié, git exporte GIT_DIR et GIT_INDEX_FILE absolus (et GIT_AUTHOR_…) : sans les
# ôter, les dépôts jetables écriraient dans le dépôt du commit en cours (vu le 15-12 : core.bare et user.* posés dans
# sa config, deux commits sur sa branche).
for v in $(compgen -e); do
  case "$v" in GIT_*) unset "$v" ;; esac
done
ICI="$(cd "$(dirname "$0")" && pwd)"
GARDE="$ICI/garde-public.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test-garde.XXXXXX")" || exit 2
trap 'chmod -R u+rwx "$TMP"; rm -rf "$TMP"' EXIT
export HOME="$TMP/maison" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset TOUR_MOTS_INTERDITS
mkdir -p "$HOME"
NOM='Quidam-Fictif-Zq7' # inventé pour ce test, jamais un vrai nom
ECHECS=0

depot() { # $1 dossier, $2 texte de la page : un dépôt jetable, une copie de la garde, un commit
  mkdir -p "$1/outils"
  cp "$GARDE" "$1/outils/garde-public.sh"
  chmod +x "$1/outils/garde-public.sh"
  printf '%s\n' "$2" > "$1/page.html"
  git -C "$1" init -q
  git -C "$1" config user.name garde-test
  git -C "$1" config user.email garde-test@users.noreply.github.com
  git -C "$1" add -A
  git -C "$1" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q -m "page de test"
}

verifier() { # $1 libellé, $2 code attendu, $3 texte attendu dans la sortie, puis la commande
  local libelle="$1" attendu="$2" texte="$3" sortie code vu
  shift 3
  sortie="$("$@" 2>&1)"
  code=$?
  vu=absent
  printf '%s\n' "$sortie" | grep -q -F -- "$texte" && vu=présent
  if [ "$code" = "$attendu" ] && [ "$vu" = présent ]; then
    echo "ok    - $libelle"
  else
    echo "ÉCHEC - $libelle : code $code (attendu $attendu), « $texte » $vu"
    printf '%s\n' "$sortie" | sed 's/^/        | /'
    ECHECS=$((ECHECS + 1))
  fi
}

PROPRE="$TMP/propre"
depot "$PROPRE" '<p>Bonjour.</p>'
SALE="$TMP/sale"
depot "$SALE" "<p>Le dossier de $NOM.</p>"
printf 'Corrige la page\n' > "$TMP/msg-propre"
printf 'Corrige la page de %s\n' "$NOM" > "$TMP/msg-sale"

LISTE="$TMP/liste.txt"
printf '# noms fictifs\n\n%s\n' "$NOM" > "$LISTE"
CRLF="$TMP/liste-crlf.txt"
printf '# noms fictifs\r\n%s\r\n' "$NOM" > "$CRLF"
VIDE="$TMP/vide.txt"
: > "$VIDE"
BLANCHE="$TMP/blanche.txt"
printf '# rien que des commentaires\n\n   \n' > "$BLANCHE"
FERMEE="$TMP/fermee.txt"
printf '%s\n' "$NOM" > "$FERMEE"
chmod 000 "$FERMEE"
DOSSIER="$TMP/dossier-liste"
mkdir -p "$DOSSIER"
ABSENTE="$TMP/absente.txt"
DEFAUT="$HOME/.config/tour-en-direct/mots-interdits.txt"
G_PROPRE="$PROPRE/outils/garde-public.sh"
G_SALE="$SALE/outils/garde-public.sh"

# Sans liste : refus (code 1), et le message dit où la mettre.
verifier "liste absente au chemin par défaut : refus qui donne le chemin" 1 "$DEFAUT" "$G_PROPRE"
verifier "liste absente (TOUR_MOTS_INTERDITS) : refus" 1 "$ABSENTE" env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE"
verifier "liste vide : refus" 1 "$VIDE" env TOUR_MOTS_INTERDITS="$VIDE" "$G_PROPRE"
verifier "liste sans aucun mot (commentaires, blancs) : refus" 1 "$BLANCHE" env TOUR_MOTS_INTERDITS="$BLANCHE" "$G_PROPRE"
if [ -r "$FERMEE" ]; then
  echo "saut  - liste illisible : ce compte lit même un fichier en 000 (root ?)"
else
  verifier "liste illisible : refus" 1 "$FERMEE" env TOUR_MOTS_INTERDITS="$FERMEE" "$G_PROPRE"
fi
verifier "liste qui est un dossier : refus" 1 "$DOSSIER" env TOUR_MOTS_INTERDITS="$DOSSIER" "$G_PROPRE"
verifier "--message, liste absente : refus" 1 "$ABSENTE" \
  env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE" --message "$TMP/msg-propre"
verifier "--historique, liste absente : refus" 1 "$ABSENTE" \
  env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE" --historique

# Avec la liste : ce qui ne porte aucun mot passe, ce qui en porte un est refusé.
verifier "liste présente, aucun nom : passe" 0 "rien de personnel" env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"
verifier "liste présente, un nom dans un fichier : refus" 1 "mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_SALE"
verifier "--message, liste présente, aucun nom : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-propre"
verifier "--message, liste présente, un nom : refus" 1 "mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-sale"
verifier "--historique, liste présente, aucun nom : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --historique
verifier "--historique, liste présente, un nom dans un fichier : refus" 1 "mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_SALE" --historique
verifier "liste en CRLF, un nom dans un fichier : refus" 1 "mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CRLF" "$G_SALE"
verifier "--message, liste en CRLF, un nom : refus" 1 "mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CRLF" "$G_PROPRE" --message "$TMP/msg-sale"

# Une autre entrée qui manque ne fait pas passer la garde non plus.
verifier "--message sur un fichier absent : arrêt (code 2)" 2 "fichier lisible" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-absent"
verifier "fichier temporaire impossible (TMPDIR inutilisable) : arrêt clair (code 2)" 2 "fichier temporaire" \
  env TOUR_MOTS_INTERDITS="$LISTE" TMPDIR="$TMP/inexistant" "$G_PROPRE"

# Lancé par le crochet pre-commit d'un worktree lié, le test n'écrit que dans ses dépôts jetables : un vrai commit
# dans le worktree d'un dépôt hôte jetable, dont le crochet relance ce test, laisse l'hôte intact.
# shellcheck disable=SC2329 # appelée par verifier, à travers "$@"
hote_intact() { # $1 worktree de l'hôte : pas bare, son propre user.name, la base plus un seul commit
  [ "$(git -C "$1" config --bool core.bare)" = false ] &&
    [ "$(git -C "$1" config user.name)" = hote-test ] &&
    [ "$(git -C "$1" rev-list --count HEAD)" = 2 ] &&
    echo "hôte intact"
}
if [ -z "${TEST_GARDE_IMBRIQUE:-}" ]; then
  HOTE="$TMP/hote"
  mkdir -p "$HOTE"
  git -C "$HOTE" init -q
  git -C "$HOTE" config user.name hote-test
  git -C "$HOTE" config user.email hote-test@users.noreply.github.com
  git -C "$HOTE" -c commit.gpgsign=false commit -q --allow-empty -m "base de l'hôte"
  git -C "$HOTE" worktree add -q "$TMP/hote-wt" -b travail
  printf '#!/bin/bash\nTEST_GARDE_IMBRIQUE=1 exec bash %q\n' "$ICI/test-garde-public.sh" > "$HOTE/.git/hooks/pre-commit"
  chmod +x "$HOTE/.git/hooks/pre-commit"
  verifier "lancé par le crochet d'un worktree : le test passe" 0 "tout passe" \
    git -C "$TMP/hote-wt" -c commit.gpgsign=false commit -q --allow-empty -m "commit de l'hôte"
  verifier "lancé par le crochet d'un worktree : le dépôt hôte reste intact" 0 "hôte intact" \
    hote_intact "$TMP/hote-wt"
fi

echo
if [ "$ECHECS" = 0 ]; then
  echo "test-garde-public : tout passe."
  exit 0
fi
echo "test-garde-public : $ECHECS échec(s)."
exit 1
