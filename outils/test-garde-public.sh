#!/bin/bash
# test-garde-public.sh : prouve que la garde REFUSE quand la liste locale des mots interdits manque (absente, vide,
# illisible, binaire, hors UTF-8), qu'une recherche en panne l'arrête au lieu de la faire passer, et qu'elle juge
# encore les mots quand la liste est là, dans ses trois modes et quelle que soit la locale de l'appelant ; en
# --historique, dans chaque commit que git rev-list --all atteint, pas seulement l'index et HEAD ; qu'une adresse
# courriel n'est permise que si elle l'est tout entière ; que la garde n'est pas exemptée d'elle-même ; que les
# identités (noms, parties locales des adresses) se jugent comme le texte ; et que ni le réglage d'encodage de
# l'appelant, ni une étiquette imbriquée ou rangée hors de refs/tags, ni un objet remplacé (git replace) ne cachent
# un nom à --historique ; et que le crochet commit-msg relit le message tel que git l'enregistrera : un nom dans une
# ligne « # » que git garde (-m, -F, fusion, core.commentChar ou core.commentString changé ou auto, commit.cleanup)
# refuse, quelle que soit la version de git ; le modèle de l'éditeur, ou une ligne « # » que git retire, passe. Ces cas-là font de vrais commits, le crochet du dépôt armé, et prouvent ce que git
# enregistre sans lui.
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
# Le grep BSD lit GREP_OPTIONS : hérité, il changerait les recherches du test ; un seul cas le pose, exprès.
unset TOUR_MOTS_INTERDITS GREP_OPTIONS
mkdir -p "$HOME"
# Inventés pour ce test, jamais un vrai nom. META porte des métacaractères d'expression régulière, crochet non fermé.
NOM='Quidam-Fictif-Zq7'
AUTRE='Autre-Fictif-Kx4'
META='Zorba[Fictif(Q9)*+'
ACCENT='Éloïse-Fictive-Wq3'
ACCENT_MAJ='ÉLOÏSE-FICTIVE-WQ3'
PERMISE='quidam-fictif@users.noreply.github.com'
NUMEROTEE='0+quidam-fictif@users.noreply.github.com' # la forme que GitHub donne : un numéro, un +, le compte
# Bâtis à l'exécution : écrits en clair, la garde refuserait ce fichier lui-même.
PUBLIQUE="$(printf '%s@%s' quidam-fictif exemple.invalid)"
COMPTE="$(printf '/%s/quidam-fictif' Users)"
PROLONGEE="$(printf '%s@%s' quidam-fictif users.noreply.github.com.exemple.invalid)" # un domaine permis, prolongé
FICHIER_PERMIS="$(printf '%s@%s' noreply github.com.txt)" # un nom de fichier qui porte une adresse permise
NOM_NOREPLY="0+$NOM@users.noreply.github.com" # une adresse permise dont la partie locale porte un mot de la liste
# Chaque cas compte : un cas sauté (root lit un fichier en 000) ou disparu fait échouer le test.
ATTENDUS=122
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

valider() { # $1 dossier, $2 texte de la page, $3 message, $4 courriel de l'auteur (facultatif) : un commit de plus,
  printf '%s\n' "$2" > "$1/page.html" # sans crochet
  git -C "$1" add -A
  git -C "$1" -c user.email="${4:-garde-test@users.noreply.github.com}" -c core.hooksPath=/dev/null \
    -c commit.gpgsign=false commit -q --allow-empty -m "$3"
}

ajoute_puis_retire() { # $1 dossier, $2 texte d'un commit que le suivant retire : HEAD et l'index restent propres
  depot "$1" '<p>Bonjour.</p>'
  valider "$1" "$2" "ajout"
  valider "$1" '<p>Bonjour.</p>' "retrait"
}

garde_ajoute_puis_retire() { # $1 dossier, $2 ligne qu'un commit ajoute à la fin de la garde du dépôt et que le
  depot "$1" '<p>Bonjour.</p>' # suivant retire : HEAD et l'index restent propres
  printf '%s\n' "$2" >> "$1/outils/garde-public.sh"
  valider "$1" '<p>Bonjour.</p>' "ajout"
  cp "$GARDE" "$1/outils/garde-public.sh"
  valider "$1" '<p>Bonjour.</p>' "retrait"
}

autre_branche() { # $1 dossier, $2 texte de la page, $3 message, $4 courriel (facultatif) : un commit sur la branche
  depot "$1" '<p>Bonjour.</p>' # « autre » seulement, puis retour sur la branche propre (HEAD et l'index restent propres)
  git -C "$1" checkout -q -b autre
  valider "$1" "$2" "$3" "${4:-}"
  git -C "$1" checkout -q -
}

