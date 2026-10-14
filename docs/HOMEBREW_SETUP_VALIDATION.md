# Validation du parcours Homebrew

Qualification locale du 14 octobre 2026, dans Squamifer Update. Créateur : [Squamifer](https://squamifer.fr). Cette évolution n’est pas publiée et ne change ni les tags publics ni le canal de mise à jour signé.

## Résultat

Le parcours détecte l’absence de Homebrew, présente une bannière masquable et prépare le paquet officiel à la demande. Les réglages réaffichent la proposition. Les deux panneaux et la sélection restent conservés. Le paquet vérifié s’ouvre dans l’installeur macOS et l’application attend une preuve de fonctionnement de Homebrew avant d’annoncer sa disponibilité.

Sur demande explicite de Squamifer, le parcours fonctionne également lorsque Gatekeeper est désactivé ou sur Toutes les sources. Le digest officiel, la signature Apple Developer ID Installer et la notarisation indépendante restent obligatoires. Le réglage système n’a pas été modifié.

## Environnement et commandes

- macOS 27.0.1 (26A434), Apple Silicon.
- Xcode 27.0, build 27A266a ; Apple Swift 6.4. Le projet conserve son mode de langage Swift 5.
- Checkout isolé : `/Users/squamifor/.codex/worktrees/homebrew-onboarding/SquamiferUpdate`.
- DerivedData dédié : `/Users/squamifor/Library/Caches/fr.squamifer.Update/HomebrewDerivedData`.
- Référence initiale : `167134ead91798db482cc884c64ddb45f8d02ffc`, après approbation de la spécification et du plan.

Les commandes utilisent `SQUAMIFER_DERIVED_DATA` avec ce chemin dédié :

```sh
./script/build_and_run.sh --test
./script/build_and_run.sh --verify
```

La référence comportait 169 tests. La suite actuelle passe **198 tests, sans échec, skip ni avertissement xcresult**. Reçu avant revue finale : `.build/Test-20261014-063846.xcresult`. Le script vérifie aussi la signature du bundle de développement avec codesign --deep --strict avant le lancement. Compilation et lancement réels : `.build/logs/build-20261014-063953.log`, processus 30937.

## Couverture automatisée

Les 29 tests Homebrew ajoutés couvrent la découverte absente, refusée ou fonctionnelle, la véritable exécution d’une fixture isolée de version, les métadonnées officielles strictes et le minimum de sécurité, les tailles, digests et redirections. Des réponses URLProtocol traversent les vrais delegates URLSession et les écritures sur disque.

Les refus de digest, troncature, HTTP, limite, signature, lien, remplacement et chemin étranger n’ouvrent aucun paquet. Les tests couvrent aussi l’annulation, une réponse tardive après remplacement de tentative, l’installation externe pendant la préparation, le regroupement des contrôles, le masquage persistant, l’échec d’ouverture et l’actualisation unique des capacités.

La composition est testée à 820 × 540 et 960 × 660 : les contrôleurs de liste et de détail restent identiques, la sélection reste conservée, les panneaux remplissent la hauteur disponible, l’explication est complète et le séparateur finit sans ambiguïté de layout. La progression utilise les octets réels et une plage native 0–100 ; une mise à jour d’octets ne relance pas l’animation indéterminée. L’annulation disparaît après transfert à macOS.

Les caches anciens, récents, étrangers, liés, actifs et utilisés par Installer ont des tests distincts. Les règles existantes de preuve de gestion et de mise à jour des casks restent couvertes. Aucun test n’installe de mise à jour sur une application réelle.

## Contrôle interactif

Le contrôle CUA a exercé la fenêtre réelle, les réglages Homebrew, Masquer puis réafficher la bannière, la conservation de la sélection, la préparation, la progression réseau, l’annulation d’un transfert actif et la reprise proposée. Les captures ont révélé deux régressions de layout, chacune reproduite avant correction par un test : panneaux réduits en hauteur et explication tronquée.

La taille habituelle a été inspectée visuellement. La taille minimale a une validation de fenêtre automatisée ; l’écoute VoiceOver, la navigation au clavier physique et l’acceptation esthétique par le créateur restent des essais humains distincts. Les logs du processus interactif 28326 ne comportaient aucun message de contrainte, ambiguïté ou exception dans la fenêtre observée (`.build/homebrew-official/runtime-layout-final.log`). Les anciennes exécutions de tests de layout en échec ne sont pas confondues avec ce processus final.

## Paquet officiel et ouverture réelle

Le parcours terminé a téléchargé puis vérifié :

| Élément | Observation |
|---|---|
| Release | Homebrew 7.0.9 |
| Taille | 149 711 309 octets |
| SHA-256 | `e021295947a4a9b7ca1a8eff310c9ea1db14d923c5acf7d79e325b60a81f1a15` |
| Signature | Developer ID Installer: Patrick Linnane (927JGANW46), chaîne Apple |
| Notarisation | pkgutil : trusted by the Apple notary service |
| Politique du Mac | spctl --status : assessments disabled, code 1 |
| Permissions | fichier 0600 ; dossier de tentative 0700 |
| Quarantaine | attribut normal 0001 présent sur le paquet du parcours |

Le paquet a été ouvert explicitement dans `/System/Library/CoreServices/Installer.app`, processus 31004. Le contrôle interactif a confirmé l’écran **Installer Homebrew**, introduction indiquant la destination `/opt/homebrew`. Squamifer Update affichait **Terminez l’installation dans macOS**, avec Revérifier, sans annoncer de réussite ni proposer Annuler.

L’essai s’est arrêté à l’introduction. **L’authentification administrateur, l’installation système complète et la transition réelle vers Homebrew disponible n’ont pas encore été qualifiées.** Elles ne sont pas remplacées par le succès des fixtures. Aucun mot de passe n’a été saisi, aucun brew upgrade réel n’a été lancé et aucune application installée n’a été mise à jour pendant ces essais. Le paquet remis à Installer est conservé pendant son utilisation.

Une évaluation normale sur un Mac où Gatekeeper est actif reste également un essai réel distinct ; la branche active et ses refus ont des tests de politique. Les reçus en lecture seule du paquet officiel et des outils Apple sont dans `.build/homebrew-official/`.

## Revue et limites de livraison

La revue indépendante de l’ensemble du changement suit la clôture des commandes de qualification. Son résultat et les éventuelles corrections seront ajoutés ici avant livraison. Les décisions d’exécution sont consignées dans le ledger de ce plan ; aucun tag, push ou publication n’est effectué dans cette phase.

La signature/notarisation observée ci-dessus concerne **le paquet officiel Homebrew**. Elle ne constitue pas une notarisation de Squamifer Update : le lancement local utilise le certificat Apple Development déjà disponible, et la distribution publique conserve ses limites documentées.

Sources : [installation Homebrew](https://docs.brew.sh/Installation), [release officielle](https://github.com/Homebrew/brew/releases/tag/7.0.9), [politique d’évaluation Apple](https://developer.apple.com/library/archive/technotes/tn2206/).
