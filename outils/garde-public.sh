#!/bin/bash
# garde-public.sh : ce dépôt est PUBLIC, tout ce qui y entre est lisible par n'importe qui.
# Refuse (code 1) : un chemin de compte, une adresse courriel, une adresse IP privée ou Tailscale,
# une adresse MAC, et les mots de la liste locale (noms, nom du réseau Wi-Fi, nom de la machine).
# Cette liste vit HORS du dépôt : ~/.config/tour-en-direct/mots-interdits.txt (ou le chemin dans TOUR_MOTS_INTERDITS),
# un mot par ligne, en texte UTF-8. Absente, vide, illisible ou binaire : la garde refuse, elle ne passe jamais sans
# elle. La casse ne compte pas, même celle des lettres accentuées ; les accents comptent : la liste porte chaque
# graphie d'un nom, avec et sans accents.
# S'arrête (code 2) quand une entrée manque ou qu'une recherche tombe en panne (hors d'un dépôt git, par exemple).
#
#   bash outils/garde-public.sh               fichiers indexés + user.email (crochet pre-commit)
#   bash outils/garde-public.sh --message F   message de commit (crochet commit-msg)
#   bash outils/garde-public.sh --historique  fichiers + tous les messages et auteurs : à la main avant un envoi,
#                                             aucune CI ne le lance (sans liste, il refuse aussi)
set -u
# Octet par octet : sous une locale UTF-8, le grep BSD saute EN SILENCE toute ligne qui porte un octet invalide
# (« R\xe9sum\xe9 » faisait passer le nom de la même ligne) et tr s'arrête au milieu de la liste. Seule la recherche
# des mots est refaite en UTF-8, pour replier la casse des lettres accentuées (« É » et « é »).
export LC_ALL=C
UTF8=C.UTF-8
cd "$(dirname "$0")/.." || exit 2
MODE="${1:-}"
LISTE="${TOUR_MOTS_INTERDITS:-$HOME/.config/tour-en-direct/mots-interdits.txt}"
CHEMIN_IP_MAC='/Users/[A-Za-z0-9._-]+|(^|[^0-9.])(10\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])|192\.168|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\.[0-9]{1,3}\.[0-9]{1,3}|([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'
COURRIEL='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
COURRIEL_PERMIS='noreply@anthropic\.com|users\.noreply\.github\.com|noreply@github\.com'
TROUVE=""
echec=0

arret() {
  echo "garde-public : $1" >&2
  exit 2
}

# Gabarit en XXXXXX : GNU mktemp refuse « -t nom » sans X, et un MOTS vide passerait pour une liste absente.
MOTS="$(mktemp "${TMPDIR:-/tmp}/garde-mots.XXXXXX")" || arret "impossible de créer un fichier temporaire dans ${TMPDIR:-/tmp}."
trap 'rm -f "$MOTS"' EXIT

# Lance une recherche (grep, git grep, git log) et met sa sortie dans TROUVE. Elle répond 0 (trouvé) ou 1 (rien) ;
# tout autre code est une panne, qui arrête la garde au lieu de passer pour « rien trouvé ».
chercher() { # $1 ce qui est cherché, puis la commande
  local quoi="$1" code
  shift
  TROUVE="$("$@")"
  code=$?
  [ "$code" -le 1 ] && return "$code"
  arret "la recherche ($quoi) a échoué, code $code : rien n'est vérifié, la garde refuse."
}

dans() { # $1 texte, puis la commande qui le lit sur son entrée ; le code rendu est le sien
  local texte="$1"
  shift
  printf '%s\n' "$texte" | "$@"
}

