# Historique des versions

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/), versions selon [SemVer](https://semver.org/lang/fr/).

## [Non publié]

## [1.3.0] - 2026-12-06

### Ajouts

- Recherches récentes : avec le champ vide, la recherche liste les 15 derniers titres, albums, artistes et playlists ouverts depuis elle. Une croix retire un élément, un bouton efface tout.
- Tri des playlists et des titres likés (personnalisé, ajout récent, titre, artiste, album), retenu pour chaque playlist.

## [1.2.0] - 2026-12-06

### Ajouts

- Fondu enchaîné réglable de 0 à 12 s (écran Réglages, roue dentée de l'accueil) : la fin d'un titre se mêle au début du suivant.
- Radio d'un titre (menu « … » → Lancer la radio) : le titre, puis le même artiste mêlé aux titres des playlists où il apparaît, complétés par les titres likés.

## [1.1.0] - 2026-12-06

### Ajouts

- Import de playlists : Sillon lit les fichiers `.m3u` / `.m3u8` de son dossier et crée ou met à jour les playlists correspondantes (ou les Titres likés).
- Script : lignes exportées de Spotify (`Artistes ¦ Titre ¦ Album`) avec tags repris de Spotify, options `--playlist` et `--liked`.
- Script `scripts/yt-to-sillon.sh` : liste de liens ou de titres → mp3 avec tags et pochette, copiés dans Sillon (iPhone, simulateur ou dossier local).

### Outils

- `scripts/auto-renew` : réinstallation automatique de Sillon sur l'iPhone avant l'expiration de la signature gratuite, par câble ou en Wi-Fi, avec notification.

### Interface

- Minuteur de sommeil dans le menu « … » du lecteur : 5 à 60 minutes ou fin du titre, fondu sur les 8 dernières secondes, lune et temps restant sous les commandes.

- Lecteur plein écran façon Spotify : sous les commandes, cartes « Paroles », « À propos de l'artiste » et « À suivre », bouton partager.
- Paroles synchronisées : fichiers `.lrc` à côté des mp3, sinon LRCLIB (mis en cache). Carte qui suit la chanson et vue plein écran (lignes chantées en blanc, suivantes en sombre, défilement automatique, toucher une ligne pour y sauter). Proportions et couleurs mesurées sur des captures de Spotify.

- Pages d'album, de playlist et d'artiste façon Spotify : la pochette rétrécit et s'efface au défilement, puis la barre du haut prend la couleur de la pochette avec le titre et un bouton lecture.
- « Titres likés » garde sa teinte violette.
- Accueil : rangée « Vos playlists », « Vos mix » générés par artiste, albums d'au moins deux titres, artistes classés par nombre de titres.
- Bibliothèque : tri (récents, alphabétique, nombre de titres), affichage en liste ou en grille, et vue par défaut sans les singles.
- Lignes de titres aux proportions de Spotify sur iPhone : 64 pt de haut, titre en 17 pt demi-gras, artiste en 14 pt.
- Police Figtree (licence SIL OFL, fichier de licence fourni dans `Sillon/Resources/Fonts`) dans toute l'interface, au gras plus léger que la police système ; titres des lignes en 18 pt et artistes en 15 pt pour garder la largeur mesurée sur Spotify.

### Corrections

- Les pochettes remplies (image rognée) ne captent plus les touchers hors de leur cadre : la photo de l'artiste masquait le bouton de la file d'attente.

- Les tests Maestro lancent l'appli en mode silencieux (`SillonMuted`) : la lecture tourne sans son.

- Parcours Maestro fiable : `maestro/run.sh` repart d'un état connu (session effacée via cfprefsd, playlists et likes remis à zéro) et le parcours fait défiler la liste jusqu'aux titres à ajouter.

- Après un nouveau scan, le lecteur affiche les tags et la pochette à jour des titres en file d'attente.

- Scan de la bibliothèque et fin de titre compatibles avec le mode Swift 6 (plus aucun avertissement de concurrence).
- Parcours Maestro : suppression de `hideKeyboard`, qui échouait quand le simulateur utilise le clavier du Mac.

## [1.0.0] - 2026-12-05

### Ajouts

- Import de musique depuis le Finder (partage de fichiers) ou l'app Fichiers.
- Lecture des tags et des pochettes (image associée, intégrée ou de dossier), avec cache.
- Accueil, recherche, bibliothèque filtrable, pages album, artiste et playlist.
- Titres likés, playlists modifiables, écoutes récentes.
- Mini-lecteur, lecteur plein écran, file d'attente, aléatoire et répétition.
- Lecture en arrière-plan, commandes de l'écran verrouillé, reprise de la dernière session.
- Test de bout en bout Maestro.
