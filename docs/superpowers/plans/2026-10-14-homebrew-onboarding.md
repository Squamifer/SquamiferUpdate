# Homebrew Onboarding Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Proposer et préparer l’installation officielle de Homebrew depuis Squamifer Update, puis activer les contrôles des applications déjà gérées et compatibles.

**Architecture:** Une politique pure valide les métadonnées de release ; un service asynchrone prépare et vérifie le paquet. Un contrôleur AppKit possède une seule tentative, affiche la bannière et la progression, puis transmet le paquet à l’installeur macOS. HomebrewProvider et UpdateCheckCoordinator conservent leurs responsabilités de mise à jour.

**Tech Stack:** Swift en mode de langage 5, AppKit, Foundation URLSession, CryptoKit SHA-256, outils système pkgutil et spctl, XCTest ; macOS 27 et Apple Silicon.

**Spec:** [Spécification validée](../specs/2026-10-14-homebrew-onboarding-design.md).

## Global Constraints

- Mises à jour des applications déjà gérées par Homebrew ; aucun catalogue de nouvelles applications ni rattachement automatique.
- Source fixe : `https://api.github.com/repos/Homebrew/brew/releases/latest` ; asset unique `Homebrew.pkg` ; version minimale `7.0.4`.
- Métadonnées limitées à 2 Mio, paquet à 256 Mio, digest SHA-256 obligatoire, transfert progressif sur disque.
- HTTPS uniquement ; au plus cinq redirections vers `github.com`, `release-assets.githubusercontent.com` ou `objects.githubusercontent.com`.
- Signature Developer ID Installer et notarisation reconnues indépendamment par pkgutil. Si Gatekeeper est actif, exiger également son acceptation normale ; s’il est désactivé ou sur Toutes les sources, autoriser le paquet vérifié sans utiliser un override comme preuve. Aucun réglage système n’est modifié (amendement utilisateur du 14 octobre).
- Aucun shell d’installation, service privilégié, mot de passe collecté, désactivation Gatekeeper ou retrait de quarantaine.
- Une tentative active ; aucune ouverture après annulation ; réussite uniquement après découverte et `brew --version` réussi.
- Masquage persistant ; accès depuis les réglages ; traductions FR/EN et navigation native à deux panneaux conservée.
- Nettoyage des tentatives abandonnées et des caches de plus de sept jours, sans supprimer un paquet remis à un installeur actif.
- Aucune mise à jour d’une application réelle pendant les tests ; conservation des mentions GPL et du canal signé existant.

## Review Focus

- Homebrew est installé par un autre processus pendant un téléchargement : sa détection annule la préparation et n’ouvre aucun paquet devenu inutile — tâche 3.
- Une ancienne réponse réseau arrive après Annuler puis une nouvelle tentative : elle ne modifie ni l’état ni l’ouverture de la nouvelle tentative — tâches 2 et 3.
- Un paquet préparé est remplacé ou devient un lien avant ouverture : la revalidation refuse l’ouverture — tâche 2.
- La fenêtre principale est recomposée autour de la bannière : sélection, détails, séparation et restauration de fenêtre restent utilisables — tâche 4.
- L’utilisateur annule l’installeur macOS ou quitte Squamifer Update pendant son utilisation : aucun faux succès ni nettoyage du paquet actif — tâches 2 et 3.

---

## Fichiers et contrats

Créer `SquamiferUpdate/Model/HomebrewSetupPolicy.swift` pour les états, les métadonnées et la détection locale ; `SquamiferUpdate/Model/HomebrewPackageService.swift` pour le réseau, le cache et la vérification ; `SquamiferUpdate/Interface/HomebrewSetupController.swift` pour le cycle de vie ; `SquamiferUpdate/Interface/HomebrewSetupViews.swift` pour la bannière, la feuille et les réglages. Créer `Tests/HomebrewSetupTests.swift` et enregistrer ces fichiers dans `SquamiferUpdate.xcodeproj/project.pbxproj`.

Les interfaces partagées sont les suivantes. Le détail des corps relève de la tâche propriétaire.

