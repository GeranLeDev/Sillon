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

## Ajouter de la musique depuis le Mac

Finder → ton iPhone → onglet **Fichiers** → glisse tes fichiers sur **Sillon**.

- `chanson.mp3` + `chanson.jpg` (même nom) → la pochette est associée.
- Sinon la pochette intégrée au mp3 est utilisée, ou `cover.jpg` dans un dossier d'album.
- Titre, artiste, album et numéro de piste sont lus dans les tags du fichier.
- Les sous-dossiers marchent. Rouvre l'appli (ou tire pour rafraîchir) pour voir les nouveautés.

Aussi possible : bouton **+ → Importer des fichiers** dans Bibliothèque (depuis l'app Fichiers / iCloud Drive).

## Tests

Le parcours de bout en bout est décrit dans `maestro/parcours.yaml` (accueil, album, lecteur, file d'attente, bibliothèque, recherche).

```sh
xcodebuild -project Sillon.xcodeproj -scheme Sillon -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Sillon.app
# copier quelques mp3 dans le dossier Documents de l'appli (xcrun simctl get_app_container booted dev.geranle.sillon data)
JAVA_HOME=/opt/homebrew/opt/openjdk@17 maestro test maestro/parcours.yaml
```

Les captures sont écrites dans `maestro/shots/` (ignoré par git). Le parcours attend un album « Littoral » contenant un titre « Houle ».

## Documentation

- [Architecture](docs/ARCHITECTURE.md) : organisation du code et flux de données.
- [Contribuer](docs/CONTRIBUTING.md) : branches, commits et vérification.
- [Historique des versions](CHANGELOG.md).
