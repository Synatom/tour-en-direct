#!/bin/bash
# test-garde-public.sh : prouve que la garde REFUSE quand la liste locale des mots interdits manque (absente, vide,
# illisible, binaire, hors UTF-8), qu'une recherche en panne l'arrête au lieu de la faire passer, et qu'elle juge
# encore les mots quand la liste est là, dans ses trois modes et quelle que soit la locale de l'appelant.
# Tout se passe dans des dépôts jetables, avec des mots FICTIFS : HOME, TMPDIR et la config git globale sont remplacés,
# la vraie liste n'est jamais lue.
#
#   bash outils/test-garde-public.sh      code 0 si les ATTENDUS cas passent tous, 1 sinon (un cas sauté compte)
set -u
# Lancé par le crochet d'un worktree lié, git exporte GIT_DIR et GIT_INDEX_FILE absolus (et GIT_AUTHOR_…) : sans les
# ôter, les dépôts jetables écriraient dans le dépôt du commit en cours (vu le 15-12 : core.bare et user.* posés dans
# sa config, deux commits sur sa branche).
for v in $(compgen -e); do
  case "$v" in GIT_*) unset "$v" ;; esac
done
ICI="$(cd "$(dirname "$0")" && pwd)"
GARDE="$ICI/garde-public.sh"
VRAI_GREP="$(command -v grep)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test-garde.XXXXXX")" || exit 2
trap 'chmod -R u+rwx "$TMP"; rm -rf "$TMP"' EXIT
export HOME="$TMP/maison" TMPDIR="$TMP" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset TOUR_MOTS_INTERDITS
mkdir -p "$HOME"
# Inventés pour ce test, jamais un vrai nom. META porte des métacaractères d'expression régulière, crochet non fermé.
NOM='Quidam-Fictif-Zq7'
AUTRE='Autre-Fictif-Kx4'
META='Zorba[Fictif(Q9)*+'
ACCENT='Éloïse-Fictive-Wq3'
ACCENT_MAJ='ÉLOÏSE-FICTIVE-WQ3'
PERMISE='quidam-fictif@users.noreply.github.com'
# Bâtis à l'exécution : écrits en clair, la garde refuserait ce fichier lui-même.
PUBLIQUE="$(printf '%s@%s' quidam-fictif exemple.invalid)"
COMPTE="$(printf '/%s/quidam-fictif' Users)"
# Chaque cas compte : un cas sauté (root lit un fichier en 000) ou disparu fait échouer le test.
ATTENDUS=42
[ -n "${TEST_GARDE_IMBRIQUE:-}" ] && ATTENDUS=$((ATTENDUS - 2)) # le test relancé par le crochet de l'hôte : sans eux
PASSES=0
ECHECS=0
SAUTS=0

depot() { # $1 dossier, $2 texte de la page, $3 message (facultatif) : un dépôt jetable, une copie de la garde, un commit
  mkdir -p "$1/outils"
  cp "$GARDE" "$1/outils/garde-public.sh"
  chmod +x "$1/outils/garde-public.sh"
  printf '%s\n' "$2" > "$1/page.html"
  git -C "$1" init -q
  git -C "$1" config user.name garde-test
  git -C "$1" config user.email garde-test@users.noreply.github.com
  git -C "$1" add -A
  git -C "$1" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q -m "${3:-page de test}"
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
    PASSES=$((PASSES + 1))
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
depot "$TMP/nom-dans-message" '<p>Bonjour.</p>' "Page de $NOM"
depot "$TMP/meta" "<p>Le dossier de $META.</p>"
depot "$TMP/accent" "<p>Le dossier de $ACCENT_MAJ.</p>"
depot "$TMP/compte" "<p>Voir $COMPTE/page.</p>"
depot "$TMP/courriel" "<p>Écrire à $PUBLIQUE.</p>"
depot "$TMP/permise" "<p>Écrire à $PERMISE.</p>"
depot "$TMP/auteur" '<p>Bonjour.</p>'
git -C "$TMP/auteur" -c user.email="$PUBLIQUE" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
  commit -q --allow-empty -m "autre auteur"
mkdir -p "$TMP/hors-git/outils" # la garde et une page, sans dépôt git
cp "$GARDE" "$TMP/hors-git/outils/garde-public.sh"
printf '<p>Le dossier de %s.</p>\n' "$NOM" > "$TMP/hors-git/page.html"
printf 'Corrige la page\n' > "$TMP/msg-propre"
printf 'Corrige la page de %s\n' "$NOM" > "$TMP/msg-sale"
printf 'Corrige la page de %s\n' "$META" > "$TMP/msg-meta"
printf 'Corrige la page de %s\n' "$ACCENT_MAJ" > "$TMP/msg-accent"
printf 'R\351sum\351 pour %s\n' "$NOM" > "$TMP/msg-latin1" # octets Latin-1 : pas de l'UTF-8
printf 'R\351sum\351 dans %s\n' "$COMPTE" > "$TMP/msg-latin1-compte"
printf 'Corrige la page de %s\n\000\n' "$NOM" > "$TMP/msg-nul"
printf 'Écrire à %s\n' "$PUBLIQUE" > "$TMP/msg-courriel"

LISTE="$TMP/liste.txt"
printf '# noms fictifs\n\n%s\n' "$NOM" > "$LISTE"
CRLF="$TMP/liste-crlf.txt"
printf '# noms fictifs\r\n%s\r\n' "$NOM" > "$CRLF"
CR="$TMP/liste-cr.txt"
printf '%s\r%s\r' "$AUTRE" "$NOM" > "$CR"
LISTE_META="$TMP/liste-meta.txt"
printf '%s\n%s\n' "$META" "$NOM" > "$LISTE_META"
LISTE_ACCENT="$TMP/liste-accent.txt"
printf '%s\n' "$ACCENT" > "$LISTE_ACCENT"
LATIN1="$TMP/liste-latin1.txt"
printf 'Fictif-Latin\351-Kz2\n%s\n' "$NOM" > "$LATIN1"
NUL="$TMP/liste-nul.txt"
printf '%s\n\000\n' "$NOM" > "$NUL"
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
# Un grep qui tombe en panne dès qu'il lit des motifs dans un fichier (-f) : la recherche des mots échoue.
CALE="$TMP/cale"
mkdir -p "$CALE"
# shellcheck disable=SC2016 # "$@" et $a sont pour le script écrit, pas pour ce printf
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = -f ] && { echo "grep : panne simulée" >&2; exit 2; }; done\nexec %q "$@"\n' \
  "$VRAI_GREP" > "$CALE/grep"