etiquette_brute() { # $1 dossier, $2 nom, $3 message, signature comprise : une étiquette sur HEAD, écrite telle quelle
  git -C "$1" update-ref "refs/tags/$2" "$(printf 'object %s\ntype commit\ntag %s\ntagger %s 1700000000 +0000\n\n%s\n' \
    "$(git -C "$1" rev-parse HEAD)" "$2" 'garde-test <garde-test@users.noreply.github.com>' "$3" | git -C "$1" mktag)"
} # (git mktag : aucune clé de signature n'est nécessaire)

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
# L'historique entier : ce que git rev-list --all atteint sans être dans l'index ni dans HEAD.
ajoute_puis_retire "$TMP/retire" "<p>Le dossier de $NOM.</p>"
ajoute_puis_retire "$TMP/retire-accent" "<p>Le dossier de $ACCENT_MAJ.</p>"
ajoute_puis_retire "$TMP/retire-compte" "<p>Voir $COMPTE/page.</p>"
ajoute_puis_retire "$TMP/retire-courriel" "<p>Écrire à $PUBLIQUE.</p>"
autre_branche "$TMP/branche" "<p>Le dossier de $NOM.</p>" "sur une autre branche"
autre_branche "$TMP/branche-message" '<p>Bonjour.</p>' "Page de $NOM"
autre_branche "$TMP/branche-auteur" '<p>Bonjour.</p>' "autre auteur" "$PUBLIQUE"
autre_branche "$TMP/etiquette" "<p>Le dossier de $NOM.</p>" "sous une étiquette seulement"
git -C "$TMP/etiquette" tag seule autre
git -C "$TMP/etiquette" branch -q -D autre
depot "$TMP/etiquette-message" '<p>Bonjour.</p>'
git -C "$TMP/etiquette-message" -c tag.gpgsign=false tag -a -m "Version de $NOM" v1
depot "$TMP/etiquette-auteur" '<p>Bonjour.</p>'
git -C "$TMP/etiquette-auteur" -c user.email="$PUBLIQUE" -c tag.gpgsign=false tag -a -m "version" v1
depot "$TMP/note" '<p>Bonjour.</p>'
git -C "$TMP/note" notes add -m "Note pour $NOM" HEAD
# Branches, étiquettes légère et annotée, note : sans aucun nom, rien ne doit refuser.
autre_branche "$TMP/propre-riche" '<p>Au revoir.</p>' "sur une autre branche"
git -C "$TMP/propre-riche" tag legere autre
git -C "$TMP/propre-riche" -c tag.gpgsign=false tag -a -m "version propre" v1
git -C "$TMP/propre-riche" notes add -m "note propre" HEAD
autre_branche "$TMP/nom-de-branche" '<p>Bonjour.</p>' "branche propre"
git -C "$TMP/nom-de-branche" branch -q -m autre "dossier-$NOM"
mkdir -p "$TMP/sans-commit/outils" # un dépôt neuf, sans aucun commit
cp "$GARDE" "$TMP/sans-commit/outils/garde-public.sh"
chmod +x "$TMP/sans-commit/outils/garde-public.sh"
git -C "$TMP/sans-commit" init -q
# Un fichier texte que .gitattributes marque binaire : dans l'index, puis ajouté et retiré de l'historique.
depot "$TMP/binaire" "<p>Le dossier de $NOM.</p>"
printf '* binary\n' > "$TMP/binaire/.gitattributes"
valider "$TMP/binaire" "<p>Le dossier de $NOM.</p>" "attributs"
depot "$TMP/binaire-retire" '<p>Bonjour.</p>'
printf '* binary\n' > "$TMP/binaire-retire/.gitattributes"
valider "$TMP/binaire-retire" "<p>Le dossier de $NOM.</p>" "ajout"
valider "$TMP/binaire-retire" '<p>Bonjour.</p>' "retrait"
# Une adresse permise doit être TOUTE l'adresse trouvée : ni un domaine permis prolongé, ni le nom d'un fichier qui
# en porte une, ni une user.email qui finit seulement comme une adresse noreply ne font passer une adresse publique.
depot "$TMP/fichier-permis" '<p>Bonjour.</p>'
printf '<p>Écrire à %s.</p>\n' "$PUBLIQUE" > "$TMP/fichier-permis/$FICHIER_PERMIS"
git -C "$TMP/fichier-permis" add -A
depot "$TMP/prolongee" "<p>Écrire à $PROLONGEE.</p>"
depot "$TMP/fichier-permis-retire" '<p>Bonjour.</p>'
printf '<p>Écrire à %s.</p>\n' "$PUBLIQUE" > "$TMP/fichier-permis-retire/$FICHIER_PERMIS"
valider "$TMP/fichier-permis-retire" '<p>Bonjour.</p>' "ajout"
rm "$TMP/fichier-permis-retire/$FICHIER_PERMIS"
valider "$TMP/fichier-permis-retire" '<p>Bonjour.</p>' "retrait"
depot "$TMP/auteur-prolonge" '<p>Bonjour.</p>'
git -C "$TMP/auteur-prolonge" -c user.email="$PROLONGEE" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
  commit -q --allow-empty -m "autre auteur"
depot "$TMP/etiquette-prolongee" '<p>Bonjour.</p>'
git -C "$TMP/etiquette-prolongee" -c user.email="$PROLONGEE" -c tag.gpgsign=false tag -a -m "version" v1
depot "$TMP/email-prolonge" '<p>Bonjour.</p>'
git -C "$TMP/email-prolonge" config user.email "$PUBLIQUE@users.noreply.github.com"
# Les adresses permises entières passent partout : fichier, message (Co-Authored-By), auteur, étiquette, user.email.
depot "$TMP/permises" "<p>Écrire à $NUMEROTEE, noreply@github.com ou noreply@anthropic.com.</p>" \
  "$(printf 'Page\n\nCo-Authored-By: Quidam Fictif <noreply@anthropic.com>')"