```swift
enum HomebrewAvailability: Equatable, Sendable {
    case missing
    case ready(executable: URL, version: String)
    case unusable(executable: URL, reason: String)
}
struct HomebrewPackage: Equatable, Sendable {
    let tag: String
    let url: URL
    let byteCount: Int64
    let sha256: String
}
struct PreparedHomebrewPackage: Sendable {
    let fileURL: URL
    let release: HomebrewPackage
}
protocol HomebrewAvailabilityChecking: Sendable {
    func check() async -> HomebrewAvailability
}
enum HomebrewPackageProgress: Equatable, Sendable {
    case downloading(received: Int64, total: Int64?)
    case verifying
}
protocol HomebrewPackagePreparing: Sendable {
    func prepare(progress: @escaping @Sendable (HomebrewPackageProgress) -> Void) async throws -> PreparedHomebrewPackage
    func validateForOpening(_ package: PreparedHomebrewPackage) async throws
    func discard(_ package: PreparedHomebrewPackage) async
}
```

`HomebrewSetupState` décrit `checking`, `missing`, `preparing`, `downloading(received:total:)`, `verifying`, `awaitingInstaller`, `available(executable:version:)` et `failed(message:)`. Les préférences utilisent la clé `HomebrewSuggestionHidden`, absente donc fausse par défaut. Le contrôleur expose `state`, `suggestionHidden`, `refreshAvailability() async`, `install()`, `cancel()` et `setSuggestionHidden(_:)`, plus une notification locale `didChange`.

## Préparation de l’exécution

- [x] Avant toute modification de code, lire le plan et la spécification, isoler le checkout selon superpowers:using-git-worktrees et vérifier la branche et le diff. Exécuter la suite existante avec `./script/build_and_run.sh --test` pour disposer d’une référence actuelle.

### Task 1: Détection locale et politique des releases

**Files:** créer `Model/HomebrewSetupPolicy.swift`, `Tests/HomebrewSetupTests.swift` ; modifier `Model/HomebrewProvider.swift` et `SquamiferUpdate.xcodeproj/project.pbxproj`.

**Interfaces:** produire les types et protocoles ci-dessus, `HomebrewSetupPolicy.parseRelease(_ data: Data) throws -> HomebrewPackage`, `HomebrewSetupPolicy.acceptsRedirect(_ url: URL, count: Int) -> Bool` et `HomebrewAvailabilityChecker: HomebrewAvailabilityChecking`. Le checker reçoit `discover: @Sendable () -> URL?`, `candidates: @Sendable () -> [URL]` et `runVersion: @Sendable (URL) async throws -> CommandResult`. La production réutilise HomebrewProvider.discover et CommandRunner. Extraire `HomebrewProvider.candidateExecutableURLs(path:configured:) -> [URL]` de la liste existante sans changer les règles de confiance ; le checker l’utilise aussi pour distinguer un fichier présent mais refusé d’une absence réelle, sans exécuter ce fichier refusé.

- [x] Écrire les tests de release et de découverte. Définir dans le fichier de test le helper `releaseData(tag:assetURL:digest:) -> Data`, avec les valeurs par défaut `7.0.9`, le chemin GitHub officiel correspondant et un SHA-256 hexadécimal de 64 caractères. Il construit un JSON de fixture, sans réseau. Les tests doivent exercer les limites et les refus, par exemple :

```swift
XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(tag: "7.0.3")))
XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(assetURL: "https://example.com/Homebrew.pkg")))
XCTAssertEqual(try HomebrewSetupPolicy.parseRelease(releaseData()).tag, "7.0.9")
XCTAssertFalse(HomebrewSetupPolicy.acceptsRedirect(URL(string: "http://github.com/file")!, count: 1))
XCTAssertFalse(HomebrewSetupPolicy.acceptsRedirect(URL(string: "https://release-assets.githubusercontent.com/file")!, count: 6))
```

- [x] Exécuter `./script/build_and_run.sh --test` ; constater les échecs des nouvelles assertions ou symboles avant l’implémentation.
- [x] Implémenter le parseur strict avec PublicReleaseVersion : dépôt/tag/asset exacts, tailles, digest, brouillon et préversion. Le checker n’exécute qu’un chemin découvert et validé, avec `--version`, l’environnement existant et un délai de 10 secondes. Il exige un statut zéro et une première ligne Homebrew non vide, bornée et nettoyée.
- [x] Ajouter les cas absence, sortie invalide, timeout et exécutable refusé avec des dépendances de fixture. Exécuter la suite jusqu’à réussite.
- [x] Vérifier le diff et committer `feat: detect Homebrew availability and validate installer releases`.

### Task 2: Préparer et vérifier le paquet officiel

**Files:** créer `Model/HomebrewPackageService.swift` ; compléter `Tests/HomebrewSetupTests.swift` et les références projet.