chmod +x "$CALE/grep"
G_PROPRE="$PROPRE/outils/garde-public.sh"
G_SALE="$SALE/outils/garde-public.sh"

# Sans liste utilisable : refus (code 1), et le message dit où la mettre.
verifier "liste absente au chemin par défaut : refus qui donne le chemin" 1 "$DEFAUT" "$G_PROPRE"
verifier "liste absente (TOUR_MOTS_INTERDITS) : refus" 1 "$ABSENTE" env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE"
verifier "liste vide : refus" 1 "$VIDE" env TOUR_MOTS_INTERDITS="$VIDE" "$G_PROPRE"
verifier "liste sans aucun mot (commentaires, blancs) : refus" 1 "$BLANCHE" env TOUR_MOTS_INTERDITS="$BLANCHE" "$G_PROPRE"
if [ -r "$FERMEE" ]; then
  echo "saut  - liste illisible : ce compte lit même un fichier en 000 (root ?) ; ce cas n'est pas prouvé"
  SAUTS=$((SAUTS + 1))
else
  verifier "liste illisible : refus" 1 "$FERMEE" env TOUR_MOTS_INTERDITS="$FERMEE" "$G_PROPRE"
fi
verifier "liste qui est un dossier : refus" 1 "$DOSSIER" env TOUR_MOTS_INTERDITS="$DOSSIER" "$G_PROPRE"
verifier "liste avec un octet nul (UTF-16, binaire) : refus" 1 "$NUL" env TOUR_MOTS_INTERDITS="$NUL" "$G_PROPRE"
verifier "liste en octets Latin-1 (pas UTF-8), appelant en UTF-8 : refus" 1 "$LATIN1" \
  env LC_ALL=C.UTF-8 TOUR_MOTS_INTERDITS="$LATIN1" "$G_PROPRE"
verifier "--message, liste absente : refus" 1 "$ABSENTE" \
  env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE" --message "$TMP/msg-propre"
verifier "--historique, liste absente : refus" 1 "$ABSENTE" \
  env TOUR_MOTS_INTERDITS="$ABSENTE" "$G_PROPRE" --historique

# Avec la liste : ce qui ne porte aucun mot passe, ce qui en porte un est refusé, par la recherche qui le voit.
verifier "liste présente, aucun nom : passe" 0 "rien de personnel" env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"
verifier "liste présente, un nom dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_SALE"
verifier "--message, liste présente, aucun nom : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-propre"
verifier "--message, liste présente, un nom : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-sale"
verifier "--historique, liste présente, aucun nom : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --historique
verifier "--historique, liste présente, un nom dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_SALE" --historique
verifier "--historique, un nom dans un message de commit seulement : refus" 1 \
  "messages de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/nom-dans-message/outils/garde-public.sh" --historique

