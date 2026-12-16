#!/bin/bash
# garde-public.sh : ce dépôt est PUBLIC, tout ce qui y entre est lisible par n'importe qui.
# Refuse (code 1) : un chemin de compte, une adresse courriel (sauf une adresse noreply de GitHub ou d'Anthropic, tout
# entière), une adresse IP privée ou Tailscale, une adresse MAC, et les mots de la liste locale (noms, nom du réseau
# Wi-Fi, nom de la machine).
# Cette liste vit HORS du dépôt : ~/.config/tour-en-direct/mots-interdits.txt (ou le chemin dans TOUR_MOTS_INTERDITS),
# un mot par ligne, en texte UTF-8. Absente, vide, illisible ou binaire : la garde refuse, elle ne passe jamais sans
# elle. La casse ne compte pas, même celle des lettres accentuées ; les accents comptent : la liste porte chaque
# graphie d'un nom, avec et sans accents.
# S'arrête (code 2) quand une entrée manque ou qu'une recherche tombe en panne (hors d'un dépôt git, par exemple).
#
#   bash outils/garde-public.sh               fichiers indexés, user.email, auteur et committer du commit (crochet
#     pre-commit)
#   bash outils/garde-public.sh --commit-msg F
#     (crochet commit-msg) le message tel que git l'enregistrera : ses lignes de commentaire n'en sont ôtées que
#     quand git les ôte (plus bas)
#   bash outils/garde-public.sh --message F   à la main, un message à donner par -m ou -F : toutes ses lignes,
#     « # » comprises, comme git les garde alors
#   bash outils/garde-public.sh --historique  à la main avant un envoi, aucune CI ne le lance (sans liste, il refuse
#     aussi). Relit les fichiers indexés, puis chaque commit que `git rev-list --all` atteint (branches, étiquettes,
#     branches distantes, notes, stash) : le contenu de chacun de ses fichiers, son message, le nom et l'adresse de
#     son auteur et de son committer. Puis chaque étiquette annotée que `git rev-list --all --objects` atteint, même
#     posée sur une autre étiquette ou rangée hors de refs/tags : son nom, son message, le nom et l'adresse de qui
#     l'a posée. Et le nom de chaque référence. Chaque objet se lit tel qu'il est écrit (un git replace ne le cache
#     pas), les noms et les messages en UTF-8 (quel que soit i18n.logOutputEncoding).
#     Ne relit pas :
#     - les noms de fichiers ;
#     - un fichier ou un arbre qu'une étiquette ou une référence viserait sans passer par un commit : posé par
#       git update-ref refs/autre/x <blob> (hors de refs/heads, où git le refuse), il part avec git push --mirror
#       ou avec l'envoi de cette référence (mesuré) ;
#     - la signature d'une étiquette ;
#     - les en-têtes d'un commit autres que l'auteur et le committer : mergetag, la copie d'une étiquette signée
#       qu'une fusion embarque (son message, le nom et l'adresse de qui l'a posée), ou un en-tête ajouté à la main ;
#     - une étiquette mal formée, écrite par git hash-object --literally (git mktag la refuse, git fsck la laisse
#       passer : mesuré) : un en-tête ajouté après « tagger », ou une ligne « \r » à la place de la ligne vide qui
#       ouvre le message, cache ce que porte cet en-tête ou tout le message ;
#     - un nom accentué écrit dans un autre encodage que l'UTF-8, dans un fichier ou dans le message d'une étiquette
#       (git tag ne le convertit pas) : lu octet par octet, il n'est plus le mot de la liste ;
#     - ce qu'aucune référence n'atteint (reflog, objets perdus), qu'un envoi n'emporte pas.
# Les crochets tournent avec git commit : pre-commit, puis commit-msg. git merge, quand il crée une fusion, ne lance
# que commit-msg : le message de la fusion est relu, ni ses fichiers ni ses identités. Cherry-pick (même avec -e),
# revert, rebase (sauf reword), am et merge en avance rapide n'en lancent aucun des deux : ni les fichiers, ni les
# identités, ni les messages des commits qu'ils font entrer ne sont relus (mesuré sans conflit). --no-verify, avec
# git commit ou git merge, saute les deux crochets. git tag, git notes et git stash n'en lancent aucun.
# commit-msg relit le message tel que git l'enregistrera (mesuré). Sans éditeur (-m, -F, git merge -m), git en garde
# les lignes « # » : il les relit. Avec un éditeur, il n'ôte que les lignes qui commencent par core.commentChar (ou
# core.commentString), comme git. Il suit aussi commit.cleanup : strip les ôte même sans éditeur, verbatim et
# whitespace les gardent, scissors, avec un éditeur, garde les lignes « # » et coupe à la ligne des ciseaux. Avec
# « auto », git choisit le caractère sans le dire au crochet, et pas de la même façon selon sa version (mesuré : une
# ligne « # » qui termine le message, git 2.50 la garde, git 2.54 l'ôte) : commit-msg relit alors tout, le modèle de
# l'éditeur compris, où un nom de fichier peut faire refuser. Avec -v, hors scissors (où il coupe aux ciseaux comme
# git), il relit aussi le diff que git met sous les ciseaux : un nom qu'un commit retire d'un fichier y fait refuser.
# Il ne voit pas --cleanup donné sur la ligne de commande : avec un
# éditeur, --cleanup=verbatim, whitespace ou scissors fait garder à git des lignes de commentaire que commit-msg ôte
# (une ligne tapée, ou le modèle et ses noms de fichiers). Il ne reconnaît pas non plus un nom accentué d'un message
# écrit en Latin-1, que git convertit ensuite en UTF-8. Tout cela, seul --historique le relit.
# Identités : leur nom et la partie locale de leur adresse (ce qui précède le « @ ») se jugent comme le texte (mots
# de la liste, chemins, adresses) ; le domaine ne se compare pas aux mots. Au commit, ce sont l'auteur et le committer
# que git var donne (user.name et user.email, ou ce que --author, -c ou GIT_AUTHOR_… / GIT_COMMITTER_… y mettent), et
# leur adresse doit être une adresse noreply de GitHub. En --historique, ce sont l'auteur et le committer de chaque
# commit, et qui a posé chaque étiquette annotée relue. La vraie liste peut donc refuser un historique qui passait :
# après un changement de la liste ou de la garde, relancer --historique sur la vraie liste.
set -u
# Octet par octet : sous une locale UTF-8, le grep BSD saute EN SILENCE toute ligne qui porte un octet invalide
# (« R\xe9sum\xe9 » faisait passer le nom de la même ligne) et tr s'arrête au milieu de la liste. Seule la recherche
# des mots est refaite en UTF-8, pour replier la casse des lettres accentuées (« É » et « é »).
export LC_ALL=C
UTF8=C.UTF-8
# Le grep BSD lit GREP_OPTIONS : hérité de l'appelant (-x, -v…), il changerait chaque recherche (-x : un nom dans une
# phrase passait).
unset GREP_OPTIONS
# Un objet remplacé (git replace) se lisait à la place du vrai : un commit qui porte un nom passait pour son
# remplaçant propre, alors qu'un envoi emporte le vrai. Chaque objet se lit tel qu'il est écrit.
export GIT_NO_REPLACE_OBJECTS=1
cd "$(dirname "$0")/.." || exit 2
MODE="${1:-}"
LISTE="${TOUR_MOTS_INTERDITS:-$HOME/.config/tour-en-direct/mots-interdits.txt}"
CHEMIN_IP_MAC='/Users/[A-Za-z0-9._-]+|(^|[^0-9.])(10\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])|192\.168|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\.[0-9]{1,3}\.[0-9]{1,3}|([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'
COURRIEL='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
# Une adresse n'est permise que TOUTE ENTIÈRE : chaque filtre ancre ce motif sur l'adresse trouvée, d'un bout à
# l'autre. Une partie ne suffit pas : un domaine noreply prolongé d'un autre domaine, ou un fichier dont le nom porte
# une adresse permise (git grep -o écrit « fichier:ligne:adresse »), faisaient passer une adresse publique.
COURRIEL_PERMIS='(noreply@anthropic\.com|[A-Za-z0-9._%+-]+@users\.noreply\.github\.com|noreply@github\.com)'
NOREPLY_GITHUB='^[A-Za-z0-9._%+-]+@users\.noreply\.github\.com$'
ADRESSE_PERMISE="^$COURRIEL_PERMIS\$"
# Les lignes où git fait commencer une signature (OpenPGP, X.509, SSH).
SIGNATURE='^-----BEGIN (PGP SIGNATURE|PGP MESSAGE|SIGNED MESSAGE|SSH SIGNATURE)-----'
TROUVE=""
LISTE_LUE=0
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
    [ -s "$MOTS" ] && LISTE_LUE=1
  fi
