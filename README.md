# Squamifer Update

Gestionnaire natif de mises à jour d’applications pour **macOS 27 sur Apple Silicon**, développé à partir de [Latest de Max Langer](https://github.com/mangerlahn/Latest). La base exacte est `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`. Le dépôt conserve l’historique et le remote `upstream`.

Copyright © 2026 Squamifer — squamifer.fr. Logiciel modifié distribué sous **GNU GPL v3** ; copyrights originaux et licences tierces conservés. Voir [LEGAL](docs/LEGAL.md) et [LICENSE](LICENSE.md).

## Fonctionnalités implémentées

- Scan local des bundles, lecture fraîche des versions et distinction entre application à jour, non vérifiée et en erreur.
- Providers et capacités explicites : installation intégrée, action externe, vérification seule ou absence de support. « Tout mettre à jour » et la sélection ne lancent que les opérations intégrées éligibles.
- Sparkle 2.9.6 : mécanisme officiel, contrôle de l’identité/version/éditeur, progression et validation après installation. Les cas non éligibles ouvrent explicitement l’application concernée.
- Homebrew : installation via `Process` uniquement pour les casks réellement gérés localement dont le bundle, le reçu, le chemin, la version, la signature et les artefacts satisfont la politique restrictive. Association de catalogue seule = vérification uniquement.
- Mac App Store : recherche contrôlée ; une application obsolète propose « Mettre à jour », avec « dans Mac App Store » en dessous, et ouvre sa fiche officielle pour une mise à jour manuelle. Le helper historique est réduit à un statut en lecture seule, désactivé et non enregistré ; aucune installation via les frameworks privés Apple.
- Interface à deux colonnes : liste avec recherche et filtres à gauche, détails et nouveautés à droite. Contrôles Liquid Glass natifs, actualisation par tirage sous macOS 27 ; historique et réglages dans leurs fenêtres, applications ignorées accessibles au menu. Multisélection, clavier et libellés d’accessibilité conservés.
- Notes de version en texte inerte, diagnostics locaux expurgés, Unified Logging, icône originale reproductible et workflow Codex Run.

## Construire et lancer

Xcode 27, le SDK macOS 27 et le compilateur Swift 6.4 sont utilisés. Le moteur existant conserve pour le moment son mode de langage Swift 5 ; aucune migration globale vers la concurrence stricte Swift 6 n’est revendiquée.

```sh
./script/build_and_run.sh --verify
./script/build_and_run.sh --test
./script/build_and_run.sh --telemetry
```

Le même script alimente l’action Run de Codex. Il détecte une identité Apple Development locale et utilise sa véritable équipe ; à défaut, le build Debug est ad hoc. Il ne demande aucun provisioning distant. Les produits sont placés dans `~/Library/Caches/fr.squamifer.Update`, les logs/résultats dans `.build` et la configuration locale ignorée par Git dans `.local`.

## Validation et limites

**131 tests passent, sans échec ni test ignoré.** La validation de la refonte macOS 27 est détaillée dans [MACOS27](docs/MACOS27.md). Le précédent jalon du 11 septembre comptait 120 tests et un paquet Release Universal 2 signé localement, monté et vérifié ; ce paquet 0.1.0 ne contient pas la refonte. Le nouveau paquet **0.2.0 Apple Silicon** a également été archivé, signé et monté pour vérification ; son chemin et son empreinte figurent dans [VALIDATION](docs/VALIDATION.md#final-macos-27-apple-silicon-package--2026-09-15). [VALIDATION](docs/VALIDATION.md) conserve les résultats exacts et distingue automatisation, inspection de l’interface et validation humaine.

Les essais d’installation emploient des fixtures temporaires et un faux exécutable Homebrew. Aucun test n’a mis à jour une vraie application du Mac ; Homebrew n’y était pas installé. Un essai d’installation réel sur une application de test, l’écoute VoiceOver, les essais prolongés/sommeil et le contrôle sur un second Mac restent à réaliser.

Le provider de téléchargement direct reste **désactivé** : les politiques de métadonnées, intégrité, signature et notarisation sont présentes et testées, mais il n’existe pas d’extracteur ni de remplacement générique. Les notes nécessitant JavaScript ou une mise en page HTML riche ne sont pas rendues.

L’auto-update de Squamifer reste désactivé. Son futur contrôleur exige une configuration explicite avec un domaine Squamifer et une nouvelle clé publique ; aucun feed ni aucune clé de Latest ne sont utilisés pour mettre à jour le fork.

## Paquets locaux et future distribution

```sh
./script/release.sh --check
./script/release.sh --local 0.2.0 1
```

Le DMG **Development** inclut l’application, ses notices et les sources exactes du fork et de Sparkle. Il est signé Apple Development et **n’est pas notarisé**. Le parcours Developer ID → notarisation → stapling app/DMG est préparé dans [RELEASE](docs/RELEASE.md) ; il reste à exécuter avec une identité Developer ID et un profil Apple expressément autorisé. Rien n’a été publié, poussé ou soumis à Apple.

Documentation : [BASELINE](docs/BASELINE.md), [AUDIT](docs/AUDIT.md), [ARCHITECTURE](docs/ARCHITECTURE.md), [HOMEBREW](docs/HOMEBREW.md), [SECURITY](docs/SECURITY.md), [DESIGN](docs/DESIGN.md), [ROADMAP](docs/ROADMAP.md).