git -C "$TMP/permises" config user.email "$NUMEROTEE"
git -C "$TMP/permises" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q --allow-empty -m "numérotée"
git -C "$TMP/permises" -c tag.gpgsign=false tag -a -m "version" v1
# La garde n'est pas exemptée d'elle-même : ce qui est écrit à son chemin se juge comme ailleurs, dans l'index et dans
# chaque commit de l'historique (la ligne ajoutée suit son « exit », elle n'est jamais lancée).
depot "$TMP/garde-courriel" '<p>Bonjour.</p>'
printf '# Écrire à %s.\n' "$PUBLIQUE" >> "$TMP/garde-courriel/outils/garde-public.sh"
git -C "$TMP/garde-courriel" add -A
depot "$TMP/garde-compte" '<p>Bonjour.</p>'
printf '# Voir %s/page.\n' "$COMPTE" >> "$TMP/garde-compte/outils/garde-public.sh"
git -C "$TMP/garde-compte" add -A
garde_ajoute_puis_retire "$TMP/garde-courriel-retire" "# Écrire à $PUBLIQUE."
garde_ajoute_puis_retire "$TMP/garde-compte-retire" "# Voir $COMPTE/page."
# Les identités se jugent comme le texte : le nom, et la partie locale de l'adresse (avant son « @ »), de l'auteur, du
# committer et de qui pose une étiquette. Une adresse noreply permise n'y fait pas passer un mot de la liste.
depot "$TMP/id-nom-auteur" '<p>Bonjour.</p>'
git -C "$TMP/id-nom-auteur" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q --allow-empty \
  -m "autre auteur" --author="$NOM <garde-test@users.noreply.github.com>"
depot "$TMP/id-local-auteur" '<p>Bonjour.</p>'
git -C "$TMP/id-local-auteur" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q --allow-empty \
  -m "autre auteur" --author="garde-test <$NOM_NOREPLY>"
depot "$TMP/id-nom-committer" '<p>Bonjour.</p>'
GIT_COMMITTER_NAME="$NOM" git -C "$TMP/id-nom-committer" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
  commit -q --allow-empty -m "autre committer"
depot "$TMP/id-local-committer" '<p>Bonjour.</p>'
GIT_COMMITTER_EMAIL="$NOM_NOREPLY" git -C "$TMP/id-local-committer" -c core.hooksPath=/dev/null \
  -c commit.gpgsign=false commit -q --allow-empty -m "autre committer"
depot "$TMP/id-nom-etiquette" '<p>Bonjour.</p>'
git -C "$TMP/id-nom-etiquette" -c user.name="$NOM" -c tag.gpgsign=false tag -a -m "version" v1
depot "$TMP/id-local-etiquette" '<p>Bonjour.</p>'
git -C "$TMP/id-local-etiquette" -c user.email="$NOM_NOREPLY" -c tag.gpgsign=false tag -a -m "version" v1
# Au commit : ce que git var donne, user.name et user.email ou ce que --author et GIT_AUTHOR_… / GIT_COMMITTER_… y
# mettent (le crochet pre-commit les reçoit en variables).
depot "$TMP/id-user-name" '<p>Bonjour.</p>'
git -C "$TMP/id-user-name" config user.name "$NOM"
depot "$TMP/id-user-email" '<p>Bonjour.</p>'
git -C "$TMP/id-user-email" config user.email "$NOM_NOREPLY"
# Seule la partie locale d'une adresse se compare aux mots : un mot du seul domaine noreply ne refuse rien. La garde
# n'est pas indexée dans ce dépôt, parce que son texte porte ce domaine.
mkdir -p "$TMP/id-domaine/outils"
cp "$GARDE" "$TMP/id-domaine/outils/garde-public.sh"
chmod +x "$TMP/id-domaine/outils/garde-public.sh"
printf '<p>Bonjour.</p>\n' > "$TMP/id-domaine/page.html"
git -C "$TMP/id-domaine" init -q
git -C "$TMP/id-domaine" config user.name garde-test
git -C "$TMP/id-domaine" config user.email garde-test@users.noreply.github.com
git -C "$TMP/id-domaine" add page.html
git -C "$TMP/id-domaine" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q -m "page de test"
git -C "$TMP/id-domaine" -c tag.gpgsign=false tag -a -m "version" v1
# Le réglage d'encodage de l'appelant : git log réencode noms et messages dans i18n.logOutputEncoding (en ISO-8859-1,
# un nom accentué n'est plus de l'UTF-8, celui de la liste).
depot "$TMP/encodage" '<p>Bonjour.</p>'
git -C "$TMP/encodage" -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q --allow-empty \
  -m "Page de $ACCENT" --author="$ACCENT <garde-test@users.noreply.github.com>"
git -C "$TMP/encodage" config i18n.logOutputEncoding ISO-8859-1
# Chaque étiquette annotée qu'un envoi emporte : posée sur une autre étiquette (l'intérieure n'a plus de référence),
# puis rangée hors de refs/tags. Chacune porte un nom dans son message et chez qui l'a posée, et une adresse publique.
depot "$TMP/etiquette-imbriquee" '<p>Bonjour.</p>'
git -C "$TMP/etiquette-imbriquee" -c user.name="$NOM" -c user.email="$PUBLIQUE" -c tag.gpgsign=false \
  tag -a -m "Version de $NOM" "dossier-$NOM"
git -C "$TMP/etiquette-imbriquee" -c tag.gpgsign=false -c advice.nestedTag=false tag -a -m "version" v1 "dossier-$NOM"
git -C "$TMP/etiquette-imbriquee" update-ref -d "refs/tags/dossier-$NOM"
depot "$TMP/etiquette-hors-tags" '<p>Bonjour.</p>'
git -C "$TMP/etiquette-hors-tags" -c user.name="$NOM" -c user.email="$PUBLIQUE" -c tag.gpgsign=false \
  tag -a -m "Version de $NOM" v9
