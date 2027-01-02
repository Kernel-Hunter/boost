[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | **Deutsch** | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**Eine kostenlose Open-Source-App für Mac und Windows, für Arbeitsspeicher und Speicherplatz.**<br>
Sie sitzt in der Menüleiste, zeigt, was deinen RAM wirklich belegt, pausiert Apps, die du gerade nicht brauchst, und findet, was sich gefahrlos löschen lässt. Außerdem findet sie Entwicklungsserver, MCP-Server und Coding-Agents, die nach dem Schließen des Terminals weiterlaufen.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Website](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[Download](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[Anleitungen](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[Fehler melden](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> Gekürzte Übersetzung. Die vollständige und maßgebliche Fassung ist die englische [README](README.md).

Wenn du dir CleanMyMac, iStat Menus oder AppCleaner angesehen hast, aber kein Abo wolltest, deckt Boost die Teile ab, die die meisten wirklich nutzen. Kein Konto, keine Analytics, und nur zwei Dinge gehen ins Netz, beide abschaltbar: die Update-Prüfung und ein Bericht nach einem Absturz.

## Installation

| Dein Computer | Download | Danach |
| --- | --- | --- |
| **Mac**, macOS 14 oder neuer, Apple Silicon oder Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | Öffnen und Boost in den Ordner „Programme“ ziehen |
| **Windows** 10 oder 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | An einen festen Ort legen und öffnen |

Unter Windows warnt SmartScreen beim ersten Mal. Wähle **Weitere Informationen** und dann **Trotzdem ausführen**.

Auf dem Mac geht es auch mit Homebrew:

```bash
brew install --cask kernel-hunter/boost/boost
```

Oder baue es selbst. Das dauert ungefähr genauso lang und kommt ganz ohne Gatekeeper aus:

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

Benötigt macOS 14 oder neuer. Ein universelles Binary für Apple Silicon und Intel. Es lässt sich mit den Command Line Tools bauen, Xcode ist also nicht nötig.

### Aktualisieren

Ab 1.5.0 aktualisiert sich Boost selbst. Wähle im Boost-Menü Check for Updates… oder lass es beim Öffnen und danach alle fünf Minuten prüfen. Wenn eine neue Version erscheint, siehst du, was sich geändert hat, und klickst auf Install. Du musst nichts von Hand löschen oder herunterladen, und das funktioniert genauso, wenn du Boost mit Homebrew installiert hast.

Wenn du 1.4.1 oder älter hast, aktualisiere einmal auf dem alten Weg (`brew upgrade --cask boost` oder die neue zip herunterladen). Danach erledigt das die App.

<details>
<summary><b>Zu Signierung und Gatekeeper</b></summary>

<br>

Boost ist nicht notarisiert, weil dafür ein kostenpflichtiger Apple-Developer-Account nötig ist. Eine heruntergeladene `.zip` wird beim ersten Mal von Gatekeeper blockiert. Der Homebrew-Cask entfernt das Quarantäne-Flag für dich, und beim Bauen aus dem Quellcode wird es gar nicht erst gesetzt, nutze also einen dieser beiden Wege.

Falls du die zip trotzdem heruntergeladen hast: Klicke unter macOS 14 mit der rechten Maustaste auf die App und wähle Open. Öffne sie unter macOS 15 und neuer einmal, gehe dann zu System Settings, Privacy & Security und klicke neben der Meldung zu Boost auf Open Anyway.

</details>

## Was es kann

| | |
| --- | --- |
| **Popover in der Menüleiste** | Speicherdruck, ein kurzer Verlauf, Swap, gecachter und komprimierter Speicher und die fünf Apps mit dem höchsten Verbrauch. Zeige auf eine, um sie zu pausieren oder zu beenden. Free Memory ist einen Klick entfernt. |
| **Verwaiste Prozesse** | Findet MCP-Server, Dev-Server, Coding-Agenten und andere Werkzeuge, die nach dem Schließen von Terminal oder App weiterlaufen (in der App Left Running). Zeigt Speicher, Projektordner und Befehl. Nichts ist vorausgewählt, Dienste von launchd oder `brew services` werden nicht aufgeführt. |
| **Eine Woche Verlauf** | Eine Messung pro Minute, sieben Tage lang. Als Diagramm über 2 Stunden, 24 Stunden oder 7 Tage, mit Spitzenwert, Durchschnitt und der Häufigkeit, mit der dein Mac in den Swap ging. |
| **Pausieren statt beenden** | Friert eine App und ihre Hilfsprozesse ein. Keine CPU-Last, der Zustand bleibt erhalten, und es geht genau dort weiter, wo es stand. Apps lassen sich nach 5 bis 60 Minuten im Hintergrund automatisch pausieren. |
| **Hinweise, die etwas bedeuten** | Eine Benachrichtigung, wenn der Swap 1, 2 oder 4 GB überschreitet oder der Speicher eine volle Minute lang knapp bleibt. Sie nennt die App mit dem höchsten Verbrauch. Kurze Spitzen werden ignoriert. |
| **Festplatte** | Caches, die das jeweilige Werkzeug neu aufbaut: Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData und Gerätesupport, Simulatoren, App-Caches, Logs. Das Docker-Festplattenabbild wird mit dem Befehl zum Verkleinern angezeigt und nie gelöscht. |
| **Projekte** | Alte `node_modules`, Rust-`target`, SwiftPM-`.build`, Virtualenvs und CocoaPods in Projekten, die du seit 30 bis 180 Tagen nicht angefasst hast. |
| **Große Dateien** | Die größten Dateien in Downloads, Desktop, Documents, Movies, Music und Pictures, jeweils mit dem Zeitpunkt, an dem du sie zuletzt geöffnet hast. |
| **KI-Modelle** | Modelle, die Ollama, Hugging Face und LM Studio heruntergeladen haben, mit Größen. Ollama-Modelle teilen sich Dateien, deshalb zeigt jede Größe, was das Entfernen genau dieses Modells freigibt. |
| **Deinstallieren** | Wähle eine App oder ziehe eine auf das Fenster. Überreste in deiner Library werden mit Größen aufgelistet, bevor etwas verschoben wird, mit Undo. |
| **Copy Report** | Eine Zusammenfassung als reiner Text für einen Fehlerbericht: dein Mac, Speicherdruck, Swap, größte Apps. Nur App-Namen und Größen, keine Dateipfade, und nichts wird irgendwohin gesendet. |

Außerdem: Start beim Anmelden, ein Dock-Badge, ein optionales globales Tastenkürzel (⌥⌘B), heller und dunkler Modus und Liquid Glass unter macOS 26. Ältere Systeme bekommen ein schlichtes Material-Aussehen.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: nichts ist vorausgewählt</sub></td>
    <td align="center"><sub><b>AI Models</b>: was das Entfernen jedes Modells freigibt</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: Überreste werden aufgelistet, bevor etwas verschoben wird</sub></td>
    <td align="center"><sub><b>Popover in der Menüleiste</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="Video ansehen" width="100%"></a>

## Warum es so gebaut ist

Die meisten Mac-Reiniger zeigen dir eine große Zahl und bieten an, sie kleiner zu machen. Die Zahl ist meist gecachter Speicher, den macOS sinnvoll nutzt, und ihn zu verkleinern macht deinen Mac langsamer. Boost macht bewusst das Gegenteil.

- **Es sagt dir, wenn es nichts zu tun gibt.** Wenn der Swap bei null liegt, steht in der Kopfzeile, dass dein Mac zurechtkommt.
- **Es erklärt einen Wert, bevor es anbietet, ihn zu ändern.** Gecachter Speicher wird als verfügbar angezeigt, weil er es ist.
- **Nichts ist für dich vorausgewählt.** Dateien zu entfernen sollte eine bewusste Entscheidung sein.
- **Fast alles landet im Papierkorb,** du kannst es also zurücklegen. Nur die Caches im Tab Disk werden gelöscht, und der Bildschirm sagt das auch.
- **Zwei Sicherheitsebenen schützen das Löschen.** Eine Positivliste dessen, was gescannt werden darf, und eine zweite Prüfung des aufgelösten Pfads unmittelbar vor jedem Entfernen. Ein Symlink in einem Cache, der auf deine Dokumente zeigt, ist die Art, wie solche Werkzeuge Daten zerstören, und es gibt einen Test, der genau diese Falle baut.

Neu im Thema? Die [Anleitungen](https://kernel-hunter.github.io/boost/guides/) erklären Speicherdruck, gecachten Speicher, System Data und wie man eine App vollständig deinstalliert, mit oder ohne Boost.

## FAQ

<details>
<summary><b>Funktioniert Free Memory wirklich?</b></summary>

<br>

Windows-Werkzeuge wie Mem Reduct rufen `EmptyWorkingSet` auf, wodurch ein Prozess die Seiten eines anderen in die Auslagerungsdatei verdrängen kann. macOS hat dafür kein öffentliches Gegenstück, wie [Apples Kernel-Quellcode](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md) zeigt. Es würde auch nichts bringen. macOS komprimiert Speicher, statt früh auszulagern, und eine komprimierte Seite aus dem RAM zu lesen ist viel schneller, als sie von einer SSD zurückzuholen.

Boost nutzt deshalb, was macOS tatsächlich anbietet. Es fordert über Apples eigenes Werkzeug `memory_pressure` Speicher vom System an, was den Kernel dazu bringt, ungenutzte Seiten freizugeben und zu komprimieren, was geht. Dann vergleicht es die Werte vorher und nachher und meldet nur, was wirklich nicht mehr belegt ist. Es beendet keine Apps, löscht keine Dateien und fragt nicht nach einem Passwort, und es bricht früh ab, wenn der Swap zu wachsen beginnt.

Bei einem typischen Durchlauf sind einige hundert MB bis etwa ein Gigabyte zu erwarten. Wenn deinem Mac der Speicher nicht knapp ist, liegt wenig Ungenutztes zum Zurückgeben herum. Seit 1.7 fordert Boost standardmäßig stärker an, weil es so mehr zurückholt. Dabei kann macOS auch untätige Hintergrundhelfer beenden, wie immer, wenn der Speicher ausgeht. Für den sanfteren Weg schalte Reclaim more in Settings aus.

</details>

<details>
<summary><b>Welche Berechtigungen braucht es?</b></summary>

<br>

| Was | Wofür | Wann |
| --- | --- | --- |
| Keine | Prozesstabelle und Speicherstatistik lesen und Signale an deine eigenen Apps senden | Immer |
| Accessibility | Sehen, ob eine App noch ein Fenster offen hat | Nur für „Schließen-Button beendet die App“ und um eine App in Ruhe zu lassen, die nach Close noch etwas fragt |
| Deine Ordner | Große Dateien in Desktop, Documents und Downloads finden | macOS fragt eventuell, wenn du zum ersten Mal auf Scan klickst |
| Notifications | Die Swap- und Speicherdruck-Hinweise | Nur wenn du sie einschaltest |
| Login item | Boost beim Anmelden starten | Nur wenn du es einschaltest |
| Admin password | `/usr/sbin/purge` | Nur wenn du das optionale Leeren des Festplatten-Caches einschaltest |

Boost verfolgt nicht, wie du es benutzt. Es stellt zwei Arten von Netzwerkanfragen. Die erste ist die Update-Prüfung: Es lädt per HTTPS eine kleine Datei mit der neuesten Version von `kernel-hunter.github.io` herunter. Es sendet keine Kennungen, nur das, was jeder Download sendet (deine IP-Adresse und einen User-Agent mit der Boost-Version). Das geschieht beim Öffnen von Boost, alle paar Minuten, während es läuft, und wenn du auf Check for Updates klickst. Die automatische Prüfung ist abschaltbar in Settings unter Updates.

Die zweite ist ein Absturzbericht. Wenn Boost abstürzt oder hängt, sendet es, was kaputtging, die eigene Version, die macOS-Version und das Mac-Modell, damit der Fehler behoben werden kann. Kein Name, keine Dateien, keine Liste der Apps. Boost sagt vor dem ersten Bericht Bescheid, und ein Schalter in Settings stoppt sie. Siehe [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>Ist es sicher, eine App zu pausieren?</b></summary>

<br>

Pausieren sendet der App und ihren Hilfsprozessen `SIGSTOP`, Fortsetzen sendet `SIGCONT`. Boost schreibt auf, was es eingefroren hat, in eine Lease-Datei und führt einen kleinen Watchdog aus. Stürzt Boost ab oder wird es beendet, wird alles Eingefrorene fortgesetzt. Es pausiert sich nie selbst, und ein Hinweis kann Apps pausieren, die du angehakt hast, aber nicht schließen.

</details>

<details>
<summary><b>Ist es wirklich kostenlos?</b></summary>

<br>

Ja, und die Teile, auf die es ankommt, bleiben es. Sicherheit, ehrliche Messwerte und alles, was bereits kostenlos erschienen ist, wandern nicht hinter eine Paywall. Die Regeln stehen in [`Pro.swift`](Sources/BoostKit/Pro.swift).

Die Seitenleiste zeigt auch Bildschirme mit einem Schloss. Sie gehören zu Boost Pro, einer eigenen App, die noch entsteht und nicht verkauft wird. In Settings unter General lassen sie sich ausblenden.

</details>

<details>
<summary><b>Gibt es eine Kommandozeilenversion?</b></summary>

<br>

`boost.sh` erledigt dieselbe Arbeit ohne Oberfläche, für ein Tastenkürzel oder ein Skript:

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

In der App gesetzte Pins werden nach `~/Library/Application Support/Boost/keep.txt` geschrieben, und das Skript liest dieselbe Datei.

</details>

## Bauen und mitmachen

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

Nutze `Scripts/test.sh` statt `swift test`. In [CONTRIBUTING.md](CONTRIBUTING.md) steht, welche zwei Flags es braucht und warum deren Fehlermeldungen auf die falsche Ursache zeigen. Issues und Pull Requests sind willkommen. Das Formular für Fehlerberichte bittet um einen Copy Report aus dem Popover, was die Suche nach Speicherproblemen deutlich erleichtert.

Übersetzungen sind willkommen, und Korrekturen von Muttersprachlern per Pull Request ebenfalls. Die englische README ist die Quelle.

## Lizenz

GPL-3.0. Siehe [LICENSE](LICENSE).

<div align="center">
<br>
Entwickelt von <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. Wenn Boost dir nützt, hilft ein Stern anderen, es zu finden.
</div>