fi

refus() {
  echo "REFUS ($1) :"
  printf '%s\n' "$2" | sed 's/^/  /'
  echec=1
}

# Sans un seul mot à chercher, la garde ne verrait aucun nom de client : elle refuse au lieu de passer.
[ "$LISTE_LUE" = 1 ] || refus "liste locale des mots interdits" "Absente, vide, illisible, binaire ou hors UTF-8 : $LISTE
Mets-y un mot par ligne (noms de personnes et de clients), en texte UTF-8, hors du dépôt, ou donne son chemin dans TOUR_MOTS_INTERDITS."

# Vrai quand les mots sont à chercher (la liste a été lue ; sinon le refus est déjà dit). Vidée depuis (un ménage du
# dossier temporaire), grep n'y trouverait plus rien et git grep -f trouverait tout : la garde s'arrête.
mots_prets() {
  [ "$LISTE_LUE" = 1 ] || return 1
  [ -s "$MOTS" ] || arret "la liste des mots ($MOTS) s'est vidée en cours de route : rien n'est vérifié, la garde refuse."
}

# grep -o écrit chaque adresse trouvée en fin de ligne, après « ligne: » (git grep : « fichier:ligne: ») ; une adresse
# ne porte aucun « : ». Permise : ce qui suit le dernier « : », en entier.
PERMISE_APRES_DEUX_POINTS="(^|:)$COURRIEL_PERMIS\$"

