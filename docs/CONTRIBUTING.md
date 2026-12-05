# Contribuer

## Branches (gitflow)

| Branche | Usage |
|---|---|
| `main` | versions publiées, chacune taguée (`v1.0.0`…) |
| `develop` | intégration des fonctionnalités terminées |
| `feat/<nom>` | nouvelle fonctionnalité, partie de `develop` |
| `fix/<nom>` | correction, partie de `develop` |
| `docs/<nom>` | documentation |
| `release/<version>` | préparation d'une version, fusionnée dans `main` puis dans `develop` |

Les fusions se font sans fast-forward (`git merge --no-ff`) pour garder la trace de chaque branche.

## Commits

Messages courts en anglais, au format [Conventional Commits](https://www.conventionalcommits.org) :

```
feat: add sleep timer to the player
fix: keep queue order when shuffle is turned off
docs: describe artwork lookup order
```

Types utilisés : `feat`, `fix`, `docs`, `test`, `refactor`, `chore`. Un commit par changement significatif.

## Avant de fusionner

1. `xcodegen generate` si `project.yml` a changé.
2. Le projet compile sans avertissement nouveau.
3. Le parcours Maestro passe (`maestro test maestro/parcours.yaml`) et chaque étape modifiée est vérifiée à la main sur simulateur, captures à l'appui.
4. `CHANGELOG.md` est mis à jour.
