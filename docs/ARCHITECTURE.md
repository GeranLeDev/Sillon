# Architecture

Sillon est une appli SwiftUI (iOS 18+) sans dépendance externe. Le projet Xcode est généré par XcodeGen à partir de `project.yml` : on modifie `project.yml`, jamais le `.pbxproj` à la main, puis on relance `xcodegen generate`.

## Arborescence

```
Sillon/
├── App/SillonApp.swift        point d'entrée, routeur (onglets + navigation)
├── Models/Models.swift        Track, Album, Artist, Playlist, RepeatMode, chemins
├── Services/
│   ├── Library.swift          scan des fichiers, tags, pochettes, favoris, playlists
│   ├── Player.swift           AVPlayer, file d'attente, écran verrouillé, reprise
│   └── ArtworkStore.swift     cache mémoire des pochettes et de leur couleur moyenne
├── Views/
│   ├── RootView.swift         onglets, barre d'onglets, mini-lecteur, routes
│   ├── HomeView.swift         accueil et écran « bibliothèque vide »
│   ├── SearchView.swift       recherche et tuiles de navigation
│   ├── LibraryView.swift      bibliothèque filtrable
│   ├── DetailViews.swift      pages album, artiste, playlist, likés, tous les titres
│   ├── PlayerViews.swift      mini-lecteur, lecteur plein écran, file d'attente
│   ├── Components.swift       lignes de titre, menus, cartes, en-têtes
│   └── Theme.swift            couleurs, pochettes, boutons, égaliseur animé
└── Resources/                 Info.plist, icône, couleur d'accent
maestro/parcours.yaml          test de bout en bout
```

## Flux de données

Trois objets `@Observable` sont créés dans `SillonApp` et injectés via `.environment(...)` :

| Objet | Rôle |
|---|---|
| `Library` | source de vérité des titres, albums, artistes, favoris, playlists et écoutes récentes |
| `Player` | file d'attente et état de lecture ; garde une référence faible à `Library` |
| `Router` | onglet actif, pile de navigation par onglet, affichage du lecteur plein écran |

```mermaid
flowchart LR
  Finder[Finder / app Fichiers] --> Docs[(Documents)]
  Docs --> Library
  Library --> Views
  Views --> Player
  Player --> AVPlayer
  Player --> NowPlaying[Écran verrouillé]
  Library --> Disk[(Application Support)]
  Player --> Defaults[(UserDefaults)]
```

## Bibliothèque

- Les fichiers arrivent dans le dossier **Documents** de l'appli (partage de fichiers Finder activé par `UIFileSharingEnabled` et `LSSupportsOpeningDocumentsInPlace`), ou par import depuis l'app Fichiers (copie dans Documents).
- `Library.scan()` parcourt Documents hors du thread principal. L'identifiant d'un titre est son chemin relatif à Documents, stable d'un lancement à l'autre.
- Chaque fichier a une signature (date de modification + image associée). Si elle n'a pas changé, l'entrée du cache est réutilisée ; sinon les tags sont relus avec `AVURLAsset`.
- Ordre de recherche de la pochette : image du même nom que le fichier, pochette intégrée, puis `cover` / `folder` / `front` / `album` dans le dossier. Les images sont réduites et copiées dans `Application Support/Sillon/Artwork`.
- Persistance, dans `Application Support/Sillon/` :
  - `library.json` : cache des métadonnées ;
  - `user.json` : favoris, playlists, écoutes récentes (sauvegardé à chaque modification).
- Fichiers de playlist : après chaque scan, les `.m3u` / `.m3u8` de Documents sont lus (`Library.playlistFiles`). `#PLAYLIST:Nom` donne le nom, `#SILLON-LIKED` fusionne les titres dans les favoris. Une playlist importée garde le chemin de son fichier (`Playlist.source`) et n'est réécrite que si la signature du fichier (date + nombre de titres trouvés, dans `user.json`) change.
- Le scan est relancé au retour au premier plan, puis `Player.prune` retire de la file les titres supprimés.

## Lecteur

- `Player` pilote un seul `AVPlayer`. Session audio `.playback` et mode d'arrière-plan `audio` pour continuer écran verrouillé.
- La file (`queue`) garde aussi l'ordre d'origine (`original`) pour pouvoir désactiver l'aléatoire. Les titres ajoutés à la main (« Ajouter à la file ») sont placés juste après le titre en cours (`manualCount`).
- `MPRemoteCommandCenter` et `MPNowPlayingInfoCenter` gèrent les commandes externes et l'affichage de l'écran verrouillé.
- La session (file, position, mode aléatoire et répétition) est enregistrée dans `UserDefaults` et restaurée au lancement, sans lecture automatique.

## Interface

- Thème sombre forcé ; couleurs et composants communs dans `Theme.swift`.
- Navigation : une `NavigationPath` par onglet, routes typées (`Route`). Toucher l'onglet actif revient à sa racine.
- Le fond du lecteur plein écran utilise la couleur moyenne de la pochette, calculée avec `CIAreaAverage` et mise en cache.
- Les éléments testés par Maestro portent des `accessibilityIdentifier` (`mini-player`, `play-collection`, `next`, `open-queue`…).