git -C "$TMP/etiquette-hors-tags" update-ref refs/autre/v9 refs/tags/v9
git -C "$TMP/etiquette-hors-tags" update-ref -d refs/tags/v9
# Un commit qui porte un nom, remplacé (git replace) par un commit propre : un envoi emporte le vrai.
depot "$TMP/remplace" '<p>Bonjour.</p>'
valider "$TMP/remplace" "<p>Le dossier de $NOM.</p>" "Page de $NOM"
valider "$TMP/remplace" '<p>Bonjour.</p>' "retrait"
git -C "$TMP/remplace" replace HEAD~1 "$(git -C "$TMP/remplace" commit-tree -p HEAD~2 -m "propre" 'HEAD~2^{tree}')"
# La signature d'une étiquette, du base64, ne se compare pas aux mots ; comme pour git, elle commence à la dernière
# ligne « -----BEGIN … ».
SIGNATURE='-----BEGIN PGP SIGNATURE-----'
depot "$TMP/signature" '<p>Bonjour.</p>'
etiquette_brute "$TMP/signature" v1 "$(printf 'version\n%s\n\n%s\n-----END PGP SIGNATURE-----' "$SIGNATURE" "$NOM")"
depot "$TMP/signature-double" '<p>Bonjour.</p>'
etiquette_brute "$TMP/signature-double" v1 \
  "$(printf 'version\n%s\nPage de %s\n%s\n\nAAAA\n-----END PGP SIGNATURE-----' "$SIGNATURE" "$NOM" "$SIGNATURE")"
# Le message tel que git l'enregistrera : de vrais commits et une fusion, avec le seul crochet commit-msg du dépôt
# armé. L'éditeur écrit EDITEUR_TEXTE en tête du message que git lui ouvre ; un fichier non suivi dont le nom porte le
# mot entre dans le modèle que git y met (« Untracked files »).
CROCHET_MSG="$TMP/crochet-msg"
mkdir -p "$CROCHET_MSG"
cp "$ICI/crochets/commit-msg" "$CROCHET_MSG/commit-msg"
chmod +x "$CROCHET_MSG/commit-msg"
# Il en garde une copie (vu-editeur) : le message que le crochet commit-msg recevra.
cat > "$TMP/editeur" << 'FIN'
#!/bin/bash
{ printf '%s\n' "${EDITEUR_TEXTE-}"; cat "$1"; } > "$1.neuf" && mv "$1.neuf" "$1" && cp "$1" "$TMPDIR/vu-editeur"
FIN
chmod +x "$TMP/editeur"
depot_message() { # $1 dossier, puis des réglages « clé valeur » : crochet commit-msg, éditeur, fichier non suivi
  local d="$1"
  shift
  depot "$d" '<p>Bonjour.</p>'
  git -C "$d" config core.hooksPath "$CROCHET_MSG"
  git -C "$d" config core.editor "$TMP/editeur"
  git -C "$d" config commit.gpgsign false
  while [ "$#" -ge 2 ]; do
    git -C "$d" config --add "$1" "$2"
    shift 2
  done
  printf 'x\n' > "$d/dossier-$NOM.txt"
}
depot_message "$TMP/msg-defaut"
git -C "$TMP/msg-defaut" checkout -q -b autre
git -C "$TMP/msg-defaut" commit -q --no-verify --allow-empty -m "sur autre"
git -C "$TMP/msg-defaut" checkout -q -
# Dans ces dépôts, aucun fichier ne porte le nom : seule la ligne « # » le porte, pas le modèle de l'éditeur.
# Avec « auto », git choisit le caractère : « ; » quand une ligne commence par « # ». La dernière valeur lue
# l'emporte, ici celle de core.commentString.
depot_message "$TMP/msg-point-virgule" core.commentChar ';'
depot_message "$TMP/msg-chaine-point-virgule" core.commentString ';'
depot_message "$TMP/msg-auto" core.commentChar auto
depot_message "$TMP/msg-auto-fin" core.commentChar auto
depot_message "$TMP/msg-auto-chaine" core.commentChar '#' core.commentString auto
depot_message "$TMP/msg-espaces" commit.cleanup whitespace
depot_message "$TMP/msg-fusion-editeur"
git -C "$TMP/msg-fusion-editeur" checkout -q -b autre
git -C "$TMP/msg-fusion-editeur" commit -q --no-verify --allow-empty -m "sur autre"
git -C "$TMP/msg-fusion-editeur" checkout -q -
for d in msg-point-virgule msg-chaine-point-virgule msg-auto msg-auto-fin msg-auto-chaine msg-espaces \
  msg-fusion-editeur; do
  rm "$TMP/$d/dossier-$NOM.txt"
done
depot_message "$TMP/msg-verbatim" commit.cleanup verbatim
depot_message "$TMP/msg-ciseaux" commit.cleanup scissors
depot_message "$TMP/msg-ciseaux-m" commit.cleanup scissors
depot_message "$TMP/msg-ciseaux-point-virgule" commit.cleanup scissors core.commentChar ';'
depot_message "$TMP/msg-strip" commit.cleanup strip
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
printf 'Écrire à %s\n' "$PROLONGEE" > "$TMP/msg-prolongee"
printf 'Corrige la page\n\nVoir %s ou noreply@github.com\nCo-Authored-By: Quidam Fictif <noreply@anthropic.com>\n' \
  "$NUMEROTEE" > "$TMP/msg-permises"
