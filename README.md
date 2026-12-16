# Tour en direct

La page de la tour : le tableau d'une salle de contrôle. On y voit combien d'ouvriers Claude tournent, ce qui attend une
décision, les tâches à faire soi-même et ce qui est fini. Elle se publie comme un artefact claude.ai avec une base de
données.

Ce dépôt reçoit une nouvelle version **à chaque publication** de l'artefact : l'historique des commits donne donc
chaque version de la page, et n'importe quel ordinateur peut la reprendre avec `git pull`.

## Ce qu'il contient

- `index.html` : la page telle qu'elle a été publiée, rien d'autre. Aucune donnée : l'état, les questions et les tâches
  vivent dans la base de l'artefact, jamais ici.
- `outils/garde-public.sh` : le dépôt est PUBLIC. Avant chaque `git commit`, la garde refuse un chemin de compte, une
  adresse courriel (seule une adresse noreply de GitHub ou d'Anthropic passe, et tout entière), une adresse IP privée
  et les mots d'une liste locale (noms de personnes et de clients), gardée hors du dépôt
  dans `~/.config/tour-en-direct/mots-interdits.txt`, en texte UTF-8. Sans cette liste (absente, vide, illisible ou
  binaire), elle refuse tout. La casse ne compte pas, les accents oui : la liste porte chaque graphie d'un nom, avec et
  sans accents. Elle ne tourne que sur un ordinateur dont les crochets sont armés : aucune CI ne la relance sur GitHub.
  Ces crochets tournent avec `git commit` : pre-commit, puis commit-msg. `git merge`, quand il crée une fusion, ne
  lance que commit-msg : le message de la fusion est relu, ni ses fichiers ni ses identités. Cherry-pick (même avec
  `-e`), revert, rebase (sauf `reword`), am et merge en avance rapide n'en lancent aucun des deux : ni les fichiers,
  ni les identités, ni les messages des commits qu'ils font entrer ne sont relus (mesuré sans conflit).
  `--no-verify`, avec `git commit` ou `git merge`, saute les deux crochets. `git tag`, `git notes` et `git stash`
  n'en lancent aucun. Le crochet commit-msg relit le message tel que git l'enregistrera (mesuré). Sans éditeur
  (`-m`, `-F`, `git merge -m`), git en garde les lignes « # » : il les relit. Avec un éditeur, il n'ôte que les
  lignes qui commencent par `core.commentChar` (ou `core.commentString`), comme git. Il suit aussi `commit.cleanup` :
  `strip` les ôte même sans éditeur, `verbatim` et `whitespace` les gardent, `scissors`, avec un éditeur, garde les
  lignes « # » et coupe à la ligne des ciseaux. Avec `auto`, git choisit le caractère sans le dire au crochet, et
  pas de la même façon selon sa version (mesuré : une ligne « # » qui termine le message, git 2.50 la garde, git
  2.54 l'ôte) : commit-msg relit alors tout, le modèle de l'éditeur compris, où un nom de fichier peut faire
  refuser. Avec `-v`, hors `scissors` (où il coupe aux ciseaux comme git), il relit aussi le diff que git met sous
  les ciseaux : un nom qu'un commit retire d'un fichier y fait refuser. Il
  ne voit pas `--cleanup` donné sur la ligne de commande : avec un éditeur, `--cleanup=verbatim`, `whitespace` ou
  `scissors` fait garder à git des lignes de commentaire que commit-msg ôte (une ligne tapée, ou le modèle et ses
  noms de fichiers). Il ne reconnaît pas non plus un nom accentué d'un message écrit en Latin-1, que git convertit
  ensuite en UTF-8. Tout cela, seul `--historique` le relit. À la main, `bash outils/garde-public.sh --message F`
  relit toutes les lignes d'un message à donner par `-m` ou `-F`.
  Avant un envoi, `bash outils/garde-public.sh --historique` relit à la main les fichiers indexés, puis chaque commit
  que `git rev-list --all` atteint (branches, étiquettes, branches distantes, notes, stash) : le contenu de chacun de
  ses fichiers, son message, le nom et l'adresse de son auteur et de son committer. Il relit aussi chaque étiquette
  annotée que `git rev-list --all --objects` atteint, même posée sur une autre étiquette ou rangée hors de
  `refs/tags` : son nom, son message, le nom et l'adresse de qui l'a posée. Il relit enfin le nom de chaque
  référence. Il lit chaque objet tel qu'il est écrit (un `git replace` ne le cache pas), et les noms et les messages
  en UTF-8, quel que soit `i18n.logOutputEncoding`. Il ne relit pas :
  - les noms de fichiers ;
  - un fichier ou un arbre qu'une étiquette ou une référence viserait sans passer par un commit : posé par
    `git update-ref refs/autre/x <blob>` (hors de `refs/heads`, où git le refuse), il part avec `git push --mirror`
    ou avec l'envoi de cette référence (mesuré) ;
  - la signature d'une étiquette ;
  - les en-têtes d'un commit autres que l'auteur et le committer : `mergetag`, la copie d'une étiquette signée
    qu'une fusion embarque (son message, le nom et l'adresse de qui l'a posée), ou un en-tête ajouté à la main ;
  - une étiquette mal formée, écrite par `git hash-object --literally` (`git mktag` la refuse, `git fsck` la laisse
    passer : mesuré) : un en-tête ajouté après « tagger », ou une ligne `\r` à la place de la ligne vide qui ouvre
    le message, cache ce que porte cet en-tête ou tout le message ;
  - un nom accentué écrit dans un autre encodage que l'UTF-8, dans un fichier ou dans le message d'une étiquette
    (`git tag` ne le convertit pas) : lu octet par octet, il n'est plus le mot de la liste ;
  - ce qu'aucune référence n'atteint (reflog, objets perdus), qu'un envoi n'emporte pas.

  Les identités se jugent comme le texte (mots de la liste, chemins, adresses) : leur nom, et la partie locale de leur
  adresse, c'est-à-dire ce qui précède le « @ ». Le domaine d'une adresse ne se compare pas aux mots. Au commit, ce
  sont l'auteur et le committer que `git var` donne : `user.name` et `user.email`, ou ce que `--author`, `-c` ou les
  variables `GIT_AUTHOR_…` et `GIT_COMMITTER_…` y mettent ; leur adresse doit aussi être une adresse noreply de GitHub.
  En `--historique`, ce sont l'auteur et le committer de chaque commit, et qui a posé chaque étiquette annotée relue.
  La vraie liste peut donc refuser un historique qui passait (un mot de la liste dans un nom d'auteur ou de compte) :
  après un changement de la liste ou de la garde, `bash outils/garde-public.sh --historique` se relance sur la vraie
  liste, avant tout envoi.
- `outils/test-garde-public.sh` : prouve ces refus avec des mots fictifs. Le crochet pre-commit le lance dès qu'un
  fichier de `outils/` change.

## La reprendre sur un autre ordinateur

1. `git clone` ce dépôt, puis `git config core.hooksPath outils/crochets` (la garde avant chaque commit), puis mettre
   la liste des mots interdits dans `~/.config/tour-en-direct/mots-interdits.txt`, un mot par ligne. Sans elle, la
   garde refuse tout commit.
2. Publier `index.html` comme un nouvel artefact claude.ai : la page déclare elle-même sa base.
3. La page lit le document `tableau/etat` et écrit les clics dans les collections `choix`, `ordres`, `reponses`,
   `faits` et `messages`. C'est la tour de chaque ordinateur qui remplit `tableau/etat` et traite ces clics.

Les images des résultats à approuver (`img/`) ne sont pas ici : elles montrent le travail de clients avant sa sortie.