# Les mots se cherchent deux fois : octet par octet, puis en UTF-8 pour la casse des lettres accentuées.
examiner_texte() { # $1 libellé, $2 texte
  chercher "$1 : chemins" dans "$2" grep -n -E "$CHEMIN_IP_MAC" && refus "$1 : chemin de compte, IP privée ou MAC" "$TROUVE"
  chercher "$1 : courriels" dans "$2" grep -n -o -E "$COURRIEL" &&
    chercher "$1 : courriels permis" dans "$TROUVE" grep -v -E -e "$PERMISE_APRES_DEUX_POINTS" &&
    refus "$1 : adresse courriel" "$TROUVE"
  if mots_prets; then
    if chercher "$1 : mots" dans "$2" grep -n -i -F -f "$MOTS" ||
      chercher "$1 : mots, en UTF-8" dans "$2" env LC_ALL="$UTF8" grep -n -i -F -f "$MOTS"; then
      refus "$1 : mot de la liste locale" "$TROUVE"
    fi
  fi
  return 0
}

# --text : un fichier texte que .gitattributes marque binaire se lit aussi (-I le sautait). Une image, si une entre un
# jour, se lit donc octet par octet : un mot court peut s'y trouver par hasard, un refus à relire plutôt qu'un nom
# qui passe.
examiner_fichiers() { # $1 libellé, puis ce que git grep lit : --cached (l'index) ou des commits
  local quoi="$1"
  shift
  # -e : un motif sans -e est le premier mot qui n'est pas une option, et « --cached » placé après lui serait lu
  # comme une révision.
  chercher "$quoi : chemins" git grep -n --text -E -e "$CHEMIN_IP_MAC" "$@" -- . &&
    refus "$quoi : chemin de compte, IP privée ou MAC" "$TROUVE"
  chercher "$quoi : courriels" git grep -n --text -o -E -e "$COURRIEL" "$@" -- . &&
    chercher "$quoi : courriels permis" dans "$TROUVE" grep -v -E -e "$PERMISE_APRES_DEUX_POINTS" &&
    refus "$quoi : adresse courriel" "$TROUVE"
  if mots_prets; then
    if chercher "$quoi : mots" git grep -n --text -i -F -f "$MOTS" "$@" -- . ||
      chercher "$quoi : mots, en UTF-8" env LC_ALL="$UTF8" git grep -n --text -i -F -f "$MOTS" "$@" -- .; then
      refus "$quoi : mot de la liste locale" "$TROUVE"
    fi
  fi
  return 0
}

# L'auteur ou le committer du commit en cours, tel que git var le donne (« Nom <adresse> date fuseau ») : git ôte < >
# et les retours à la ligne d'un nom et d'une adresse, le premier « < » ouvre donc l'adresse et le « > » suivant la
# ferme. Le crochet pre-commit reçoit --author en variables : git var le voit.
examiner_identite() { # $1 GIT_AUTHOR_IDENT ou GIT_COMMITTER_IDENT, $2 libellé (« auteur », « committer »)
  local adresse
  chercher "$2 du commit" git var "$1" || arret "git var $1 n'a rien rendu : rien n'est vérifié."
  adresse="${TROUVE#* <}"
  adresse="${adresse%%>*}"
  [[ "$adresse" =~ $NOREPLY_GITHUB ]] ||
    refus "$2 du commit (adresse publique)" "Dépôt public : son adresse doit être une adresse noreply de GitHub."
  # Le nom, puis la partie locale de l'adresse : le domaine ne se compare pas aux mots.
  examiner_texte "$2 du commit" "${TROUVE%% <*}
${adresse%%@*}"
}

