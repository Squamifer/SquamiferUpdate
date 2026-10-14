# Installation de Homebrew dans Squamifer Update

Conception du 14 octobre 2026. Le parcours graphique a été validé par Squamifer. Le périmètre confirmé est la mise à jour des applications déjà gérées par Homebrew. Cette spécification décrit le comportement à réaliser dans Squamifer Update sur macOS 27 et Apple Silicon.

## Objectif et périmètre

Amendement explicitement demandé par Squamifer le 14 octobre : autoriser aussi le paquet vérifié lorsque Gatekeeper est désactivé ou réglé sur Toutes les sources. La signature Developer ID Installer et la notarisation doivent alors être reconnues indépendamment par pkgutil, avec le digest officiel. Un override spctl ne sert jamais de preuve. Si Gatekeeper est actif, son acceptation normale reste exigée. Aucun réglage système n’est modifié.

Lorsque Homebrew est absent, Squamifer Update propose son installation et explique le bénéfice pour les mises à jour. L’application télécharge et vérifie le paquet officiel, puis ouvre l’installeur macOS. L’utilisateur termine les étapes et la validation administrateur dans cette interface système. Squamifer Update vérifie ensuite Homebrew et actualise les applications compatibles.

Le parcours ne fournit pas de catalogue d’installation de nouvelles applications. Il ne rattache pas automatiquement les applications existantes à Homebrew et ne gère pas les outils en ligne de commande. Les mises à jour continuent d’utiliser les conditions d’éligibilité du fournisseur Homebrew existant : preuve locale de gestion, identité exacte, destination accessible, paquet compatible et validation du résultat.

## Parcours utilisateur

Une bannière compacte apparaît au-dessus de la disposition liste et détail lorsque Homebrew est absent. Elle conserve la navigation et les proportions des deux panneaux.

Texte proposé : **Activez les mises à jour Homebrew**. « Homebrew permet à Squamifer Update de mettre à jour les applications compatibles qu’il gère. Installez-le pour activer cette possibilité. »

Les actions sont **Installer Homebrew…** et **Masquer**. Masquer mémorise le choix sur ce Mac. Les réglages permettent de réafficher la proposition et d’accéder au même parcours d’installation. Aucune recherche distante ni aucun téléchargement n’a lieu simplement parce que la bannière est visible.

Après un clic sur Installer Homebrew, une fenêtre native explique que Squamifer Update prépare le paquet officiel et que macOS demandera la validation administrateur. Le téléchargement commence à la demande de l’utilisateur. Sa progression utilise le nombre réel d’octets ; les phases de préparation et de vérification utilisent un indicateur indéterminé. Annuler arrête la préparation ou le téléchargement. Une nouvelle demande ne crée pas de second téléchargement ou de seconde ouverture de l’installeur.

Une fois le paquet vérifié, l’installeur macOS s’ouvre. Squamifer Update indique **Terminez l’installation dans macOS**, avec une action **Revérifier**. Ouvrir l’installeur n’est pas présenté comme une installation réussie. Après le transfert à macOS, l’application ne propose pas d’annulation ou de retour arrière qu’elle ne pourrait pas garantir.

Au retour dans Squamifer Update, ou après Revérifier, une détection valide suivie d’un `brew --version` réussi confirme la disponibilité. La bannière disparaît et un nouveau contrôle des applications est lancé. Si Homebrew reste absent, le parcours permet de reprendre l’installation. Une installation détectée mais inutilisable affiche un état distinct avec Revérifier et un lien vers la documentation officielle ; elle ne déclenche pas une réinstallation automatique.

L’interface utilise les contrôles AppKit natifs, les couleurs système, les libellés d’accessibilité et les traductions FR/EN. Elle reste lisible à la taille minimale actuelle de la fenêtre. Les animations éventuelles respectent les réglages de réduction des mouvements.

## Détection et états

La détection réutilise `HomebrewProvider.discover` : chemin configuré, emplacements standards et entrées absolues du PATH. Les exigences de propriété et de permissions de l’exécutable sont conservées. Le contrôle de version utilise un exécutable et des arguments séparés, l’environnement maîtrisé de HomebrewProvider et un délai court. Il n’utilise pas de chaîne de commande interprétée par un shell.

