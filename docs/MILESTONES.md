# Bilan des jalons — 11 septembre 2026

Base upstream construite avant modification : `0.12-beta2`, SHA `4c1e11181a32ef97827213bebd00e185e983a359`. Branche locale `squamifer/foundation`, remote `upstream` conservé. Aucun push ni tag de distribution.

Les tests indiqués sont le nombre total passé à chaque étape, sans test ignoré. Builds avec Xcode 26.6 / SDK 26.5 / macOS 26.6.2 ; signature Apple Development détectée localement, aucun provisioning distant. Les preuves détaillées et chemins de logs figurent dans [VALIDATION](VALIDATION.md).

| Jalon | Commit de référence | Changements | Tests | Build et lancement | Limites à cette étape / suite |
|---|---|---|---:|---|---|
| Foundation | `0a0b86f4753782e460f9add24b36bdaacdf9645f` | Base exacte, isolation de l’identité, crédits GPL, icône originale, feed upstream supprimé, Run reproductible | 25/25 | Debug arm64, lancement réel et UI inspectée | Moteur/helper encore à fiabiliser → scanner/moteur |
| Scanner/moteur | `026ef2772ac05fe1c2ad02aeead20a7cb8a0b5d0` | Plist frais, identité/hash, opérations asynchrones, erreurs, Sparkle 2.9.6, capacités et validation du bundle installé | 62/62 | Debug arm64, lancement réel et logs vérifiés | Pas encore d’installateur Homebrew → Homebrew |
| Homebrew | `f6a409e2d169a175e308ab1395635a6c3aafb78c` | Preuve de gestion locale, plan revalidé, Process contrôlé, sortie/statut, annulation et rescan | 83/83 | Debug arm64, PID 7845 | Fixtures et faux brew uniquement ; limites détaillées dans HOMEBREW → App Store/helper |
| App Store/helper | `054c52dd4dea57d410c5d91f3495aa6442dd727c` | Destination Apple contrôlée, action externe, retrait de l’installateur privé, identité de l’appelant testée | 93/93 | Debug arm64, PID 8389 | Aucun daemon enregistré ni essai XPC privilégié ; installation App Store externe → UX/historique |
| UX/historique | `382a7eab61c88ffe8042cf80570cbb6e0cbed45d` | Navigation native, vrais compteurs, journal durable, ignore version, sélection/bulk, réglages et export diagnostic | 106/106 | Debug arm64, PID 10395 ; clair/sombre et clavier inspectés | Validation humaine esthétique/VoiceOver distincte → sécurité/release |
| Sécurité/release | `a84e68c07f2ea3bb40bbd0a6094cdf2f26e6e546` (source du paquet final) | Identité/version/éditeur Sparkle, notes inertes, politique directe inactive, propre feed désactivé, signatures imbriquées, licences/sources et DMG | 120/120 | Debug PID 13176 ; Release Universal 2 PID 13693 ; DMG monté et validé | Developer ID/notarisation et validation sur un second Mac à réaliser ; aucune publication |

La documentation finale de validation est ajoutée après le commit source du paquet pour enregistrer son empreinte sans prétendre qu’un artefact peut contenir sa propre empreinte finale. Le commit final du dépôt est donné dans le compte-rendu de livraison.

Le périmètre implémenté et les limites actuelles sont décrits dans [README](../README.md), [SECURITY](SECURITY.md) et [RELEASE](RELEASE.md). Les prochains travaux nécessitant un environnement supplémentaire sont un essai volontaire sur une application de test réellement gérée, puis Developer ID/notarisation et réception sur un autre Mac. Le téléchargement direct et l’installation App Store privée ne sont pas annoncés comme disponibles.