# Les fins de ligne de la liste : CRLF (Windows) et CR seul (ancien Mac) donnent les mêmes mots.
verifier "liste en CRLF, un nom dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CRLF" "$G_SALE"
verifier "--message, liste en CRLF, un nom : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CRLF" "$G_PROPRE" --message "$TMP/msg-sale"
verifier "liste en CR seul, un nom dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CR" "$G_SALE"
verifier "--message, liste en CR seul, un nom : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$CR" "$G_PROPRE" --message "$TMP/msg-sale"

# Un mot à métacaractères ([ ( * +) se cherche tel quel et n'empêche pas de trouver les autres.
verifier "mot à métacaractères dans la liste, l'autre nom dans un fichier : refus" 1 \
  "fichiers : mot de la liste locale" env TOUR_MOTS_INTERDITS="$LISTE_META" "$G_SALE"
verifier "--message, mot à métacaractères dans la liste, l'autre nom : refus" 1 \
  "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE_META" "$G_PROPRE" --message "$TMP/msg-sale"
verifier "le mot à métacaractères dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE_META" "$TMP/meta/outils/garde-public.sh"
verifier "--message, le mot à métacaractères : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE_META" "$G_PROPRE" --message "$TMP/msg-meta"

# La locale de l'appelant ne change rien : sans locale (launchd, cron), la casse des accents se replie encore ;
# en UTF-8, une ligne qui porte un octet invalide est encore lue.
verifier "appelant sans locale, majuscules accentuées dans un fichier : refus" 1 "fichiers : mot de la liste locale" \
  env LC_ALL=C TOUR_MOTS_INTERDITS="$LISTE_ACCENT" "$TMP/accent/outils/garde-public.sh"
verifier "--message, appelant sans locale, majuscules accentuées : refus" 1 \
  "message de commit : mot de la liste locale" \
  env LC_ALL=C TOUR_MOTS_INTERDITS="$LISTE_ACCENT" "$G_PROPRE" --message "$TMP/msg-accent"
verifier "--message en octets Latin-1, un nom, appelant en UTF-8 : refus" 1 \
  "message de commit : mot de la liste locale" \
  env LC_ALL=C.UTF-8 TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-latin1"
verifier "--message en octets Latin-1, un chemin de compte, appelant en UTF-8 : refus" 1 \
  "message de commit : chemin de compte" \
  env LC_ALL=C.UTF-8 TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-latin1-compte"
verifier "--message avec un octet nul, un nom : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-nul"

# Une autre entrée qui manque, ou une recherche en panne, arrête la garde (code 2) : jamais « rien de personnel ».
verifier "--message sur un fichier absent : arrêt (code 2)" 2 "fichier lisible" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-absent"
verifier "fichier temporaire impossible (TMPDIR inutilisable) : arrêt clair (code 2)" 2 "fichier temporaire" \
  env TOUR_MOTS_INTERDITS="$LISTE" TMPDIR="$TMP/inexistant" "$G_PROPRE"
verifier "hors d'un dépôt git : arrêt (code 2)" 2 "a échoué" \
  env GIT_CEILING_DIRECTORIES="$TMP" TOUR_MOTS_INTERDITS="$LISTE" "$TMP/hors-git/outils/garde-public.sh"
verifier "--historique hors d'un dépôt git : arrêt (code 2)" 2 "a échoué" \
  env GIT_CEILING_DIRECTORIES="$TMP" TOUR_MOTS_INTERDITS="$LISTE" "$TMP/hors-git/outils/garde-public.sh" --historique
verifier "--message, grep en panne sur la liste : arrêt (code 2)" 2 "a échoué" \
  env PATH="$CALE:$PATH" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-sale"

# Les autres recherches jugent comme avant : chemins de compte, courriels, auteurs.
verifier "chemin de compte dans un fichier : refus" 1 "fichiers : chemin de compte" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/compte/outils/garde-public.sh"
verifier "adresse courriel publique dans un fichier : refus" 1 "fichiers : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/courriel/outils/garde-public.sh"
verifier "adresse noreply de GitHub dans un fichier : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/permise/outils/garde-public.sh"
verifier "--message, adresse courriel publique : refus" 1 "message de commit : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-courriel"
verifier "--historique, un auteur à adresse publique : refus" 1 "auteurs de commit" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/auteur/outils/garde-public.sh" --historique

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
if [ "$ECHECS" = 0 ] && [ "$PASSES" = "$ATTENDUS" ]; then
  echo "test-garde-public : tout passe ($PASSES cas)."
  exit 0
fi
echo "test-garde-public : $PASSES cas passés sur $ATTENDUS attendus, $ECHECS échec(s), $SAUTS sauté(s)."
exit 1