Les états du parcours sont : contrôle local, absent, préparation, téléchargement, vérification, attente de l’installeur macOS, disponible et échec. L’échec distingue l’absence, l’exécutable inutilisable, le réseau, la validation du paquet et l’impossibilité d’ouvrir l’installeur. Annulation et échec laissent une action de reprise explicite. Un identifiant de tentative empêche une réponse tardive de réouvrir l’installeur après annulation ou remplacement de la tentative.

La détection s’effectue au démarrage, au retour de l’application au premier plan et à la demande de l’utilisateur. Les contrôles simultanés sont regroupés. Aucune minuterie permanente n’est ajoutée. La préférence de masquage ne désactive pas la détection ni les mises à jour d’une installation existante.

## Téléchargement et vérification du paquet

La source distante est exclusivement la dernière release stable publique de `Homebrew/brew`, obtenue sans compte ni jeton via `https://api.github.com/repos/Homebrew/brew/releases/latest`. Le parseur refuse les brouillons, préversions, versions mal formées et assets ambigus. Il exige un unique asset `Homebrew.pkg`, une taille cohérente et un digest SHA-256 complet.

La première version acceptée pour ce parcours est 7.0.4. Cette limite exclut les versions concernées par l’avis officiel GHSA-wh9r-xjmq-6v2h. Le paquet actuellement publié ne sera pas figé dans le produit : chaque installation demandée résout la release stable, sous réserve du minimum de sécurité.

Les métadonnées sont limitées à 2 Mio et le paquet à 256 Mio. Le transfert écrit progressivement dans un fichier de cache privé ; le paquet complet n’est pas chargé en mémoire. Les réponses HTTP, la taille annoncée, la taille reçue et le digest sont contrôlés. Le téléchargement accepte uniquement HTTPS depuis le chemin de release correspondant exactement au dépôt, au tag et au nom d’asset attendus. Les redirections sont limitées aux hôtes GitHub nécessaires à cette distribution : `github.com`, `release-assets.githubusercontent.com` et `objects.githubusercontent.com`, avec au plus cinq redirections.

Le digest lie les octets aux métadonnées de la release officielle. Une vérification indépendante exige une chaîne Developer ID Installer reconnue par Apple et une notarisation déclarée fiable par pkgutil. Lorsque Gatekeeper est actif, une évaluation normale spctl pour l’installation est également exigée, sans dérogation locale. Lorsqu’il est désactivé ou sur Toutes les sources, la signature et la notarisation indépendantes, avec le digest officiel, autorisent l’ouverture. Une politique inconnue, une signature ou une notarisation invalide bloque l’ouverture ; l’erreur reste visible avec un lien vers les instructions officielles.

La mise en quarantaine du téléchargement est conservée ou ajoutée normalement. Aucun réglage Gatekeeper, certificat, permission système ou attribut de quarantaine n’est désactivé. Le paquet est revalidé juste avant son ouverture. Le chemin temporaire est créé par l’application et ne provient ni d’une entrée utilisateur ni des métadonnées distantes.

L’ouverture cible l’installeur macOS avec le paquet validé. Squamifer Update ne collecte aucun mot de passe et n’exécute aucun installateur en root. Il ne crée pas de service privilégié et n’exécute pas le script d’installation Homebrew dans un shell.

## Composants et responsabilités

`HomebrewProvider` reste responsable de la découverte et des mises à jour des applications gérées. Il reçoit seulement un point d’invalidation de son inventaire après l’arrivée de Homebrew.

Un service de préparation dédié résout la release, transfère le paquet, contrôle son intégrité et sa validation système. Ses dépendances réseau, de fichiers, de validation et d’ouverture sont substituables dans les tests. Il n’active aucune action de mise à jour d’application.

Un contrôleur AppKit possède les états du parcours, la préférence d’affichage et les actions de la bannière et des réglages. Il conserve une seule tentative active et publie ses changements sur le thread principal. La composition de la fenêtre principale lui réserve l’espace de la bannière tout en gardant le contrôleur de séparation et ses panneaux.