DIESE="$(printf 'Page\n\n# Résumé de %s' "$NOM")" # un nom dans une ligne « # »
# La même ligne, suivie d'une autre : sous « auto », git 2.50 et git 2.54 la voient et la gardent. Seule en fin de
# message, git 2.50 la garde et git 2.54 l'ôte (mesuré le 15-12 : 2.54 ne regarde pas les lignes « # » qui terminent
# le message quand il choisit le caractère).
DIESE_SUIVIE="$(printf 'Page\n\n# Résumé de %s\nSuite' "$NOM")"
printf '%s\n' "$DIESE" > "$TMP/msg-diese"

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
LISTE_DOMAINE="$TMP/liste-domaine.txt" # un mot qui n'est que dans le domaine des adresses noreply de GitHub
printf 'users.noreply.github\n' > "$LISTE_DOMAINE"
LATIN1="$TMP/liste-latin1.txt"
printf 'Fictif-Latin\351-Kz2\n%s\n' "$NOM" > "$LATIN1"
NUL="$TMP/liste-nul.txt"
printf '%s\n\000\n' "$NOM" > "$NUL"
UTF16="$TMP/liste-utf16.txt" # comme l'enregistre un éditeur en « Unicode » : BOM, puis deux octets par caractère
{
  printf '\377\376'
  printf '%s\n' "$NOM" | iconv -f UTF-8 -t UTF-16LE
} > "$UTF16"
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
# Un grep, puis un git, qui vident la liste des mots de la garde (son fichier temporaire, dans CE dossier seulement)
# avant de lancer le vrai : la liste disparaît après avoir été lue, comme sous un ménage du dossier temporaire.
VIDE_GREP="$TMP/cale-vide-grep"
VIDE_GIT="$TMP/cale-vide-git"
mkdir -p "$VIDE_GREP" "$VIDE_GIT"
# shellcheck disable=SC2016 # "$f" et "$@" sont pour le script écrit, pas pour ce printf
printf '#!/bin/bash\nfor f in %q/garde-mots.*; do [ -f "$f" ] && : > "$f"; done\nexec %q "$@"\n' \
  "$TMP" "$VRAI_GREP" > "$VIDE_GREP/grep"
# shellcheck disable=SC2016
printf '#!/bin/bash\nfor f in %q/garde-mots.*; do [ -f "$f" ] && : > "$f"; done\nexec %q "$@"\n' \
  "$TMP" "$(command -v git)" > "$VIDE_GIT/git"
chmod +x "$VIDE_GREP/grep" "$VIDE_GIT/git"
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
verifier "liste avec un octet nul (binaire) : refus" 1 "$NUL" env TOUR_MOTS_INTERDITS="$NUL" "$G_PROPRE"
verifier "liste en UTF-16 (BOM, deux octets par caractère) : refus" 1 "$UTF16" \
  env TOUR_MOTS_INTERDITS="$UTF16" "$G_PROPRE"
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

# --historique relit chaque commit que git rev-list --all atteint (branches, étiquettes, notes), même absent de
# l'index et de HEAD : un nom retiré avant d'entrer dans la liste partirait encore avec un envoi.
verifier "--historique, branches, étiquettes et note sans aucun nom : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/propre-riche/outils/garde-public.sh" --historique
verifier "--historique, un nom ajouté puis retiré avant d'entrer dans la liste : refus" 1 \
  "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/retire/outils/garde-public.sh" --historique
verifier "--historique, un nom sur une autre branche seulement : refus" 1 "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/branche/outils/garde-public.sh" --historique
verifier "--historique, un nom dans un commit qu'une étiquette seule atteint : refus" 1 \
  "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette/outils/garde-public.sh" --historique
verifier "--historique, un nom dans une note git : refus" 1 "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/note/outils/garde-public.sh" --historique
verifier "--historique, appelant sans locale, majuscules accentuées retirées : refus" 1 \
  "historique : mot de la liste locale" \
  env LC_ALL=C TOUR_MOTS_INTERDITS="$LISTE_ACCENT" "$TMP/retire-accent/outils/garde-public.sh" --historique
verifier "--historique, un chemin de compte ajouté puis retiré : refus" 1 "historique : chemin de compte" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/retire-compte/outils/garde-public.sh" --historique
verifier "--historique, une adresse courriel publique ajoutée puis retirée : refus" 1 "historique : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/retire-courriel/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le message d'un commit d'une autre branche : refus" 1 \
  "messages de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/branche-message/outils/garde-public.sh" --historique
verifier "--historique, un auteur à adresse publique sur une autre branche : refus" 1 "auteurs de commit" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/branche-auteur/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le message d'une étiquette annotée : refus" 1 \
  "messages d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-message/outils/garde-public.sh" --historique
verifier "--historique, une étiquette posée par une adresse publique : refus" 1 "auteurs d'étiquette" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-auteur/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le nom d'une branche : refus" 1 "noms de référence : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/nom-de-branche/outils/garde-public.sh" --historique
verifier "--historique, dépôt sans aucun commit : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/sans-commit/outils/garde-public.sh" --historique

# Un fichier texte que .gitattributes marque binaire se lit quand même : -I le sautait.
verifier "un nom dans un fichier marqué binaire (.gitattributes) : refus" 1 "fichiers : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/binaire/outils/garde-public.sh"
verifier "--historique, un nom retiré d'un fichier marqué binaire : refus" 1 "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/binaire-retire/outils/garde-public.sh" --historique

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
verifier "--message, liste des mots vidée en cours de route : arrêt (code 2)" 2 "vidée" \
  env PATH="$VIDE_GREP:$PATH" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-sale"
verifier "fichiers, liste des mots vidée en cours de route : arrêt (code 2)" 2 "vidée" \
  env PATH="$VIDE_GIT:$PATH" TOUR_MOTS_INTERDITS="$LISTE" "$G_SALE"
