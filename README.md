# Squamifer Update

Gestionnaire natif de mises à jour d’applications pour **macOS 26**, développé à partir de [Latest de Max Langer](https://github.com/mangerlahn/Latest). La base exacte est `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`. Le dépôt conserve l’historique et le remote `upstream`.

Copyright © 2026 Squamifer — squamifer.fr. Logiciel modifié distribué sous **GNU GPL v3** ; copyrights originaux et licences tierces conservés. Voir [LEGAL](docs/LEGAL.md) et [LICENSE](LICENSE.md).

## Fonctionnalités implémentées

- Scan local des bundles, lecture fraîche des versions et distinction entre application à jour, non vérifiée et en erreur.
- Providers et capacités explicites : installation intégrée, action externe, vérification seule ou absence de support. « Tout mettre à jour » et la sélection ne lancent que les opérations intégrées éligibles.
- Sparkle 2.9.6 : mécanisme officiel, contrôle de l’identité/version/éditeur, progression et validation après installation. Les cas non éligibles ouvrent explicitement l’application concernée.
- Homebrew : installation via `Process` uniquement pour les casks réellement gérés localement dont le bundle, le reçu, le chemin, la version, la signature et les artefacts satisfont la politique restrictive. Association de catalogue seule = vérification uniquement.
- Mac App Store : recherche contrôlée et action vers l’App Store officiel. Le helper historique est réduit à un statut en lecture seule, désactivé et non enregistré ; aucune installation via les frameworks privés Apple.
- Navigation Mises à jour / Applications / Historique / Ignorées / Réglages ; historique atomique, résultats et erreurs conservés, ignorance d’une version ou d’une application, apparence système/claire/sombre, clavier et libellés d’accessibilité.
- Notes de version en texte inerte, diagnostics locaux expurgés, Unified Logging, icône originale reproductible et workflow Codex Run.

## Construire et lancer

Xcode 26.6 et ses outils de ligne de commande sont utilisés pour la validation actuelle.

```sh
./script/build_and_run.sh --verify
./script/build_and_run.sh --test
./script/build_and_run.sh --telemetry
```

Le même script alimente l’action Run de Codex. Il détecte une identité Apple Development locale et utilise sa véritable équipe ; à défaut, le build Debug est ad hoc. Il ne demande aucun provisioning distant. Les produits sont placés dans `~/Library/Caches/fr.squamifer.Update`, les logs/résultats dans `.build` et la configuration locale ignorée par Git dans `.local`.

## Validation et limites

**120 tests passent, sans échec ni test ignoré.** Les builds Debug et Release ont été exécutés ; le paquet Release Universal 2 a été signé localement, monté et vérifié. [VALIDATION](docs/VALIDATION.md) conserve les résultats exacts et distingue automatisation, inspection de l’interface et validation humaine.

Les essais d’installation emploient des fixtures temporaires et un faux exécutable Homebrew. Aucun test n’a mis à jour une vraie application du Mac ; Homebrew n’y était pas installé. Un essai d’installation réel sur une application de test, l’écoute VoiceOver, les essais prolongés/sommeil et le contrôle sur un second Mac restent à réaliser.

Le provider de téléchargement direct reste **désactivé** : les politiques de métadonnées, intégrité, signature et notarisation sont présentes et testées, mais il n’existe pas d’extracteur ni de remplacement générique. Les notes nécessitant JavaScript ou une mise en page HTML riche ne sont pas rendues.

L’auto-update de Squamifer reste désactivé. Son futur contrôleur exige une configuration explicite avec un domaine Squamifer et une nouvelle clé publique ; aucun feed ni aucune clé de Latest ne sont utilisés pour mettre à jour le fork.

## Paquets locaux et future distribution

```sh
./script/release.sh --check
./script/release.sh --local 0.1.0 1
```

Le DMG **Development** inclut l’application, ses notices et les sources exactes du fork et de Sparkle. Il est signé Apple Development et **n’est pas notarisé**. Le parcours Developer ID → notarisation → stapling app/DMG est préparé dans [RELEASE](docs/RELEASE.md) ; il reste à exécuter avec une identité Developer ID et un profil Apple expressément autorisé. Rien n’a été publié, poussé ou soumis à Apple.

Documentation : [BASELINE](docs/BASELINE.md), [AUDIT](docs/AUDIT.md), [ARCHITECTURE](docs/ARCHITECTURE.md), [HOMEBREW](docs/HOMEBREW.md), [SECURITY](docs/SECURITY.md), [DESIGN](docs/DESIGN.md), [ROADMAP](docs/ROADMAP.md).