`AppDelegate` relaie le retour au premier plan au contrôleur de Homebrew. Lors du premier passage à disponible, le contrôleur invalide l’inventaire Homebrew puis demande un nouveau contrôle à `UpdateCheckCoordinator`. Ce contrôle recalcule les capacités à partir des preuves locales ; il n’installe aucune mise à jour automatiquement.

Les composants concernés seront séparés entre le service de préparation, le contrôleur d’interface et la politique de validation des métadonnées. Les points d’intégration sont la fenêtre principale, les réglages, AppDelegate et l’invalidation du fournisseur Homebrew. La configuration de signature de Squamifer Update et son canal de mise à jour ne font pas partie de ce changement.

## Fichiers temporaires et erreurs

Chaque tentative utilise un répertoire unique sous le cache de Squamifer Update, avec permissions privées. Les tentatives annulées ou échouées sont nettoyées. Un paquet remis à l’installeur reste disponible pendant son utilisation ; le nettoyage ne supprime pas un paquet actif. Les paquets anciens de plus de sept jours sont nettoyés lors d’un démarrage ultérieur, hors tentative active.

Une erreur ne supprime ni ne répare les répertoires d’une installation Homebrew existante. Une annulation de l’installeur macOS n’est pas assimilée à un échec de téléchargement. L’état final dépend de la détection et du contrôle de version. Les journaux techniques restent locaux et ne contiennent ni identifiants de connexion ni URL de téléchargement temporaire complète.

## Validation attendue

Les tests utilisent des répertoires, réponses réseau, exécutables et politiques de validation contrôlés. Ils couvrent : détection absente ou présente, exécutable refusé ou inutilisable, masquage et réaffichage, regroupement des contrôles, métadonnées mal formées, mauvaise origine ou redirection, version trop ancienne, digest absent ou incorrect, taille excessive ou réponse tronquée, signature refusée, annulation et réponse tardive. Aucun contrôle refusé ne doit ouvrir le paquet.

Le passage à disponible doit invalider l’inventaire et demander une seule actualisation. Les régressions existantes sur la preuve de gestion des applications restent actives. Les tests ne mettent à jour aucune application installée sur le Mac.

Le contrôle d’exécution comprend une compilation, la vérification de signature du paquet de développement, un lancement réel, l’inspection visuelle de la bannière et des états, puis la vérification d’un paquet officiel téléchargé. Le parcours réel d’authentification et d’installation macOS doit être distingué des simulations de tests et ne peut être annoncé comme validé avant d’avoir été exercé. L’utilisateur réalise la saisie administrateur dans l’installeur système.

## Critères de livraison

La bannière apparaît lorsque Homebrew est absent, respecte le masquage et revient depuis les réglages. Le bouton prépare uniquement le paquet officiel validé et affiche des états fidèles. Les contrôles refusés et les annulations n’ouvrent pas d’installeur. Le retour après installation détecte Homebrew, retire la bannière et actualise les capacités de mise à jour sans rattachement automatique d’applications.

La livraison conserve les mentions Squamifer et les attributions GPL existantes. Le compte rendu distingue les tests, le contrôle visuel et l’installation système réellement exercée. Cette évolution reste locale jusqu’à une décision de publication.

## Sources

- [Installation officielle Homebrew](https://docs.brew.sh/Installation) : paquet macOS, Apple Silicon et installation sous `/opt/homebrew`.
- [Release stable Homebrew](https://github.com/Homebrew/brew/releases/latest) : métadonnées et paquet officiel.
- [Workflow de publication 7.0.9](https://github.com/Homebrew/brew/blob/7.0.9/.github/workflows/release.yml) : signature Developer ID Installer et soumission à la notarisation.
- [Avis GHSA-wh9r-xjmq-6v2h](https://github.com/Homebrew/brew/security/advisories/GHSA-wh9r-xjmq-6v2h) : versions affectées et correction en 7.0.4.
- [Fournisseur actuel](../../HOMEBREW.md) : conditions d’éligibilité et validation des mises à jour d’applications.