# Le grep BSD lit GREP_OPTIONS : -x hérité ne trouverait un nom que seul sur sa ligne.
verifier "--message, GREP_OPTIONS=-x hérité de l'appelant, un nom : refus" 1 \
  "message de commit : mot de la liste locale" \
  env GREP_OPTIONS=-x TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-sale"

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

# Une adresse permise est toute l'adresse trouvée, jamais une partie : chaque filtre des adresses permises.
verifier "adresse publique dans un fichier dont le nom porte une adresse permise : refus" 1 "fichiers : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/fichier-permis/outils/garde-public.sh"
verifier "adresse au domaine noreply de GitHub prolongé, dans un fichier : refus" 1 "fichiers : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/prolongee/outils/garde-public.sh"
verifier "--historique, fichier au nom d'adresse permise, ajouté puis retiré : refus" 1 "historique : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/fichier-permis-retire/outils/garde-public.sh" --historique
verifier "--message, adresse au domaine noreply de GitHub prolongé : refus" 1 "message de commit : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-prolongee"
verifier "--historique, un auteur au domaine noreply de GitHub prolongé : refus" 1 "auteurs de commit" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/auteur-prolonge/outils/garde-public.sh" --historique
verifier "--historique, une étiquette posée au domaine noreply de GitHub prolongé : refus" 1 "auteurs d'étiquette" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-prolongee/outils/garde-public.sh" --historique
verifier "user.email qui finit en noreply de GitHub sans l'être tout entière : refus" 1 "REFUS (user.email)" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/email-prolonge/outils/garde-public.sh"
verifier "--message, adresses permises entières (noreply numérotée, GitHub, Anthropic) : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-permises"
verifier "adresses permises entières, user.email numérotée : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/permises/outils/garde-public.sh"
verifier "--historique, adresses permises entières (fichier, message, auteur, étiquette) : passe" 0 \
  "rien de personnel" env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/permises/outils/garde-public.sh" --historique

# La garde n'est pas exemptée d'elle-même : chemins et adresses écrits à son chemin sont refusés, partout.
verifier "adresse publique écrite dans outils/garde-public.sh : refus" 1 "fichiers : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/garde-courriel/outils/garde-public.sh"
verifier "chemin de compte écrit dans outils/garde-public.sh : refus" 1 "fichiers : chemin de compte" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/garde-compte/outils/garde-public.sh"
verifier "--historique, adresse publique ajoutée puis retirée de outils/garde-public.sh : refus" 1 \
  "historique : adresse courriel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/garde-courriel-retire/outils/garde-public.sh" --historique
verifier "--historique, chemin de compte ajouté puis retiré de outils/garde-public.sh : refus" 1 \
  "historique : chemin de compte" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/garde-compte-retire/outils/garde-public.sh" --historique

# Les identités se jugent comme le texte, en --historique : nom et partie locale de l'adresse de l'auteur, du
# committer et de qui pose une étiquette.
verifier "--historique, un mot dans le nom d'un auteur : refus" 1 "identités de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-nom-auteur/outils/garde-public.sh" --historique
verifier "--historique, un mot dans la partie locale noreply d'un auteur : refus" 1 \
  "identités de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-local-auteur/outils/garde-public.sh" --historique
verifier "--historique, un mot dans le nom d'un committer : refus" 1 "identités de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-nom-committer/outils/garde-public.sh" --historique
verifier "--historique, un mot dans la partie locale noreply d'un committer : refus" 1 \
  "identités de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-local-committer/outils/garde-public.sh" --historique
verifier "--historique, un mot dans le nom de qui pose une étiquette : refus" 1 \
  "identités d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-nom-etiquette/outils/garde-public.sh" --historique
verifier "--historique, un mot dans la partie locale noreply de qui pose une étiquette : refus" 1 \
  "identités d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-local-etiquette/outils/garde-public.sh" --historique

# Et au commit : l'auteur et le committer que git var donne (user.name, user.email, --author, GIT_AUTHOR_…,
# GIT_COMMITTER_…), dont l'adresse doit aussi être une adresse noreply de GitHub.
verifier "user.name porte un mot : refus" 1 "auteur du commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-user-name/outils/garde-public.sh"
verifier "user.email noreply dont la partie locale porte un mot : refus" 1 "auteur du commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/id-user-email/outils/garde-public.sh"
verifier "GIT_AUTHOR_NAME (comme --author) porte un mot : refus" 1 "auteur du commit : mot de la liste locale" \
  env GIT_AUTHOR_NAME="$NOM" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"
verifier "GIT_COMMITTER_EMAIL noreply dont la partie locale porte un mot : refus" 1 \
  "committer du commit : mot de la liste locale" \
  env GIT_COMMITTER_EMAIL="$NOM_NOREPLY" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"
verifier "GIT_AUTHOR_EMAIL (comme --author) à adresse publique : refus" 1 "auteur du commit (adresse publique)" \
  env GIT_AUTHOR_EMAIL="$PUBLIQUE" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"
verifier "GIT_COMMITTER_EMAIL à adresse publique : refus" 1 "committer du commit (adresse publique)" \
  env GIT_COMMITTER_EMAIL="$PUBLIQUE" TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE"

# Seule la partie locale se compare aux mots : un mot du seul domaine noreply ne refuse ni le commit ni l'historique.
verifier "un mot du seul domaine noreply (auteur, committer) : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE_DOMAINE" "$TMP/id-domaine/outils/garde-public.sh"
verifier "--historique, un mot du seul domaine noreply (auteur, committer, étiquette) : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE_DOMAINE" "$TMP/id-domaine/outils/garde-public.sh" --historique

