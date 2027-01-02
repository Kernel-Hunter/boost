[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | **Français** | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**Une application gratuite et open source, sur Mac et Windows, pour la mémoire et l'espace disque.**<br>
Elle vit dans la barre des menus, montre ce qui utilise vraiment votre RAM, met en pause les apps que vous n'utilisez pas et trouve ce qu'on peut supprimer sans risque. Elle trouve aussi les serveurs de développement, serveurs MCP et agents de code qui tournent encore après la fermeture du terminal.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Site web](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[Télécharger](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[Guides](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[Signaler un bug](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> Traduction condensée. Le [README](README.md) en anglais est la version complète et fait foi.

Si vous avez regardé CleanMyMac, iStat Menus ou AppCleaner sans vouloir d'abonnement, Boost couvre les fonctions que la plupart des gens utilisent vraiment. Pas de compte, pas d'analytique, et il n'envoie que deux choses, que vous pouvez désactiver : une vérification de mise à jour et un rapport après un plantage.

## Installation

| Votre ordinateur | Téléchargement | Ensuite |
| --- | --- | --- |
| **Mac**, macOS 14 ou plus récent, Apple Silicon ou Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | Ouvrez-le et glissez Boost dans Applications |
| **Windows** 10 ou 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | Placez-le là où il peut rester et ouvrez-le |

Sous Windows, SmartScreen affiche un avertissement la première fois. Choisissez **Informations complémentaires**, puis **Exécuter quand même**.

Sur Mac, vous pouvez aussi utiliser Homebrew :

```bash
brew install --cask kernel-hunter/boost/boost
```

Ou compilez-le vous-même. Cela prend à peu près le même temps et ne passe pas du tout par Gatekeeper :

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

Nécessite macOS 14 ou plus récent. Un seul binaire universel pour Apple Silicon et Intel. Il se compile avec les Command Line Tools, Xcode n'est donc pas nécessaire.

### Mise à jour

À partir de la 1.5.0, Boost se met à jour tout seul. Choisissez Check for Updates… dans le menu Boost, ou laissez-le vérifier à l'ouverture puis toutes les cinq minutes. Quand une nouvelle version sort, vous voyez ce qui a changé et vous cliquez sur Install. Il n'y a rien à supprimer ni à télécharger à la main, et cela fonctionne de la même façon si vous l'avez installé avec Homebrew.

Si vous avez la 1.4.1 ou une version plus ancienne, mettez à jour une fois à l'ancienne (`brew upgrade --cask boost`, ou téléchargez le nouveau zip). Ensuite, c'est l'app qui s'en charge.

<details>
<summary><b>À propos de la signature et de Gatekeeper</b></summary>

<br>

Boost n'est pas notarisé, car la notarisation exige un compte Apple Developer payant. Un `.zip` téléchargé sera bloqué par Gatekeeper la première fois. Le cask Homebrew retire pour vous l'indicateur de quarantaine, et la compilation depuis les sources n'en pose jamais, utilisez donc l'une de ces deux voies.

Si vous avez quand même téléchargé le zip : sous macOS 14, faites un clic droit sur l'app et choisissez Open. Sous macOS 15 et plus récent, ouvrez-la une fois, puis allez dans System Settings, Privacy & Security, et cliquez sur Open Anyway à côté du message concernant Boost.

</details>

## Ce qu'il fait

| | |
| --- | --- |
| **Popover de la barre des menus** | Pression mémoire, un court graphique, swap, mémoire en cache et compressée, et les cinq apps qui en utilisent le plus. Pointez l'une d'elles pour la mettre en pause ou la quitter. Free Memory est à un clic. |
| **Processus orphelins** | Trouve les serveurs MCP, serveurs de développement, agents de code et autres outils encore actifs après la fermeture de leur terminal ou app (Left Running dans l’interface). Affiche la mémoire, le dossier du projet et la commande de chacun. Rien n’est coché d’avance, et les services de launchd ou `brew services` ne sont pas listés. |
| **Une semaine d'historique** | Une mesure par minute pendant sept jours. Affichez-la sur 2 heures, 24 heures ou 7 jours, avec le pic, la moyenne et le nombre de fois où votre Mac est passé en swap. |
| **Mettre en pause, pas quitter** | Fige une app et ses processus auxiliaires. Pas de CPU, l'état est conservé et la reprise se fait exactement là où elle s'était arrêtée. Mettez les apps en pause automatiquement après 5 à 60 minutes en arrière-plan. |
| **Des alertes qui ont du sens** | Une notification quand le swap dépasse 1, 2 ou 4 Go, ou quand la mémoire reste tendue pendant une minute entière. Elle nomme l'app qui en utilise le plus. Les pics brefs sont ignorés. |
| **Disque** | Les caches que l'outil propriétaire reconstruit : Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData et prise en charge des appareils, simulateurs, caches d'apps, journaux. L'image disque de Docker est affichée avec la commande pour la réduire, jamais supprimée. |
| **Projets** | Anciens `node_modules`, `target` de Rust, `.build` de SwiftPM, virtualenvs et CocoaPods dans des projets que vous n'avez pas touchés depuis 30 à 180 jours. |
| **Gros fichiers** | Les plus gros fichiers de Downloads, Desktop, Documents, Movies, Music et Pictures, avec la date à laquelle vous avez ouvert chacun pour la dernière fois. |
| **Modèles d'IA** | Les modèles téléchargés par Ollama, Hugging Face et LM Studio, avec leur taille. Les modèles Ollama partagent des fichiers : chaque taille correspond donc à ce que libère la suppression de ce modèle précis. |
| **Désinstaller** | Choisissez une app ou déposez-en une sur la fenêtre. Les restes dans votre Library sont listés avec leur taille avant que quoi que ce soit ne soit déplacé, avec un Undo. |
| **Copy Report** | Un résumé en texte brut pour un rapport de bug : votre Mac, la pression, le swap, les plus grosses apps. Uniquement des noms d'apps et des tailles, pas de chemins de fichiers, et rien n'est envoyé nulle part. |

Aussi : lancement à l'ouverture de session, un badge dans le Dock, un raccourci global optionnel (⌥⌘B), mode clair et sombre, et Liquid Glass sous macOS 26. Les systèmes plus anciens ont un aspect matériau simple.

## Captures d'écran

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b> : rien n'est coché pour vous</sub></td>
    <td align="center"><sub><b>AI Models</b> : ce que libère la suppression de chacun</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b> : les restes sont listés avant que rien ne soit déplacé</sub></td>
    <td align="center"><sub><b>Popover de la barre des menus</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="Voir la vidéo" width="100%"></a>

## Pourquoi il est conçu ainsi

La plupart des nettoyeurs de Mac vous montrent un gros chiffre et proposent de le réduire. Ce chiffre correspond généralement à de la mémoire en cache, que macOS utilise à bon escient, et la réduire ralentit votre Mac. Boost fait volontairement le contraire.

- **Il vous dit quand il n'y a rien à faire.** Si le swap est à zéro, l'en-tête indique que votre Mac s'en sort.
- **Il explique un chiffre avant de proposer de le changer.** La mémoire en cache est affichée comme disponible, parce qu'elle l'est.
- **Rien n'est coché pour vous.** Supprimer des fichiers doit rester une décision.
- **Presque tout va à la Corbeille,** vous pouvez donc le remettre. Seuls les caches de l'onglet Disk sont supprimés, et l'écran le précise.
- **Deux couches de sécurité encadrent la suppression.** Une liste blanche de ce qui peut être analysé, et une seconde vérification du chemin résolu juste avant chaque suppression. Un lien symbolique dans un cache qui pointe vers vos documents est la manière dont des outils comme celui-ci détruisent des données, et un test construit exactement ce piège.

Le sujet est nouveau pour vous ? Les [guides](https://kernel-hunter.github.io/boost/guides/) expliquent la pression mémoire, la mémoire en cache, System Data et comment désinstaller complètement une app, avec ou sans Boost.

## FAQ

<details>
<summary><b>Free Memory fonctionne-t-il vraiment ?</b></summary>

<br>

Les outils Windows comme Mem Reduct appellent `EmptyWorkingSet`, qui permet à un processus de pousser les pages d'un autre vers le fichier d'échange. macOS n'a pas d'équivalent public, comme le montre le [code source du noyau d'Apple](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md). Cela n'aiderait pas non plus. macOS compresse la mémoire au lieu de passer tôt en swap, et lire une page compressée depuis la RAM est bien plus rapide que la relire depuis un SSD.

Boost utilise donc ce que macOS propose réellement. Il demande de la mémoire au système via l'outil `memory_pressure` d'Apple, qui incite le noyau à libérer les pages inactives et à compresser ce qu'il peut. Il compare ensuite les mesures avant et après et ne signale que ce qui a réellement cessé d'être utilisé. Il ne ferme pas d'apps, ne supprime pas de fichiers et ne demande pas de mot de passe, et il s'arrête plus tôt si le swap se met à croître.

Comptez de quelques centaines de Mo à environ un gigaoctet lors d'une exécution typique. Si votre Mac ne manque pas de mémoire, il y a peu d'inactif à rendre. Depuis la 1.7, Boost demande plus fort par défaut, car il récupère davantage. À ce niveau, macOS peut aussi fermer des processus auxiliaires inactifs en arrière-plan, comme il le fait quand la mémoire manque. Désactivez Reclaim more dans Settings pour une méthode plus douce.

</details>

<details>
<summary><b>De quelles autorisations a-t-il besoin ?</b></summary>

<br>

| Quoi | Pourquoi | Quand |
| --- | --- | --- |
| Aucune | Lire la table des processus et les statistiques mémoire, et envoyer des signaux à vos propres apps | Toujours |
| Accessibility | Voir si une app a encore une fenêtre ouverte | Seulement pour « le bouton de fermeture quitte l'app », et pour laisser tranquille une app qui vous demande encore quelque chose après Close |
| Vos dossiers | Trouver les gros fichiers dans Desktop, Documents et Downloads | macOS peut demander la première fois que vous cliquez sur Scan |
| Notifications | Les alertes de swap et de pression | Seulement si vous les activez |
| Login item | Lancer Boost à l'ouverture de session | Seulement si vous l'activez |
| Admin password | `/usr/sbin/purge` | Seulement si vous activez la purge facultative du cache disque |

Boost ne suit pas votre utilisation. Il fait deux sortes de requêtes réseau. La première est la vérification de mise à jour : il télécharge en HTTPS depuis `kernel-hunter.github.io` un petit fichier qui indique la dernière version. Il n'envoie aucun identifiant, seulement ce que tout téléchargement envoie (votre adresse IP et un User-Agent qui nomme la version de Boost). Cela arrive à l'ouverture de Boost, toutes les quelques minutes pendant qu'il tourne, et quand vous cliquez sur Check for Updates. Désactivez la vérification automatique dans Settings, sous Updates.

La seconde est un rapport de plantage. Si Boost plante ou se fige, il envoie ce qui a cassé, sa version, la version de macOS et le modèle du Mac, pour que le défaut puisse être corrigé. Pas de nom, pas de fichiers, pas de liste d'apps. Boost vous prévient avant le premier envoi, et un réglage dans Settings les arrête. Voir [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>Est-ce sans risque de mettre une app en pause ?</b></summary>

<br>

La pause envoie `SIGSTOP` à l'app et à ses processus auxiliaires, et la reprise envoie `SIGCONT`. Boost note ce qu'il a figé dans un fichier de bail et lance un petit watchdog : si Boost plante ou est tué, tout ce qu'il a figé est repris. Il ne se met jamais lui-même en pause, et une alerte peut mettre en pause les apps que vous avez cochées mais ne peut pas les fermer.

</details>

<details>
<summary><b>Est-il vraiment gratuit ?</b></summary>

<br>

Oui, et les parties qui comptent le resteront toujours. La sécurité, les mesures honnêtes et tout ce qui est déjà sorti gratuit ne passeront pas derrière un paywall. Les règles sont écrites dans [`Pro.swift`](Sources/BoostKit/Pro.swift).

La barre latérale montre aussi des écrans avec un cadenas. Ils appartiennent à Boost Pro, une app séparée encore en cours de création et pas en vente. Vous pouvez les masquer dans Settings, sous General.

</details>

<details>
<summary><b>Existe-t-il une version en ligne de commande ?</b></summary>

<br>

`boost.sh` fait le même travail sans interface, pour un raccourci clavier ou un script :

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

Les épingles créées dans l'app sont écrites dans `~/Library/Application Support/Boost/keep.txt`, et le script lit le même fichier.

</details>

## Compiler et contribuer

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

Utilisez `Scripts/test.sh` plutôt que `swift test`. Voir [CONTRIBUTING.md](CONTRIBUTING.md) pour les deux options dont il a besoin et pourquoi leurs messages d'erreur accusent la mauvaise cause. Les issues et les pull requests sont les bienvenues. Le formulaire de rapport de bug demande un Copy Report depuis le popover, ce qui facilite beaucoup la recherche des problèmes de mémoire.

Les traductions sont les bienvenues, et les corrections de locuteurs natifs aussi, par pull request. Le README en anglais fait référence.

## Licence

GPL-3.0. Voir [LICENSE](LICENSE).

<div align="center">
<br>
Créé par <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. Si Boost vous est utile, une étoile aide d'autres personnes à le trouver.
</div>