# Chaque commit que git rev-list --all atteint (branches, étiquettes, branches distantes, notes, stash) : un nom
# retiré depuis, ou posé sur une autre branche, partirait encore avec un envoi. Par lots de 500 commits (20 Ko
# d'empreintes) : une ligne de commande a une taille maximale.
examiner_historique() {
  local commits i n
  chercher "historique : commits" git rev-list --all || arret "git rev-list --all a répondu 1 : rien n'est vérifié."
  # shellcheck disable=SC2206 # des empreintes hexadécimales, une par ligne : ni espace ni joker
  commits=($TROUVE)
  n=${#commits[@]}
  i=0
  while [ "$i" -lt "$n" ]; do
    examiner_fichiers "historique" "${commits[@]:i:500}"
    i=$((i + 500))
  done
  # git log réencode noms et messages dans l'i18n.logOutputEncoding de l'appelant : en ISO-8859-1, un nom accentué
  # n'était plus celui de la liste, en UTF-8. Toujours en UTF-8 ici.
  chercher "messages de commit" git -c i18n.logOutputEncoding=UTF-8 log --all --format='%B'
  examiner_texte "messages de commit" "$TROUVE"
  # Une adresse par ligne, seule : permise si la ligne entière l'est. Sans aucun commit, git log --all ne rend rien :
  # sa ligne vide n'est pas un refus.
  chercher "auteurs de commit" git -c i18n.logOutputEncoding=UTF-8 log --all --format='%ae%n%ce' &&
    chercher "auteurs de commit permis" dans "$TROUVE" grep -v -E -e "^$COURRIEL_PERMIS\$" -e '^$' &&
    refus "auteurs de commit (adresse publique)" "$(dans "$TROUVE" sort -u)"
  # Leurs noms, et la partie locale de leurs adresses (%al, %cl : avant le « @ »), se jugent comme le texte.
  chercher "identités de commit" git -c i18n.logOutputEncoding=UTF-8 log --all --format='%an%n%al%n%cn%n%cl'
  examiner_texte "identités de commit" "$TROUVE"
  # Les noms des branches et des étiquettes partent aussi avec un envoi.
  chercher "noms de référence" git for-each-ref --format='%(refname)'
  examiner_texte "noms de référence" "$TROUVE"
  examiner_etiquettes
  return 0
}

# Chaque étiquette annotée que git rev-list --all --objects atteint : posée sur un commit ou sur une autre étiquette
# (imbriquée), rangée sous refs/tags ou ailleurs. Un envoi (--tags, --mirror, ou l'étiquette qui la vise) publie son
# nom, son message, le nom et l'adresse de qui l'a posée ; for-each-ref ne lisait que l'étiquette qu'une référence de
# refs/tags vise. Elle se lit telle qu'elle est écrite (git cat-file), sans sa signature : du base64, où un mot court
# se trouverait par hasard. Comme pour git, la signature commence à la dernière ligne de SIGNATURE.
examiner_etiquettes() {
  local sha ligne qui adresse noms="" messages="" identites=""
  chercher "objets atteints" git rev-list --all --objects --no-object-names
  [ -n "$TROUVE" ] || return 0 # aucun objet : ni commit ni étiquette
  chercher "types des objets" dans "$TROUVE" git cat-file --batch-check='%(objecttype) %(objectname)'
  chercher "étiquettes annotées" dans "$TROUVE" sed -n 's/^tag //p'
  for sha in $TROUVE; do
    chercher "étiquette $sha" git cat-file tag "$sha"
    qui=""
    # L'en-tête finit à la première ligne vide : le nom de l'étiquette, puis qui l'a posée (« Nom <adresse> date »).
    while IFS= read -r ligne && [ -n "$ligne" ]; do
      case "$ligne" in
        "tag "*) noms="$noms${ligne#tag }"$'\n' ;;
        "tagger "*) qui="${ligne#tagger }" ;;
      esac
    done <<< "$TROUVE"
    # shellcheck disable=SC2016 # $0 est le champ d'awk, pas une variable du shell
    chercher "message de l'étiquette $sha" dans "$TROUVE" awk -v signature="$SIGNATURE" '
      corps { ligne[++n] = $0; if ($0 ~ signature) fin = n }
      !corps && $0 == "" { corps = 1 }
      END { if (!fin) fin = n + 1; for (i = 1; i < fin; i++) print ligne[i] }'
    messages="$messages$TROUVE"$'\n'
    # Comme pour git var, git ôte < > d'un nom : le premier « < » ouvre l'adresse. Sans ligne « tagger », il n'y a
    # pas d'identité à juger.
    if [ -n "$qui" ]; then
      adresse="${qui#* <}"
      adresse="${adresse%%>*}"
      [[ "$adresse" =~ $ADRESSE_PERMISE ]] || refus "auteurs d'étiquette (adresse publique)" "$adresse"
      identites="$identites${qui%% <*}"$'\n'"${adresse%%@*}"$'\n'
    fi
  done
  examiner_texte "noms d'étiquette" "$noms"
  examiner_texte "messages d'étiquette" "$messages"
  examiner_texte "identités d'étiquette" "$identites"
}