# Le réglage d'encodage de l'appelant ne cache pas un nom accentué : noms et messages se lisent en UTF-8.
verifier "--historique, i18n.logOutputEncoding en ISO-8859-1, un nom accentué chez l'auteur : refus" 1 \
  "identités de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE_ACCENT" "$TMP/encodage/outils/garde-public.sh" --historique
verifier "--historique, i18n.logOutputEncoding en ISO-8859-1, un nom accentué dans un message : refus" 1 \
  "messages de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE_ACCENT" "$TMP/encodage/outils/garde-public.sh" --historique

# Chaque étiquette annotée qu'un envoi emporte se lit : posée sur une autre étiquette, ou rangée hors de refs/tags.
verifier "--historique, un nom dans le message d'une étiquette imbriquée : refus" 1 \
  "messages d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-imbriquee/outils/garde-public.sh" --historique
verifier "--historique, un nom chez qui a posé une étiquette imbriquée : refus" 1 \
  "identités d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-imbriquee/outils/garde-public.sh" --historique
verifier "--historique, une étiquette imbriquée posée par une adresse publique : refus" 1 "auteurs d'étiquette" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-imbriquee/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le nom d'une étiquette imbriquée : refus" 1 \
  "noms d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-imbriquee/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le message d'une étiquette hors de refs/tags : refus" 1 \
  "messages d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-hors-tags/outils/garde-public.sh" --historique
verifier "--historique, un nom chez qui a posé une étiquette hors de refs/tags : refus" 1 \
  "identités d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-hors-tags/outils/garde-public.sh" --historique
verifier "--historique, une étiquette hors de refs/tags posée par une adresse publique : refus" 1 \
  "auteurs d'étiquette" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/etiquette-hors-tags/outils/garde-public.sh" --historique

# Un objet remplacé (git replace) se lit tel qu'il est écrit : c'est lui qu'un envoi emporte.
verifier "--historique, un nom dans un commit remplacé par un commit propre : refus" 1 \
  "historique : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/remplace/outils/garde-public.sh" --historique
verifier "--historique, un nom dans le message d'un commit remplacé : refus" 1 \
  "messages de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/remplace/outils/garde-public.sh" --historique

# La signature d'une étiquette ne se compare pas aux mots ; ce qui précède sa dernière ligne « -----BEGIN … », si.
verifier "--historique, un nom dans la seule signature d'une étiquette : passe" 0 "rien de personnel" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/signature/outils/garde-public.sh" --historique
verifier "--historique, un nom avant la dernière ligne de signature d'une étiquette : refus" 1 \
  "messages d'étiquette : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$TMP/signature-double/outils/garde-public.sh" --historique

# Le crochet refuse ce que git aurait gardé : avec lui, le commit (ou la fusion de « autre ») est refusé ; puis, sans
# lui, git enregistre bien le nom. Code 3 quand git ne l'aurait pas gardé : le cas ne prouverait rien.
# shellcheck disable=SC2329 # appelées par verifier, à travers "$@"
refus_commit() { # $1 dépôt, $2 texte de l'éditeur, puis les options de git commit
  local d="$1" texte="$2" code
  shift 2
  env TOUR_MOTS_INTERDITS="$LISTE" EDITEUR_TEXTE="$texte" git -C "$d" commit "$@" 2>&1
  code=$?
  [ "$code" = 0 ] && return 0
  env EDITEUR_TEXTE="$texte" git -C "$d" -c core.hooksPath=/dev/null commit "$@" > /dev/null 2>&1 &&
    git -C "$d" log -1 --format=%B | grep -q -F -- "$NOM" || return 3
  return "$code"
}
# shellcheck disable=SC2329
refus_fusion() { # $1 dépôt, $2 message : git merge --no-ff de la branche « autre »
  local d="$1" code
  env TOUR_MOTS_INTERDITS="$LISTE" git -C "$d" merge --no-ff -m "$2" autre 2>&1
  code=$?
  [ "$code" = 0 ] && return 0
  if git -C "$d" rev-parse -q --verify MERGE_HEAD > /dev/null; then git -C "$d" merge --abort; fi
  git -C "$d" -c core.hooksPath=/dev/null merge --no-ff -m "$2" autre > /dev/null 2>&1 &&
    git -C "$d" log -1 --format=%B | grep -q -F -- "$NOM" || return 3
  return "$code"
}
# Et laisse passer ce que git retire : le commit passe, le message que le crochet a reçu (COMMIT_EDITMSG) portait le
# nom, et le message enregistré ne le porte plus. Code 3 sinon.
# shellcheck disable=SC2329
passe_commit() { # $1 dépôt, $2 texte de l'éditeur, puis les options de git commit
  local d="$1" texte="$2" code
  shift 2
  env TOUR_MOTS_INTERDITS="$LISTE" EDITEUR_TEXTE="$texte" git -C "$d" commit "$@" 2>&1
  code=$?
  [ "$code" = 0 ] || return "$code"
  grep -q -F -- "$NOM" "$d/.git/COMMIT_EDITMSG" || return 3
  git -C "$d" log -1 --format=%B | grep -q -F -- "$NOM" && return 3
  return 0
}
# Le crochet refuse, que git garde le nom ou non : le cas qui dépend de la version de git. Le commit n'est pas créé.
# shellcheck disable=SC2329
refus_toute_version() { # $1 dépôt, $2 texte de l'éditeur, puis les options de git commit
  local d="$1" texte="$2" avant code
  shift 2
  avant="$(git -C "$d" rev-parse HEAD)"
  env TOUR_MOTS_INTERDITS="$LISTE" EDITEUR_TEXTE="$texte" git -C "$d" commit "$@" 2>&1
  code=$?
  [ "$(git -C "$d" rev-parse HEAD)" = "$avant" ] || return 3
  return "$code"
}
# Une fusion avec éditeur : git en ôte les lignes « # » (strip). Elle passe, l'éditeur a écrit le nom dans le message
# que le crochet a reçu, et le message enregistré ne le porte plus. Code 3 sinon.
# shellcheck disable=SC2329
passe_fusion() { # $1 dépôt, $2 texte de l'éditeur
  local d="$1" code
  rm -f "$TMP/vu-editeur"
  env TOUR_MOTS_INTERDITS="$LISTE" EDITEUR_TEXTE="$2" git -C "$d" merge --no-ff -e autre 2>&1
  code=$?
  [ "$code" = 0 ] || return "$code"
  grep -q -F -- "$NOM" "$TMP/vu-editeur" || return 3
  git -C "$d" log -1 --format=%B | grep -q -F -- "$NOM" && return 3
  git -C "$d" rev-parse -q --verify HEAD^2 > /dev/null || return 3
  return 0
}
TAPE_DIESE="$(printf 'Page\n# Résumé de %s' "$NOM")" # ce que l'éditeur écrit : une ligne « # » qui porte le nom

