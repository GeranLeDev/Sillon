# Historique des versions

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/), versions selon [SemVer](https://semver.org/lang/fr/).

## [Non publié]

### Corrections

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
