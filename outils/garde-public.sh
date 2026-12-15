#!/bin/bash
# garde-public.sh : ce dépôt est PUBLIC, tout ce qui y entre est lisible par n'importe qui.
# Refuse (code 1) : un chemin de compte, une adresse courriel, une adresse IP privée ou Tailscale,
# une adresse MAC, et les mots de la liste locale (noms, nom du réseau Wi-Fi, nom de la machine).
# Cette liste vit HORS du dépôt : ~/.config/tour-en-direct/mots-interdits.txt (ou le chemin dans TOUR_MOTS_INTERDITS),
# un mot par ligne. Absente, vide ou illisible : la garde refuse, elle ne passe jamais sans elle.
#
#   bash outils/garde-public.sh               fichiers indexés + user.email (crochet pre-commit)
#   bash outils/garde-public.sh --message F   message de commit (crochet commit-msg)
#   bash outils/garde-public.sh --historique  fichiers + tous les messages et auteurs (CI, à chaque envoi :
#                                             lui donner la liste par TOUR_MOTS_INTERDITS, sinon elle refuse)
set -u
cd "$(dirname "$0")/.." || exit 2
MODE="${1:-}"
LISTE="${TOUR_MOTS_INTERDITS:-$HOME/.config/tour-en-direct/mots-interdits.txt}"
CHEMIN_IP_MAC='/Users/[A-Za-z0-9._-]+|(^|[^0-9.])(10\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])|192\.168|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\.[0-9]{1,3}\.[0-9]{1,3}|([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'
COURRIEL='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
COURRIEL_PERMIS='noreply@anthropic\.com|users\.noreply\.github\.com|noreply@github\.com'
# Gabarit en XXXXXX : GNU mktemp refuse « -t nom » sans X, et un MOTS vide passerait pour une liste absente.
MOTS="$(mktemp "${TMPDIR:-/tmp}/garde-mots.XXXXXX")" ||
  { echo "garde-public : impossible de créer un fichier temporaire dans ${TMPDIR:-/tmp}." >&2; exit 2; }
trap 'rm -f "$MOTS"' EXIT
# Sans les CR d'une liste en CRLF : grep chercherait « mot\r » et ne trouverait jamais rien.
[ -f "$LISTE" ] && [ -r "$LISTE" ] &&
  tr -d '\r' < "$LISTE" | grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*#' > "$MOTS"
echec=0

refus() {
  echo "REFUS ($1) :"
  printf '%s\n' "$2" | sed 's/^/  /'
  echec=1
}

# Sans un seul mot à chercher, la garde ne verrait aucun nom de client : elle refuse au lieu de passer.
[ -s "$MOTS" ] || refus "liste locale des mots interdits" "Absente, vide ou illisible : $LISTE
Mets-y un mot par ligne (noms de personnes et de clients), hors du dépôt, ou donne son chemin dans TOUR_MOTS_INTERDITS."

examiner_texte() { # $1 libellé, $2 texte
  local r
  r="$(printf '%s\n' "$2" | grep -n -E "$CHEMIN_IP_MAC")" && refus "$1 : chemin de compte, IP privée ou MAC" "$r"
  r="$(printf '%s\n' "$2" | grep -n -o -E "$COURRIEL" | grep -v -E "$COURRIEL_PERMIS")" && refus "$1 : adresse courriel" "$r"
  if [ -s "$MOTS" ]; then
    r="$(printf '%s\n' "$2" | grep -n -i -F -f "$MOTS")" && refus "$1 : mot de la liste locale" "$r"
  fi
  return 0
}

examiner_fichiers() {
  local r
  r="$(git grep --cached -n -I -E "$CHEMIN_IP_MAC" -- . ':(exclude)outils/garde-public.sh')" &&
    refus "fichiers : chemin de compte, IP privée ou MAC" "$r"
  r="$(git grep --cached -n -I -o -E "$COURRIEL" -- . ':(exclude)outils/garde-public.sh' | grep -v -E "$COURRIEL_PERMIS")" &&
    refus "fichiers : adresse courriel" "$r"
  if [ -s "$MOTS" ]; then
    r="$(git grep --cached -n -I -i -F -f "$MOTS" -- .)" && refus "fichiers : mot de la liste locale" "$r"
  fi
  return 0
}

case "$MODE" in
  --message)
    if [ ! -f "${2:-}" ] || [ ! -r "${2:-}" ]; then
      echo "garde-public : --message attend un fichier lisible (${2:-aucun})." >&2
      exit 2
    fi
    examiner_texte "message de commit" "$(grep -v '^#' "$2")"
    ;;
  --historique)
    examiner_fichiers
    examiner_texte "messages de commit" "$(git log --format='%B')"
    r="$(git log --format='%ae%n%ce' | sort -u | grep -v -E "$COURRIEL_PERMIS")" &&
      refus "auteurs de commit (adresse publique)" "$r"
    ;;
  "")
    examiner_fichiers
    case "$(git config user.email)" in
      *@users.noreply.github.com) ;;
      *) refus "user.email" "Dépôt public : git config user.email doit être une adresse noreply de GitHub." ;;
    esac
    ;;
  *)
    echo "Option inconnue : $MODE" >&2
    exit 2
    ;;
esac
[ "$echec" = 0 ] && echo "garde-public : rien de personnel."
exit "$echec"
