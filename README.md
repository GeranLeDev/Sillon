# Sillon

Lecteur de musique iOS (SwiftUI) pour ta propre bibliothèque de mp3, look sombre façon appli de streaming.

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

`maestro test maestro/parcours.yaml` (simulateur démarré, quelques mp3 dans le dossier Documents de l'appli).