# Le message que git enregistrera, depuis le fichier que reçoit le crochet commit-msg. Git n'en ôte les lignes de
# commentaire qu'avec le nettoyage strip, qui est celui par défaut quand un éditeur s'ouvre (sinon git exporte
# GIT_EDITOR=: au crochet), ou coupe à la ligne des ciseaux avec scissors et un éditeur ; sinon (-m, -F, verbatim,
# whitespace), il garde tout. Le caractère de commentaire, git stripspace le lit comme git commit ; avec « auto », git
# le choisit sans le dire au crochet, et autrement selon sa version : le crochet garde alors tout.
message_enregistre() { # $1 fichier ; le message va dans TROUVE
  local message nettoyage
  # -a : un octet nul ferait rendre « Binary file … matches » au lieu du message.
  chercher "message de commit" grep -a '' "$1"
  message="$TROUVE"
  chercher "réglage commit.cleanup" git config --get commit.cleanup
  nettoyage="$TROUVE"
  if [ "${GIT_EDITOR-}" = : ]; then
    [ "$nettoyage" = scissors ] && nettoyage="whitespace"
  elif [ -z "$nettoyage" ] || [ "$nettoyage" = default ]; then
    nettoyage="strip"
  fi
  if [ "$nettoyage" = strip ] || [ "$nettoyage" = scissors ]; then
    # La dernière valeur lue l'emporte, comme dans git.
    chercher "réglage core.commentChar" git config --get-regexp '^core\.comment(char|string)$'
    TROUVE="$(dans "$TROUVE" tail -n 1)"
    case "${TROUVE#* }" in [Aa][Uu][Tt][Oo]) nettoyage="auto" ;; esac
  fi
  case "$nettoyage" in
    strip) chercher "message sans ses commentaires" dans "$message" git stripspace --strip-comments ;;
    scissors)
      chercher "caractère de commentaire" dans x git stripspace --comment-lines
      # shellcheck disable=SC2016 # $0 est le champ d'awk, pas une variable du shell
      chercher "message avant les ciseaux" dans "$message" \
        env CISEAUX="${TROUVE% x} ------------------------ >8 ------------------------" \
        awk '$0 == ENVIRON["CISEAUX"] { exit } { print }'
      ;;
    *) TROUVE="$message" ;;
  esac
}

case "$MODE" in
  --message | --commit-msg)
    if [ ! -f "${2:-}" ] || [ ! -r "${2:-}" ]; then
      arret "$MODE attend un fichier lisible (${2:-aucun})."
    fi
    if [ "$MODE" = --commit-msg ]; then
      message_enregistre "$2"
    else
      # À la main : toutes les lignes, comme git les garde d'un message donné par -m ou -F. -a : un octet nul ferait
      # rendre « Binary file … matches » au lieu du message.
      chercher "message de commit" grep -a '' "$2"
    fi
    examiner_texte "message de commit" "$TROUVE"
    ;;
  --historique)
    examiner_fichiers "fichiers" --cached
    examiner_historique
    ;;
  "")
    examiner_fichiers "fichiers" --cached
    # Toute l'adresse, du premier au dernier caractère : « *@users.noreply.github.com » laissait passer une adresse
    # publique placée devant.
    [[ "$(git config user.email)" =~ $NOREPLY_GITHUB ]] ||
      refus "user.email" "Dépôt public : git config user.email doit être une adresse noreply de GitHub."
    examiner_identite GIT_AUTHOR_IDENT auteur
    examiner_identite GIT_COMMITTER_IDENT committer
    ;;
  *)
    echo "Option inconnue : $MODE" >&2
    exit 2
    ;;
esac
[ "$echec" = 0 ] && echo "garde-public : rien de personnel."
exit "$echec"