**Interfaces:** consommer HomebrewSetupPolicy ; produire `HomebrewPackageService: HomebrewPackagePreparing`. L’initialiseur permet d’injecter le répertoire de cache, une configuration URLSession de fixture et la fonction de validation système. La validation de production utilise CommandRunner, avec exécutable et arguments séparés.

- [x] Écrire les tests réseau/cache avec URLProtocol de fixture : réponse valide écrite sur disque, mauvais digest, réponse tronquée, taille dépassée, redirection refusée et annulation. Les limites sont injectables pour les petits flux de test ; les valeurs de production restent 2 Mio et 256 Mio.
- [x] Exécuter la suite et constater les refus ou comportements manquants.
- [x] Implémenter une session éphémère sans cookies ni identifiants. Borner les métadonnées pendant la lecture. Transférer le paquet par fragments dans un répertoire UUID privé, avec SHA-256 progressif, comptage réel et annulation URLSession. Émettre HomebrewPackageProgress.downloading pendant le transfert puis .verifying avant les contrôles système. Refuser les fichiers inattendus et les liens symboliques ; conserver la quarantaine normale.
- [x] Implémenter la validation système hors du thread principal : `/usr/sbin/pkgutil --check-signature` doit prouver une chaîne Apple Developer ID Installer valide et une notarisation fiable. Si Gatekeeper est actif, `/usr/sbin/spctl --assess --type install --verbose=4` doit fournir une acceptation authentique sans override. S’il est désactivé, le digest officiel et les contrôles indépendants suffisent. Refuser une politique inconnue, une signature ou une notarisation invalide. Utiliser un environnement maîtrisé ; le contrôle de digest est indépendant de ces résultats.
- [x] Implémenter `validateForOpening` en relisant l’intégrité, le type de fichier et la validation du paquet à son chemin attendu. Tester un remplacement, un lien symbolique et un échec de validation. Définir les helpers de test `replaceWithDifferentFixture(_ url: URL) throws` et `assertThrows(_ operation: () async throws -> Void) async` dans Tests/HomebrewSetupTests.swift :

```swift
let prepared = try await service.prepare(progress: { _ in })
try replaceWithDifferentFixture(prepared.fileURL)
await assertThrows { try await service.validateForOpening(prepared) }
```

- [x] Nettoyer les tentatives échouées/annulées. Au démarrage suivant, nettoyer uniquement les répertoires de cache possédés, conformes et anciens de plus de sept jours. Conserver les paquets en cours de transfert et ceux pouvant être utilisés par Installer ; si Installer est encore actif, différer leur suppression. Tester ces exclusions avec une horloge et une détection d’activité substituables.
- [x] Exécuter la suite, vérifier les logs de tests et committer `feat: prepare verified Homebrew installer packages`.

### Task 3: Contrôleur du parcours et actualisation après installation

**Files:** créer `Interface/HomebrewSetupController.swift` ; modifier `Model/HomebrewProvider.swift` ; compléter les tests et références projet.

**Interfaces:** le contrôleur est `@MainActor`. Il reçoit `checker: any HomebrewAvailabilityChecking`, `packages: any HomebrewPackagePreparing`, `defaults: UserDefaults`, `openInstaller: @MainActor (URL) async throws -> Void` et `becameAvailable: @MainActor () async -> Void`. Produire `HomebrewProvider.invalidateInventory()` pour invalider seulement son cache de 30 secondes. Fournir une instance partagée de production, démarrée explicitement hors XCTest.

- [x] Écrire les tests de cycle de vie avec un faux service dont les continuations sont explicitement contrôlées (`finishSuccessfully()` libère une préparation suspendue), et un compteur d’ouvertures : double clic, annulation, ancienne réponse, ouverture refusée, masque persistant et première transition disponible. Vérifier notamment :

```swift
controller.install()
controller.cancel()
await oldRequest.finishSuccessfully()
XCTAssertEqual(installerOpenCount, 0)
XCTAssertEqual(refreshCount, 0)
```

