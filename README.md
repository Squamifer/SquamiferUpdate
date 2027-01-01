<p align="center"><img src="design/github-header.svg" alt="Squamifer Update — Vos applications, simplement à jour" width="920"></p>

<p align="center">
  <a href="https://github.com/Squamifer/SquamiferUpdate/releases/latest"><strong>Télécharger la 1.4.1</strong></a> ·
  <a href="https://squamifer.fr">Site de Squamifer</a> ·
  <a href="docs/README.en.md">English</a> ·
  <a href="https://github.com/Squamifer/SquamiferUpdate/issues">Signaler un problème</a>
</p>

# Squamifer Update

Un gestionnaire de mises à jour d’applications pour **macOS 27 sur Apple Silicon**, créé par **[Squamifer](https://squamifer.fr)**. Une liste à gauche, les détails à droite : voyez ce qui est à jour, ce qui peut être installé et ce qui demande votre intervention.

Squamifer Update est un logiciel libre modifié basé sur **[Latest de Max Langer](https://github.com/mangerlahn/Latest)**. Il conserve sa licence **GNU GPL v3**, son historique et ses attributions.

## Dans la 1.4.1

- **Une interface macOS simple.** Recherche, filtres Mises à jour / Toutes, détails, versions et nouveautés. Contrôles Liquid Glass natifs et nouvelle icône à la lentille verte sur fond bleu profond, conçue avec Icon Composer.
- **Des actions explicites.** Les applications du Mac App Store affichent « Mettre à jour », puis « dans Mac App Store » lorsqu’une mise à jour est disponible. Le bouton ouvre leur fiche officielle.
- **Homebrew facultatif, guidé depuis l’application.** Une bannière explique son intérêt lorsqu’il est absent. Le bouton prépare le paquet officiel vérifié puis ouvre l’installeur macOS ; l’authentification reste dans macOS. La proposition peut être masquée et retrouvée dans les réglages. Seuls les casks compatibles déjà gérés par Homebrew peuvent ensuite être mis à jour ; aucun rattachement automatique ni catalogue de nouvelles applications. Sans Homebrew, une édition Mac App Store peut être proposée par correspondance exacte.
- **Une liste qui reste réactive.** Transition discrète entre les filtres, désactivable dans Réglages → Général. Elle s’efface aussi avec Réduire les animations ou le mode économie d’énergie.
- **Le suivi des opérations.** Progression, annulation lorsque possible, nouvel essai, historique local, versions ou applications ignorées et nouvelle vérification après une installation.
- **Un historique plus pratique.** Recherche par application, version, source ou résultat, filtre des opérations nécessitant une attention et détails lisibles qui conservent leur sélection.
- **Des diagnostics maîtrisés.** Un aperçu local précède toute copie ou sauvegarde. L’inventaire et les détails d’historique restent facultatifs et désactivés par défaut.
- **Une mise à jour plus lisible.** État, date de vérification, pourcentage et étapes de téléchargement, installation et validation. Les mises à jour signalées comme critiques par leur éditeur sont mises en évidence. « Me rappeler demain » permet de reporter une version sans ignorer l’application.
- **Une alerte quand l’éditeur change.** Si une application est soudain signée par un autre éditeur, elle passe en tête de liste avec une explication, et « Tout mettre à jour » l’écarte tant que vous n’avez pas confirmé.
- **Raccourcis et Spotlight.** Deux actions : rechercher les mises à jour en arrière-plan ou afficher la liste. Aucune n’installe quoi que ce soit. macOS les réserve aux copies signées avec une équipe Apple : le paquet public, en signature ad hoc, ne les propose pas.
- **Des vérifications mieux suivies.** Derniers résultats mémorisés, actualisation ciblée au retour d’un logiciel externe, requêtes regroupées et priorité aux résultats les plus anciens. Un résultat mémorisé doit être revérifié avant une installation.
- **À votre rythme.** Vérifications quotidiennes ou hebdomadaires, notifications des nouvelles versions, mode barre des menus et ouverture discrète à la connexion, tous facultatifs dans Réglages → Vérifications. Les contrôles programmés s’exécutent pendant que l’application est ouverte ; aucune installation silencieuse.
- **Les prochaines versions sur GitHub.** « Vérifier les mises à jour… » utilise Sparkle pour proposer le téléchargement et l’installation de Squamifer Update. Le flux et les archives sont signés avec sa propre clé Ed25519. La V1.0 passe à cette version par le DMG.

## Installer

**Prérequis : macOS 27 et un Mac Apple Silicon.** Homebrew n’est nécessaire que pour les installations réalisées par Homebrew.

1. Téléchargez le DMG depuis les [releases officielles](https://github.com/Squamifer/SquamiferUpdate/releases/latest).
2. Ouvrez-le et glissez **Squamifer Update** dans **Applications**.
3. Éjectez le disque, puis ouvrez l’application depuis Applications.

**Cette version n’a pas de signature Developer ID ni de notarisation Apple.** Le code porte une signature ad hoc, qui ne certifie pas l’identité de l’éditeur auprès d’Apple. macOS peut bloquer le premier lancement. Consultez le [parcours officiel expliqué par Apple](https://support.apple.com/fr-fr/102445) et les [instructions incluses](docs/INSTALLATION.txt). Ne désactivez pas globalement les protections du Mac.

Le DMG contient aussi les licences et les sources exactes de l’application et de Sparkle. La release fournit une empreinte SHA-256 pour vérifier le fichier téléchargé.

## Ce qui peut être mis à jour

| Source | Comportement |
| --- | --- |
| Sparkle | Installation intégrée lorsque l’application et son mécanisme officiel sont compatibles avec les contrôles de sécurité ; sinon, action externe explicite. |
| Mac App Store | Détection de version puis ouverture de la fiche Apple. L’utilisateur effectue la mise à jour dans le Store. |
| Homebrew installé | Installation via Homebrew uniquement si la gestion locale du cask, le bundle et les artefacts sont vérifiés. |
| Catalogue Homebrew seulement | Vérification de version. Sans Homebrew, une édition App Store peut être proposée par identifiant exact. |
| Autres applications | État non vérifié ou non pris en charge clairement indiqué. |

Une édition App Store peut nécessiter un achat séparé et ne met pas à jour l’édition installée hors du Store. Les correspondances par nom approximatif sont exclues. **Tout mettre à jour** ne lance que les installations intégrées éligibles ; il n’ouvre pas en série les actions externes.

## Confidentialité et sécurité

Pas de compte Squamifer requis, pas de publicité ni de service d’analytics ajouté. L’inventaire, les préférences et l’historique restent sur le Mac. Les vérifications contactent les services nécessaires : Apple, le catalogue Homebrew, les serveurs des éditeurs et GitHub pour les releases de Squamifer Update. Ces services reçoivent les informations nécessaires à leurs requêtes, notamment l’identifiant d’application ou l’URL du flux.

Les notes de version des applications détectées sont rendues en texte inerte. L’application n’enregistre pas d’assistant privilégié, n’utilise pas les frameworks privés d’installation App Store et n’installe pas de téléchargement générique non vérifié. Détails : [sécurité](docs/SECURITY.md), [Homebrew](docs/HOMEBREW.md), [signalement d’une vulnérabilité](SECURITY.md).

## Développement

Xcode 27, SDK macOS 27, compilateur Swift 6.4. Le moteur conserve son mode de langage Swift 5 pendant sa modernisation progressive.

```sh
git clone https://github.com/Squamifer/SquamiferUpdate.git
cd SquamiferUpdate
./script/build_and_run.sh --verify
./script/build_and_run.sh --test
```

Le workflow construit et lance un vrai bundle `.app`. Il détecte une identité Apple Development locale ; le build Debug peut aussi utiliser une signature ad hoc. Le test d’identité de l’appelant nécessite un hôte signé Apple Development, certificat disponible avec un compte Apple de développement gratuit. Aucun identifiant distant n’est requis par les scripts.

**263 tests passent sur macOS 27 / Apple Silicon**, sans échec ni test ignoré. Un test Sparkle supplémentaire remplace réellement une application jetable et vérifie le refus des signatures altérées, l’interruption du téléchargement et l’annulation. La mise à jour publique de Squamifer Update 1.1.0 vers 1.2.0 a également été installée et relancée via Sparkle sur le Mac du créateur. Le paquet officiel Homebrew a été vérifié et ouvert dans Installer ; sa disponibilité réelle a ensuite été confirmée dans l’application. Aucune mise à jour d’une application tierce réelle n’a été lancée pendant ces essais. Un second Mac, une mise à jour réelle de cask géré et l’écoute VoiceOver restent à qualifier. Voir [la validation V1.2](docs/V1.2.md), [Homebrew](docs/HOMEBREW_SETUP_VALIDATION.md), [l’historique](docs/HISTORY_REFINEMENT.md) et [les diagnostics](docs/DIAGNOSTIC_PREVIEW.md).

[Contribuer](CONTRIBUTING.md) · [Construire un DMG](docs/RELEASE.md) · [Architecture](docs/ARCHITECTURE.md) · [Changelog](CHANGELOG.md)

## Origine et licence

**Copyright © 2026 Squamifer — [squamifer.fr](https://squamifer.fr).**

Fork de Latest de Max Langer, fondé exactement sur `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`. Les notices de copyright d’origine et les licences tierces, dont Sparkle, sont conservées. Squamifer crée et maintient les modifications, l’identité et les fonctionnalités de ce fork.

Distribué sous **[GNU GPL v3](LICENSE.md)**, sans garantie. Voir [l’origine et les obligations de redistribution](docs/LEGAL.md).