# La liste n'est utilisable qu'en texte UTF-8 sans octet nul : en UTF-16, en Latin-1 ou binaire, grep et git grep
# échouent sur ses motifs ou rendent « Binary file … matches » à la place des mots. Ses CR deviennent des fins de ligne
# (CRLF ferait chercher « mot\r », CR seul collerait tous les mots en un seul) ; lignes vides et commentaires sont ôtés.
if [ -f "$LISTE" ] && [ -r "$LISTE" ] && iconv -f UTF-8 -t UTF-8 < "$LISTE" > /dev/null &&
  [ "$(tr -d '\000' < "$LISTE" | wc -c)" -eq "$(wc -c < "$LISTE")" ]; then
  liste="$(tr '\r' '\n' < "$LISTE")" || arret "lecture impossible de la liste $LISTE."
  if chercher "mots de la liste" dans "$liste" grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*#'; then
    printf '%s\n' "$TROUVE" > "$MOTS" || arret "écriture impossible dans $MOTS."
  fi
fi

refus() {
  echo "REFUS ($1) :"
  printf '%s\n' "$2" | sed 's/^/  /'
  echec=1
}

# Sans un seul mot à chercher, la garde ne verrait aucun nom de client : elle refuse au lieu de passer.
[ -s "$MOTS" ] || refus "liste locale des mots interdits" "Absente, vide, illisible, binaire ou hors UTF-8 : $LISTE
Mets-y un mot par ligne (noms de personnes et de clients), en texte UTF-8, hors du dépôt, ou donne son chemin dans TOUR_MOTS_INTERDITS."

# Les mots se cherchent deux fois : octet par octet, puis en UTF-8 pour la casse des lettres accentuées.
examiner_texte() { # $1 libellé, $2 texte
  chercher "$1 : chemins" dans "$2" grep -n -E "$CHEMIN_IP_MAC" && refus "$1 : chemin de compte, IP privée ou MAC" "$TROUVE"
  chercher "$1 : courriels" dans "$2" grep -n -o -E "$COURRIEL" &&
    chercher "$1 : courriels permis" dans "$TROUVE" grep -v -E "$COURRIEL_PERMIS" &&
    refus "$1 : adresse courriel" "$TROUVE"
  if [ -s "$MOTS" ]; then
    if chercher "$1 : mots" dans "$2" grep -n -i -F -f "$MOTS" ||
      chercher "$1 : mots, en UTF-8" dans "$2" env LC_ALL="$UTF8" grep -n -i -F -f "$MOTS"; then
      refus "$1 : mot de la liste locale" "$TROUVE"
    fi
  fi
  return 0
}

examiner_fichiers() {
  chercher "fichiers : chemins" git grep --cached -n -I -E "$CHEMIN_IP_MAC" -- . ':(exclude)outils/garde-public.sh' &&
    refus "fichiers : chemin de compte, IP privée ou MAC" "$TROUVE"
  chercher "fichiers : courriels" git grep --cached -n -I -o -E "$COURRIEL" -- . ':(exclude)outils/garde-public.sh' &&
    chercher "fichiers : courriels permis" dans "$TROUVE" grep -v -E "$COURRIEL_PERMIS" &&
    refus "fichiers : adresse courriel" "$TROUVE"
  if [ -s "$MOTS" ]; then
    if chercher "fichiers : mots" git grep --cached -n -I -i -F -f "$MOTS" -- . ||
      chercher "fichiers : mots, en UTF-8" env LC_ALL="$UTF8" git grep --cached -n -I -i -F -f "$MOTS" -- .; then
      refus "fichiers : mot de la liste locale" "$TROUVE"
    fi
  fi
  return 0
}

case "$MODE" in
  --message)
    if [ ! -f "${2:-}" ] || [ ! -r "${2:-}" ]; then
      arret "--message attend un fichier lisible (${2:-aucun})."
    fi
    # -a : un octet nul ferait rendre « Binary file … matches » au lieu du message.
    chercher "message sans ses commentaires" grep -a -v '^#' "$2"
    examiner_texte "message de commit" "$TROUVE"
    ;;
  --historique)
    examiner_fichiers
    chercher "messages de commit" git log --format='%B'
    examiner_texte "messages de commit" "$TROUVE"
    chercher "auteurs de commit" git log --format='%ae%n%ce' &&
      chercher "auteurs de commit permis" dans "$TROUVE" grep -v -E "$COURRIEL_PERMIS" &&
      refus "auteurs de commit (adresse publique)" "$(dans "$TROUVE" sort -u)"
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