- [x] Exécuter les tests et constater les échecs attendus.
- [x] Implémenter une Task et un identifiant de tentative. Regrouper les contrôles de disponibilité, sans minuterie permanente. Avant tout téléchargement, revérifier l’absence. Un Homebrew devenu disponible pendant la préparation annule celle-ci et invalide les réponses tardives.
- [x] Avant le transfert à macOS, revérifier le paquet puis ouvrir explicitement `/System/Library/CoreServices/Installer.app` avec ce fichier via NSWorkspace. Après ouverture, garder `awaitingInstaller` jusqu’à détection de Homebrew fonctionnel. L’annulation macOS ou la fermeture de l’application ne produit aucun succès artificiel.
- [x] Câbler la transition disponible : invalider HomebrewProvider puis appeler UpdateCheckCoordinator.shared.run une fois. Tester que les contrôles ultérieurs d’un Homebrew déjà disponible ne relancent pas cette actualisation et que le masquage ne désactive pas la détection.
- [x] Exécuter la suite et committer `feat: coordinate Homebrew setup and inventory refresh`.

### Task 4: Bannière et parcours natif dans Squamifer Update

**Files:** créer `Interface/HomebrewSetupViews.swift` ; modifier AppDelegate.swift, MainWindowController.swift, SettingsTabViewController.swift, les ressources FR/EN, les tests et références projet.

**Interfaces:** produire `HomebrewSetupRootViewController(split: NSSplitViewController, setup: HomebrewSetupController)`, qui conserve le split existant comme enfant, `HomebrewSetupViewController(setup:)` pour la progression et `HomebrewSettingsViewController(setup:)`. Les vues observent `HomebrewSetupController.didChange` et ne possèdent aucune opération réseau.

- [x] Écrire les tests de composition et d’état : bannière absente si prêt ou masquée, masquage réversible depuis les réglages, progression réelle/indéterminée, annulation permise avant transfert uniquement, et split/liste/détail conservés après recomposition. Identifier les contrôles avec des identifiants `homebrew.*` stables.
- [x] Exécuter les tests avant les vues.
- [x] Implémenter les contrôles AppKit et les traductions, avec le texte de bannière exact de la spécification. Ajouter un onglet Homebrew aux réglages : état, action de configuration et préférence de proposition. La feuille expose erreurs, reprise et Revérifier ; elle n’affiche pas de faux pourcentage d’installation.
- [x] Recomposer la fenêtre via le root dédié. Adapter tous les accès directs `contentViewController as? NSSplitViewController` dans MainWindowController pour utiliser le split conservé, notamment les accesseurs de liste/détail et la restauration. Préserver l’autosave, la toolbar et les tailles minimales.
- [x] Relayer lancement et activation depuis AppDelegate. Éviter les effets de bord de l’instance partagée sous XCTest ; les vues de test utilisent leurs dépendances isolées.
- [x] Exécuter les tests de fenêtre à 820 × 540 et au format habituel : labels et actions visibles, colonnes/panneaux accessibles, sélection conservée et aucun cycle de layout. Exécuter toute la suite et committer `feat: add native Homebrew onboarding banner and settings`.

### Task 5: Validation réelle et compte rendu

**Files:** modifier CHANGELOG.md, docs/ROADMAP.md, docs/HOMEBREW.md et docs/SECURITY.md ; créer `docs/HOMEBREW_SETUP_VALIDATION.md`.

**Interfaces:** consommer les composants terminés et le script `./script/build_and_run.sh` existant. Aucun nouvel installateur privilégié ou pipeline de release n’est ajouté.

- [x] Exécuter `./script/build_and_run.sh --test`, puis `./script/build_and_run.sh --verify`. Si les ressources localisées ont une signature périmée, nettoyer les seuls produits Debug possédés et reconstruire ; ne pas contourner la vérification.
- [x] Contrôler l’interface réelle avec l’outil natif : absence Homebrew, bannière, masquage et réglages, préparation/progression, annulation et états d’échec. Vérifier le layout et les logs de l’application ; aucune application installée ne doit être mise à jour pour ces essais.
- [x] Télécharger le paquet officiel via le parcours fini et vérifier digest, signature et politique macOS. L’ouverture et l’installation système nécessitent un essai distinct : l’utilisateur réalise l’authentification dans Installer. Après cet essai seulement, relever la version réellement détectée et l’actualisation des capacités. En l’absence de cet essai, consigner précisément la limite sans le remplacer par une fixture.
- [x] Demander la revue finale selon la méthode d’exécution choisie. Corriger les problèmes démontrés, refaire les vérifications concernées et mettre les étapes effectivement achevées à jour.
- [x] Enregistrer les résultats, chemins de logs, limites et modifications dans le compte rendu. Vérifier `git diff --check`, les traductions avec plutil et l’état Git ; committer les preuves documentaires. Aucun tag, push ou publication dans cette phase.
