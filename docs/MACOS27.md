# Refonte macOS 27 — 15 septembre 2026

## Résultat

Squamifer Update 0.2.0-dev retrouve une fenêtre simple : liste à gauche, détail à droite. Le tableau de bord et sa colonne de navigation supplémentaire ont été retirés. Recherche, filtres Mises à jour / Toutes, multisélection et menu contextuel restent dans la liste ; Historique et Réglages ont leurs propres fenêtres. Ignorées et l’export de diagnostic restent accessibles au menu.

Le détail présente l’icône, le nom, la source, les versions et une seule action principale avant les nouveautés. Pour une application App Store obsolète, le bouton affiche **Mettre à jour** et la ligne suivante **dans Mac App Store**. Il demande l’action externe existante vers `macappstore://apps.apple.com/app/id<trackId>` après validation des métadonnées Apple. L’installation se fait manuellement dans l’App Store. Une application déjà à jour affiche Ouvrir ; une simple correspondance au catalogue Homebrew ne promet pas d’installation intégrée.

La liste conserve ses icônes lors des réponses synchrones du cache. Les réponses différées d’icônes, de notes et de progression ne doivent pas remplacer la sélection suivante. Les descriptions accessibles des symboles appartiennent à chaque vue, évitant leur partage accidentel entre applications.

## Adoption du système actuel

- macOS installé : **27.0 (26A428)** ; Xcode **27.0 (27A266a)** ; compilateur Apple Swift **6.4** ; SDK macOS **27.0**.
- App et helper ciblés Apple Silicon (arm64). L’archive initiale a confirmé la dépréciation de x86_64 avec la cible 27. Les captures fortes des tâches actives sont explicites pour Swift 6.4 ; les callbacks de progression et les temporisateurs restent faibles. La création du DMG utilise le nouvel outil `diskutil image create from`.
- Minimum de déploiement porté à **27.0**, sans branche de compatibilité antérieure pour cette interface.
- AppKit conservé : `NSSplitViewController`, fond de barre latérale système, barre d’outils unifiée, `NSTrackingSeparatorToolbarItem` et boutons `NSButton` de style `.glass`.
- Nouveautés publiques macOS 27 utilisées : `NSRefreshController` pour l’actualisation par tirage et `NSScrollView.isTouchScrollingEnabled`. Boucle de navigation clavier recalculée par la fenêtre.
- Le bouton personnalisé de mise à jour groupée implémente explicitement sa validation : AppKit ne valide pas automatiquement les items de toolbar portant une vue personnalisée. Il suit réellement l’éligibilité du moteur.
- Icône originale recomposée en trois masques indépendants dans le format natif `.icon` d’Icon Composer. Les reflets et la réfraction sont produits par le système ; aucun faux reflet bitmap n’est superposé à l’interface.

Le moteur est compilé par Swift 6.4, mais conserve son mode de langage Swift 5. Ce jalon ne revendique pas une migration intégrale vers la concurrence stricte Swift 6, ni un gain de performances chiffré sans mesure comparative.

Références Apple consultées : [Modernize your AppKit app, WWDC26](https://developer.apple.com/videos/play/wwdc2026/289/), [AppKit updates](https://developer.apple.com/documentation/Updates/AppKit), [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass). Les API utilisées ont également été vérifiées dans les en-têtes du SDK installé.

## Validation exécutée

- Les 120 tests existants sont conservés. Onze tests supplémentaires couvrent les états App Store, l’action externe individuelle et son exclusion du lot, la destination accessible, le changement de sélection, les notes inertes, l’action intégrée sur une fixture et la validation du bouton personnalisé.
- La première exécution complète a révélé une course existante dans l’admission d’une reprise : `isFinished` pouvait déjà être vrai tandis que l’ancienne opération restait dans la table active jusqu’à son callback de nettoyage. Le moteur accepte désormais cette reprise et les gardes d’identité/génération empêchent l’ancien callback de l’écraser.
- Le test de régression bloque explicitement le nettoyage pour rendre cette course déterministe. **10 répétitions réussies**, `.build/Retry-macOS27.xcresult` et `.build/logs/retry-macOS27.log`. Le SHA de cette correction est `48b688e`.
- **131 tests réussis, 0 échec, 0 ignoré**, `.build/Test-20260915-055837.xcresult`. Aucun avertissement d’exécution dans ce résultat. Le contrôle de signature du test App Store a été déplacé hors du thread principal.
- Builds Debug exécutés sous Xcode 27 ; signature stricte vérifiée ; application réellement lancée. Dernier contrôle de cette étape : `.build/logs/build-20260915-055506.log`, PID 5388. Unified Logging confirme `app.launch selfUpdate=disabled` ; aucune erreur de contrainte observée dans le journal filtré `.build/logs/macos27-runtime.log`.
- Inspection CUA réelle : liste/détail, filtre Toutes, App Store à jour avec vraies notes de version, recherche sans résultat et détail vide, bouton groupé désactivé pour les vérifications seules, fenêtre Historique, menus et Réglages, thèmes clair/sombre. Flèche bas et Majuscule–bas sélectionnent plusieurs applications ; Cmd–F active la recherche. Largeur de liste 330 points restaurée après relance. L’apparence sombre choisie auparavant par l’utilisateur a été rétablie.
- Le rendu `.icns` issu d’Icon Composer a été extrait et inspecté : `.build/Icon-macOS27.png`. `design/Icon-preview.png` reste une preuve de géométrie plane.

## Limites de ces preuves

Le scan réel observé contient 22 applications, dont 3 mises à jour provenant du catalogue Homebrew, et aucune mise à jour App Store disponible. Le nouvel état App Store obsolète et son aiguillage sont donc testés sur fixtures ; aucune installation réelle App Store n’a été lancée pour produire une preuve artificielle. L’historique utilisateur est resté vide pendant cette inspection.

L’acceptation esthétique par l’utilisateur, l’écoute VoiceOver, les gestes sur un écran tactile physique, le sommeil prolongé et un essai d’installation réel sur une application de test restent distincts des validations automatisées. Le helper privilégié, le téléchargement direct générique et l’auto-update du fork restent désactivés. Aucune publication distante ni soumission de notarisation n’a eu lieu.


## Paquet final disponible

Version Release **0.2.0 (1)**, Apple Silicon / macOS 27, source `8011ff571fd86f61b5f49e7fde29d673cc9a6258`. Application laissée ouverte depuis `~/Library/Caches/fr.squamifer.Update/Release.bWWjsU/Payload/Squamifer Update.app` (PID 6771).

Le DMG local est `dist/0.2.0-1-Development-20260915-055937-bWWjsU/Squamifer-Update-0.2.0-1-Development.dmg`. Il est signé Apple Development et non notarisé. Le montage, l’application, les sources et les sommes de contrôle ont été vérifiés. Les preuves et le SHA-256 sont consignés dans [VALIDATION](VALIDATION.md#final-macos-27-apple-silicon-package--2026-09-15).
