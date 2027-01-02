[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | **Русский** | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**Бесплатное приложение с открытым кодом для Mac и Windows: память и место на диске.**<br>
Живёт в строке меню, показывает, что на самом деле занимает оперативную память, приостанавливает приложения, которыми вы не пользуетесь, и находит то, что можно безопасно удалить. Ещё находит серверы разработки, MCP-серверы и агентов для программирования, которые продолжают работать после закрытия терминала.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Сайт](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[Скачать](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[Руководства](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[Сообщить об ошибке](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> Сокращённый перевод. Полной и основной версией остаётся английский [README](README.md).

Если вы смотрели на CleanMyMac, iStat Menus или AppCleaner, но не хотели платить за подписку, Boost закрывает то, чем люди действительно пользуются. Без учётной записи, без аналитики, а в сеть уходят только проверка обновлений и отчёт после сбоя, и то и другое можно отключить.

## Установка

| Ваш компьютер | Скачать | Затем |
| --- | --- | --- |
| **Mac**, macOS 14 или новее, Apple Silicon или Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | Откройте и перетащите Boost в «Программы» |
| **Windows** 10 или 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | Положите туда, где файл может остаться, и откройте |

В Windows при первом запуске SmartScreen покажет предупреждение. Нажмите **Подробнее**, затем **Выполнить в любом случае**.

На Mac можно также использовать Homebrew:

```bash
brew install --cask kernel-hunter/boost/boost
```

Или соберите сами. Это занимает примерно столько же времени и вообще не связано с Gatekeeper:

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

Нужна macOS 14 или новее. Один универсальный бинарный файл для Apple Silicon и Intel. Собирается с помощью Command Line Tools, так что Xcode не нужен.

### Обновление

Начиная с версии 1.5.0 Boost обновляется сам. Выберите Check for Updates… в меню Boost или пусть он проверяет при открытии и каждые пять минут. Когда выходит новая версия, вы видите, что изменилось, и нажимаете Install. Ничего не нужно удалять или скачивать вручную, и это работает так же, если вы ставили через Homebrew.

Если у вас 1.4.1 или старее, обновитесь один раз по-старому (`brew upgrade --cask boost` или скачайте новый zip). Дальше приложение справится само.

<details>
<summary><b>О подписи и Gatekeeper</b></summary>

<br>

Boost не прошёл нотаризацию, потому что для неё нужна платная учётная запись Apple Developer. Скачанный `.zip` в первый раз остановит Gatekeeper. Cask для Homebrew снимает флаг карантина за вас, а при сборке из исходников он не ставится вообще, так что используйте один из этих двух способов.

Если вы всё же скачали zip: в macOS 14 щёлкните приложение правой кнопкой и выберите Open. В macOS 15 и новее откройте его один раз, затем зайдите в System Settings, Privacy & Security и нажмите Open Anyway рядом с сообщением о Boost.

</details>

## Что он умеет

| | |
| --- | --- |
| **Всплывающее окно в строке меню** | Давление памяти, небольшой график, своп, кэшированная и сжатая память и пять приложений, которые занимают больше всего. Наведите на любое, чтобы приостановить или закрыть его. Free Memory запускается одним кликом. |
| **Оставшиеся процессы** | Находит MCP-серверы, серверы разработки, ИИ-агентов и другие инструменты, которые продолжают работать после закрытия терминала или приложения (в интерфейсе Left Running). Показывает память, папку проекта и команду каждого. Ничего не отмечено заранее, службы launchd и `brew services` не показываются. |
| **Неделя истории** | Одно измерение в минуту в течение семи дней. График за 2 часа, 24 часа или 7 дней с пиком, средним значением и тем, как часто ваш Mac уходил в своп. |
| **Приостановка вместо закрытия** | Замораживает приложение и его вспомогательные процессы. Нет нагрузки на CPU, состояние сохраняется, работа продолжается ровно с того места. Приложения можно приостанавливать автоматически после 5-60 минут в фоне. |
| **Уведомления по делу** | Уведомление, когда своп превышает 1, 2 или 4 ГБ либо память остаётся в дефиците целую минуту. В нём названо приложение, которое занимает больше всего. Кратковременные всплески игнорируются. |
| **Диск** | Кэши, которые владеющий ими инструмент пересоздаёт: Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData и поддержка устройств, симуляторы, кэши приложений, логи. Образ диска Docker показывается вместе с командой для его уменьшения и никогда не удаляется. |
| **Проекты** | Старые `node_modules`, Rust `target`, SwiftPM `.build`, virtualenv и CocoaPods в проектах, которых вы не касались от 30 до 180 дней. |
| **Большие файлы** | Самые большие файлы в Downloads, Desktop, Documents, Movies, Music и Pictures с датой, когда вы открывали каждый из них в последний раз. |
| **Модели ИИ** | Модели, скачанные Ollama, Hugging Face и LM Studio, с размерами. Модели Ollama используют общие файлы, поэтому каждый размер показывает, сколько освободится при удалении именно этой модели. |
| **Удаление приложений** | Выберите приложение или перетащите его в окно. Остатки в вашей Library перечисляются с размерами до того, как что-либо будет перемещено, с возможностью Undo. |
| **Copy Report** | Краткая сводка обычным текстом для отчёта об ошибке: ваш Mac, давление памяти, своп, самые крупные приложения. Только названия приложений и размеры, без путей к файлам, и ничего никуда не отправляется. |

Также: запуск при входе в систему, значок в Dock, необязательное глобальное сочетание клавиш (⌥⌘B), светлая и тёмная темы и Liquid Glass в macOS 26. В старых системах используется простой материал.

## Скриншоты

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: за вас ничего не отмечено</sub></td>
    <td align="center"><sub><b>AI Models</b>: сколько освободит удаление каждой модели</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: остатки перечисляются до того, как что-либо будет перемещено</sub></td>
    <td align="center"><sub><b>Всплывающее окно в строке меню</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="Смотреть видео" width="100%"></a>

## Почему он устроен именно так

Большинство чистилок для Mac показывают большое число и предлагают его уменьшить. Обычно это кэшированная память, которую macOS использует с пользой, и если её сократить, Mac станет работать медленнее. Boost намеренно делает наоборот.

- **Он говорит, когда делать нечего.** Если своп равен нулю, в заголовке написано, что Mac справляется.
- **Он объясняет значение, прежде чем предлагать его менять.** Кэшированная память показана как доступная, потому что так и есть.
- **За вас ничего не отмечено.** Удаление файлов должно быть вашим решением.
- **Почти всё отправляется в Корзину,** так что это можно вернуть. Окончательно удаляются только кэши на вкладке Disk, и экран об этом сообщает.
- **Удаление защищают два уровня безопасности.** Белый список того, что разрешено сканировать, и вторая проверка разрешённого пути непосредственно перед каждым удалением. Символическая ссылка внутри кэша, указывающая на ваши документы, именно так подобные инструменты уничтожают данные, и есть тест, который создаёт точно такую ловушку.

Только знакомитесь с темой? В [руководствах](https://kernel-hunter.github.io/boost/guides/) объясняются давление памяти, кэшированная память, System Data и как полностью удалить приложение с Boost или без него.

## FAQ

<details>
<summary><b>Работает ли Free Memory на самом деле?</b></summary>

<br>

Инструменты для Windows вроде Mem Reduct вызывают `EmptyWorkingSet`, что позволяет одному процессу вытолкнуть страницы другого в файл подкачки. В macOS публичного аналога нет, что видно по [исходному коду ядра Apple](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md). Это и не помогло бы. macOS сжимает память, а не уходит в своп раньше времени, и прочитать сжатую страницу из оперативной памяти намного быстрее, чем вернуть её с SSD.

Поэтому Boost использует то, что macOS действительно предлагает. Он запрашивает память у системы через собственную утилиту Apple `memory_pressure`, которая подталкивает ядро освободить простаивающие страницы и сжать всё, что возможно. Затем он сравнивает показания до и после и сообщает только о том, что реально перестало использоваться. Он не закрывает приложения, не удаляет файлы и не просит пароль, а если своп начинает расти, останавливается раньше.

На типичном запуске можно ожидать от нескольких сотен МБ примерно до гигабайта. Если вашему Mac хватает памяти, возвращать почти нечего. Начиная с 1.7 Boost по умолчанию запрашивает настойчивее, потому что так возвращается больше. На этом уровне macOS может также завершить простаивающие фоновые процессы, как и всегда при нехватке памяти. Чтобы действовать мягче, отключите Reclaim more в Settings.

</details>

<details>
<summary><b>Какие разрешения ему нужны?</b></summary>

<br>

| Что | Зачем | Когда |
| --- | --- | --- |
| Никаких | Чтение таблицы процессов и статистики памяти, отправка сигналов вашим собственным приложениям | Всегда |
| Accessibility | Проверка, есть ли у приложения открытое окно | Только для режима «кнопка закрытия завершает приложение» и чтобы не трогать приложение, которое после Close ещё о чём-то спрашивает |
| Ваши папки | Поиск больших файлов в Desktop, Documents и Downloads | macOS может спросить, когда вы впервые нажмёте Scan |
| Notifications | Уведомления о свопе и давлении памяти | Только если вы их включите |
| Login item | Запуск Boost при входе в систему | Только если вы это включите |
| Admin password | `/usr/sbin/purge` | Только если вы включите необязательную очистку дискового кэша |

Boost не отслеживает, как вы им пользуетесь. Он делает сетевые запросы двух видов. Первый это проверка обновлений: он по HTTPS скачивает с `kernel-hunter.github.io` небольшой файл со списком последней версии. Он не отправляет идентификаторов, только то, что отправляет любая загрузка (ваш IP-адрес и User-Agent с версией Boost). Это происходит при открытии Boost, каждые несколько минут, пока он работает, и когда вы нажимаете Check for Updates. Автоматическая проверка отключается в Settings, в разделе Updates.

Второй это отчёт о сбое. Если Boost аварийно закрылся или завис, он отправляет, что сломалось, свою версию, версию macOS и модель Mac, чтобы ошибку можно было исправить. Без имени, без файлов, без списка приложений. Перед первым отчётом Boost предупреждает, а переключатель в Settings их отключает. См. [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>Безопасно ли приостанавливать приложение?</b></summary>

<br>

При приостановке приложению и его вспомогательным процессам отправляется `SIGSTOP`, а при возобновлении `SIGCONT`. Boost записывает, что он заморозил, в файл аренды и запускает небольшой сторожевой процесс, поэтому, если Boost упадёт или будет завершён принудительно, всё, что он заморозил, будет возобновлено. Он никогда не приостанавливает сам себя, а уведомление может приостановить отмеченные вами приложения, но не может их закрыть.

</details>

<details>
<summary><b>Он правда бесплатный?</b></summary>

<br>

Да, и важные части всегда будут бесплатными. Безопасность, честные показания и всё, что уже вышло бесплатным, не уйдут за платный доступ. Правила записаны в [`Pro.swift`](Sources/BoostKit/Pro.swift).

В боковой панели есть и экраны с замком. Они относятся к Boost Pro, отдельному приложению, которое ещё создаётся и не продаётся. Их можно скрыть в Settings, в разделе General.

</details>

<details>
<summary><b>Есть ли версия для командной строки?</b></summary>

<br>

`boost.sh` выполняет ту же работу без интерфейса, для горячей клавиши или скрипта:

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

Закрепления, сделанные в приложении, записываются в `~/Library/Application Support/Boost/keep.txt`, и скрипт читает тот же файл.

</details>

## Сборка и участие в проекте

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

Используйте `Scripts/test.sh`, а не `swift test`. В [CONTRIBUTING.md](CONTRIBUTING.md) описано, какие два флага ему нужны и почему сообщения об ошибках указывают не на ту причину. Issues и pull request приветствуются. Форма отчёта об ошибке просит приложить Copy Report из всплывающего окна, это сильно упрощает поиск проблем с памятью.

Переводы приветствуются, как и исправления от носителей языка через pull request. Источником остаётся английский README.

## Лицензия

GPL-3.0. См. [LICENSE](LICENSE).

<div align="center">
<br>
Автор: <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. Если Boost оказался вам полезен, звезда поможет другим людям его найти.
</div>
