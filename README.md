# Tour en direct

La page de la tour : le tableau d'une salle de contrôle. On y voit combien d'ouvriers Claude tournent, ce qui attend une
décision, les tâches à faire soi-même et ce qui est fini. Elle se publie comme un artefact claude.ai avec une base de
données.

Ce dépôt reçoit une nouvelle version **à chaque publication** de l'artefact : l'historique des commits donne donc
chaque version de la page, et n'importe quel ordinateur peut la reprendre avec `git pull`.

## Ce qu'il contient

- `index.html` : la page telle qu'elle a été publiée, rien d'autre. Aucune donnée : l'état, les questions et les tâches
  vivent dans la base de l'artefact, jamais ici.
- `outils/garde-public.sh` : le dépôt est PUBLIC. Avant chaque commit, la garde refuse un chemin de compte, une adresse
  courriel (seule une adresse noreply de GitHub ou d'Anthropic passe, et tout entière), une adresse IP privée et les
  mots d'une liste locale (noms de personnes et de clients), gardée hors du dépôt
  dans `~/.config/tour-en-direct/mots-interdits.txt`, en texte UTF-8. Sans cette liste (absente, vide, illisible ou
  binaire), elle refuse tout. La casse ne compte pas, les accents oui : la liste porte chaque graphie d'un nom, avec et
  sans accents. Elle ne tourne que sur un ordinateur dont les crochets sont armés : aucune CI ne la relance sur GitHub.
  Avant un envoi, `bash outils/garde-public.sh --historique` relit à la main les fichiers indexés, puis chaque commit
  que `git rev-list --all` atteint (branches, étiquettes, branches distantes, notes, stash) : le contenu de chacun de
  ses fichiers, son message, les adresses de son auteur et de son committer. Il relit aussi le message et l'adresse
  de chaque étiquette annotée, et le nom de chaque branche et de chaque étiquette. Il ne relit pas les noms de
  fichiers, les noms d'auteurs, ni un fichier ou un arbre qu'une étiquette viserait sans passer par un commit.
  Contournements connus. La garde exclut le chemin `outils/garde-public.sh` de ses recherches de chemins de compte,
  d'adresses IP ou MAC et d'adresses courriel, dans l'index comme dans chaque commit de l'historique ; ce qui est écrit
  à ce chemin n'est jugé que sur les mots de la liste. Une adresse noreply permise, quand elle est celle d'un auteur,
  d'un committer, d'une étiquette ou de `user.email`, n'est pas comparée aux mots de la liste : un nom placé avant son
  « @ » passe (dans un fichier ou un message, il est refusé).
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