# Le crochet commit-msg relit le message tel que git l'enregistrera. Sans éditeur (-m, -F, fusion), git garde les
# lignes « # » ; avec lui, il ôte celles qui commencent par le caractère de commentaire, sauf en verbatim, et ne coupe
# qu'aux ciseaux en scissors. À la main, --message relit toutes les lignes, comme git les garde avec -m ou -F.
verifier "--message (à la main), un nom dans une ligne « # » : refus" 1 "message de commit : mot de la liste locale" \
  env TOUR_MOTS_INTERDITS="$LISTE" "$G_PROPRE" --message "$TMP/msg-diese"
verifier "crochet, -m, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-defaut" "" --allow-empty -m "$DIESE"
verifier "crochet, -F, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-defaut" "" --allow-empty -F "$TMP/msg-diese"
verifier "crochet, git merge -m, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_fusion "$TMP/msg-defaut" "$DIESE"
verifier "crochet, éditeur, un nom dans le modèle et dans une ligne « # » tapée, que git ôte : passe" 0 \
  "rien de personnel" passe_commit "$TMP/msg-defaut" "$TAPE_DIESE" --allow-empty
verifier "crochet, core.commentChar=;, éditeur, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-point-virgule" "$TAPE_DIESE" --allow-empty
verifier "crochet, core.commentChar=;, éditeur, un nom dans une ligne « ; » tapée, que git ôte : passe" 0 \
  "rien de personnel" passe_commit "$TMP/msg-point-virgule" "$(printf 'Page\n; note pour %s' "$NOM")" --allow-empty
verifier "crochet, core.commentString=;, éditeur, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" \
  refus_commit "$TMP/msg-chaine-point-virgule" "$TAPE_DIESE" --allow-empty
verifier "crochet, core.commentChar=auto, -e -m, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" \
  refus_commit "$TMP/msg-auto" "" --allow-empty -e -m "$DIESE_SUIVIE"
verifier "crochet, core.commentString=auto en dernier, -e -m, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" \
  refus_commit "$TMP/msg-auto-chaine" "" --allow-empty -e -m "$DIESE_SUIVIE"
verifier "crochet, core.commentChar=auto, -e -m, un nom dans la ligne « # » finale (2.50 la garde) : refus" 1 \
  "message de commit : mot de la liste locale" \
  refus_toute_version "$TMP/msg-auto-fin" "" --allow-empty -e -m "$DIESE"
verifier "crochet, commit.cleanup=verbatim, éditeur, un nom dans le modèle, que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-verbatim" "Page" --allow-empty
verifier "crochet, commit.cleanup=whitespace, éditeur, un nom dans une ligne « # » que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-espaces" "$TAPE_DIESE" --allow-empty
verifier "crochet, commit.cleanup=scissors, éditeur, un nom dans une ligne « # » au-dessus des ciseaux : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-ciseaux" "$TAPE_DIESE" --allow-empty
verifier "crochet, commit.cleanup=scissors, -m, un nom sous une ligne de ciseaux, que git garde : refus" 1 \
  "message de commit : mot de la liste locale" refus_commit "$TMP/msg-ciseaux-m" "" --allow-empty -m \
  "$(printf 'Page\n\n# ------------------------ >8 ------------------------\n# Résumé de %s' "$NOM")"
verifier "crochet, git merge avec éditeur, un nom dans une ligne « # » tapée, que git ôte : passe" 0 \
  "rien de personnel" passe_fusion "$TMP/msg-fusion-editeur" "$TAPE_DIESE"
verifier "crochet, commit.cleanup=scissors, éditeur, un nom dans le modèle sous les ciseaux : passe" 0 \
  "rien de personnel" passe_commit "$TMP/msg-ciseaux" "Page" --allow-empty
verifier "crochet, commit.cleanup=scissors et core.commentChar=;, un nom sous les ciseaux « ; » : passe" 0 \
  "rien de personnel" passe_commit "$TMP/msg-ciseaux-point-virgule" "Page" --allow-empty
verifier "crochet, commit.cleanup=strip, -m, un nom dans une ligne « # » que git ôte : passe" 0 \
  "rien de personnel" passe_commit "$TMP/msg-strip" "" --allow-empty -m "$DIESE"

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
