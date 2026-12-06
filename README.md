# Sillon

Lecteur de musique iOS (SwiftUI) pour ta propre bibliothèque de mp3, look sombre façon appli de streaming.
Tout reste sur le téléphone : pas de compte, pas de serveur, pas de connexion réseau.

## Fonctionnalités

- Bibliothèque construite automatiquement à partir des fichiers audio (mp3, m4a, aac, wav, aiff, flac, caf, alac).
- Pochettes : image du même nom, pochette intégrée au fichier ou `cover.jpg` du dossier.
- Accueil avec raccourcis, écoutes récentes et albums ; recherche par titre, artiste ou album.
- Bibliothèque filtrable : playlists, albums, artistes, titres likés, tous les titres.
- Playlists : création, renommage, réordonnancement, ajout et retrait de titres.
- Lecteur : mini-lecteur, écran plein avec couleur tirée de la pochette, file d'attente modifiable,
  lecture aléatoire, répétition (tout / un titre).
- Lecture en arrière-plan, commandes sur l'écran verrouillé et le Centre de contrôle.
- Reprise de la dernière écoute au lancement.

## Prérequis

- macOS avec Xcode 16 ou plus récent, iPhone sous iOS 18 ou plus récent.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) : `brew install xcodegen`.
- Pour les tests : [Maestro](https://maestro.mobile.dev) et un JDK 17 (`brew install openjdk@17`).

## Installer sur ton iPhone

1. `xcodegen generate` puis ouvre `Sillon.xcodeproj` dans Xcode.
2. Xcode → Réglages → Comptes : ajoute ton identifiant Apple.
3. Cible **Sillon** → *Signing & Capabilities* → choisis ton équipe (« Personal Team »).
   Si le bundle id est refusé, remplace `dev.geranle.sillon` par quelque chose d'unique.
4. Branche l'iPhone, active le **Mode développeur** (Réglages → Confidentialité et sécurité), sélectionne-le en haut d'Xcode et lance ▶︎.
5. Sur l'iPhone : Réglages → Général → VPN et gestion de l'appareil → fais confiance à ton profil.

Avec un compte Apple gratuit, l'appli doit être relancée depuis Xcode tous les 7 jours (tes musiques restent).

### Réinstallation automatique (compte Apple gratuit)

Avec un compte Apple gratuit, Sillon ne se lance plus au bout de 7 jours. Une tâche du Mac peut la réinstaller toute seule, par câble ou en Wi-Fi (Mac et iPhone sur le même réseau) :

```bash
scripts/auto-renew/install.sh "Nom de l'iPhone" IDENTIFIANT_EQUIPE   # une fois
scripts/auto-renew/install.sh --uninstall                            # pour l'arrêter
```

Toutes les 3 heures, elle regarde la date d'expiration. À partir de 2 jours avant, elle recompile la branche `develop` locale avec un profil neuf et l'installe dès que l'iPhone est joignable, puis envoie une notification. Musiques et playlists sont conservées. Le compte Apple doit rester connecté dans Xcode (Réglages → Apple Accounts). Journal : `~/Library/Logs/sillon-renew.log`.

## Ajouter de la musique depuis le Mac

Finder → ton iPhone → onglet **Fichiers** → glisse tes fichiers sur **Sillon**.

- `chanson.mp3` + `chanson.jpg` (même nom) → la pochette est associée.
- Sinon la pochette intégrée au mp3 est utilisée, ou `cover.jpg` dans un dossier d'album.
- Titre, artiste, album et numéro de piste sont lus dans les tags du fichier.
- Les sous-dossiers marchent. Rouvre l'appli (ou tire pour rafraîchir) pour voir les nouveautés.

Aussi possible : bouton **+ → Importer des fichiers** dans Bibliothèque (depuis l'app Fichiers / iCloud Drive).

## Importer une liste depuis YouTube

`scripts/yt-to-sillon.sh` lit un fichier texte et, pour chaque ligne, retrouve la vidéo sur YouTube, la télécharge en mp3 (tags + miniature recadrée en pochette carrée) puis la copie dans Sillon, une par une.

```text
# ma-liste.txt : une ligne par morceau
https://www.youtube.com/watch?v=XXXXXXXXXXX
https://www.youtube.com/playlist?list=YYYYYYYY
Artiste - Titre
```

```sh
brew install yt-dlp ffmpeg
scripts/yt-to-sillon.sh ma-liste.txt                    # mp3 dans ~/Music/Sillon, à glisser via le Finder
scripts/yt-to-sillon.sh ma-liste.txt --iphone "iPhone de user"   # copie directe sur l'iPhone
scripts/yt-to-sillon.sh ma-liste.txt --sim              # copie dans le simulateur démarré
```

- Export Spotify : une ligne `Artistes ¦ Titre ¦ Album` est cherchée sur YouTube, et le mp3 reçoit le titre, l'artiste et l'album de Spotify.
- `--playlist "Nom"` crée aussi la playlist dans Sillon. `--liked` ajoute les morceaux aux Titres likés. Le script écrit un fichier `.m3u8` (une ligne par mp3) que Sillon lit à chaque ouverture : la playlist est créée, puis mise à jour quand le fichier change ou que de nouveaux morceaux arrivent. Les modifications faites dans l'appli sont gardées tant que le fichier ne change pas.
- Un lien est utilisé tel quel. Pour une playlist, tous ses morceaux sont pris. Une autre ligne est cherchée sur YouTube (1er résultat).
- Un titre de vidéo « Artiste - Titre » donne l'artiste et le titre. Les mentions « (Official Video) », « [Lyrics] »… sont retirées.
- Les morceaux déjà téléchargés sont ignorés (`~/Music/Sillon/.archive.txt`). Les lignes en échec sont listées dans `echecs.txt`, à repasser au script.
- `--iphone` demande Sillon déjà installé depuis Xcode et l'iPhone branché (ou sur le même Wi-Fi) et déverrouillé. Le nom est celui affiché par `xcrun devicectl list devices`.
- Rouvre Sillon pour voir les nouveaux morceaux.

N'utilise ce script que pour du contenu que tu as le droit de télécharger (tes propres vidéos, musique libre de droits ou sous licence Creative Commons…). Les conditions d'utilisation de YouTube interdisent en général le téléchargement.

## Paroles synchronisées

Sous le lecteur plein écran, une carte « Paroles » suit la chanson : la ligne chantée passe en blanc, les suivantes restent sombres. Touche la carte pour les voir en plein écran, puis touche une ligne pour y sauter.

Sillon cherche les paroles dans cet ordre :

1. **Un fichier `.lrc` (ou `.txt`) du même nom que le mp3**, posé à côté de lui : `Artiste - Titre.lrc`. Rien ne sort du téléphone.
2. **[LRCLIB](https://lrclib.net)**, une base libre de paroles synchronisées. L'appli envoie l'artiste, le titre, l'album et la durée du morceau, puis garde la réponse sur le téléphone (même l'absence de paroles) pour ne pas la redemander.

Les titres absents des deux n'ont pas de carte « Paroles ».

## Tests

Le parcours de bout en bout est décrit dans `maestro/parcours.yaml` (accueil, album, lecteur, file d'attente, bibliothèque, recherche).

```sh
xcodebuild -project Sillon.xcodeproj -scheme Sillon -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Sillon.app
# copier quelques mp3 dans le dossier Documents de l'appli (xcrun simctl get_app_container booted dev.geranle.sillon data)
maestro/run.sh   # remet à zéro playlists, likes et session (garde les mp3) puis lance le parcours
```

Les captures sont écrites dans `maestro/shots/` (ignoré par git). Le parcours attend un album « Littoral » (Aube, Houle, Écume) et les titres « Orage », « Nuit blanche » et « Métro 2h ». `run.sh` enchaîne `parcours.yaml`, `minuteur.yaml`, `fondu.yaml`, `radio.yaml` puis `recherche.yaml` (minuteur de sommeil accéléré : 1 min = 1 s ; fondu enchaîné de 12 s). Passe toujours par `maestro/run.sh` : la session restaurée au lancement et les playlists des passages précédents changent sinon le comportement du parcours.

## Documentation

- [Architecture](docs/ARCHITECTURE.md) : organisation du code et flux de données.
- [Script d'import YouTube](scripts/yt-to-sillon.sh) : `--help` pour l'aide.
- [Contribuer](docs/CONTRIBUTING.md) : branches, commits et vérification.
- [Historique des versions](CHANGELOG.md).
