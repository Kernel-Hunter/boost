[English](README.md) | **简体中文** | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**一款免费开源的内存与磁盘空间工具，支持 Mac 和 Windows。**<br>
它常驻菜单栏，告诉你内存到底被谁占用，可以暂停你暂时不用的应用，并找出可以放心清理的内容。它还能找出关闭终端后仍在运行的开发服务器、MCP 服务器和编程智能体。

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[官网](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[下载](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[指南](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[报告问题](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> 精简翻译。完整且以此为准的版本是英文的 [README](README.md)。

如果你看过 CleanMyMac、iStat Menus 或 AppCleaner，又不想订阅付费，Boost 涵盖了大多数人真正会用到的部分。无需账号，没有统计分析，只有检查更新和崩溃后的报告会联网，两者都可以关闭。

## 安装

| 你的电脑 | 下载 | 然后 |
| --- | --- | --- |
| **Mac**, macOS 14 或更高版本，Apple Silicon 或 Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | 打开后将 Boost 拖到“应用程序” |
| **Windows** 10 或 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | 放到固定的位置，然后打开 |

在 Windows 上，首次打开时 SmartScreen 会发出警告。点击**更多信息**，然后点击**仍要运行**。

在 Mac 上也可以使用 Homebrew：

```bash
brew install --cask kernel-hunter/boost/boost
```

也可以自己构建。耗时差不多，而且完全不会碰到 Gatekeeper：

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

需要 macOS 14 或更高版本。同一个通用二进制同时支持 Apple Silicon 和 Intel。只需 Command Line Tools 即可构建，不需要 Xcode。

### 更新

从 1.5.0 起，Boost 可以自行更新。在 Boost 菜单中选择 Check for Updates…，或者让它在打开时以及之后每五分钟检查一次。有新版本时，你会看到更新内容，点击 Install 即可。不用手动删除或下载任何东西，用 Homebrew 安装的也一样。

如果你用的是 1.4.1 或更早的版本，请先按旧方式更新一次（`brew upgrade --cask boost`，或下载新的 zip）。之后就由应用自己更新了。

<details>
<summary><b>关于签名和 Gatekeeper</b></summary>

<br>

Boost 没有经过公证，因为公证需要付费的 Apple 开发者账号。下载的 `.zip` 第一次打开时会被 Gatekeeper 拦下。Homebrew cask 会替你清除隔离标记，从源码构建则根本不会产生隔离标记，所以请用这两种方式之一。

如果你还是下载了 zip：在 macOS 14 上，右键点击应用并选择 Open。在 macOS 15 及更高版本上，先打开一次，然后进入 System Settings，Privacy & Security，点击关于 Boost 那条提示旁边的 Open Anyway。

</details>

## 功能

| | |
| --- | --- |
| **菜单栏弹出窗口** | 内存压力、简短的曲线图、swap、缓存内存和压缩内存，以及占用最多的五个应用。指向某个应用即可暂停或退出它。Free Memory 一键即可使用。 |
| **残留进程** | 查找终端或应用关闭后仍在运行的 MCP 服务器、开发服务器、编程代理和其他开发工具（界面中为 Left Running）。显示各自占用的内存、项目文件夹和命令。默认不勾选任何项，由 launchd 或 `brew services` 运行的服务不会列出。 |
| **一周的历史记录** | 七天内每分钟记录一次。可按 2 小时、24 小时或 7 天绘制图表，显示峰值、平均值，以及 Mac 进入 swap 的频率。 |
| **暂停，而不是退出** | 冻结应用及其辅助进程。不占 CPU，状态保留，恢复后从原处继续。也可以让应用在后台 5 到 60 分钟后自动暂停。 |
| **有意义的提醒** | 当 swap 超过 1、2 或 4 GB，或内存持续紧张满一分钟时发出通知，并指出占用最多的应用。短暂的峰值会被忽略。 |
| **磁盘** | 可由对应工具重新生成的缓存：Homebrew、npm、pip、Cargo、Gradle、Xcode DerivedData 和设备支持文件、模拟器、应用缓存、日志。Docker 的磁盘映像只会显示缩小它的命令，绝不会被删除。 |
| **项目** | 超过 30 到 180 天没碰过的项目里的旧 `node_modules`、Rust `target`、SwiftPM `.build`、virtualenv 和 CocoaPods。 |
| **大文件** | Downloads、Desktop、Documents、Movies、Music 和 Pictures 中最大的文件，并显示你上次打开它们的时间。 |
| **AI 模型** | Ollama、Hugging Face 和 LM Studio 下载的模型及其大小。Ollama 的模型会共享文件，所以每个大小都是删除该模型实际释放的空间。 |
| **卸载** | 选择一个应用，或把应用拖到窗口上。在移动任何东西之前，会先列出 Library 中的残留文件及其大小，并支持 Undo。 |
| **Copy Report** | 一份用于提交 bug 报告的纯文本摘要：你的 Mac、内存压力、swap、占用最大的应用。只有应用名称和大小，没有文件路径，也不会发送到任何地方。 |

另外还有：登录时启动、Dock 角标、可选的全局快捷键（⌥⌘B）、浅色和深色模式，以及 macOS 26 上的 Liquid Glass。较旧的系统使用朴素的材质外观。

## 截图

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>：不会替你勾选任何项目</sub></td>
    <td align="center"><sub><b>AI Models</b>：删除每个模型能释放多少空间</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>：移动任何东西之前先列出残留文件</sub></td>
    <td align="center"><sub><b>菜单栏弹出窗口</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="观看视频" width="100%"></a>

## 为什么这样设计

大多数 Mac 清理工具会给你看一个很大的数字，然后提议把它变小。这个数字通常是缓存内存，macOS 正在好好利用它，把它压小只会让你的 Mac 变慢。Boost 有意反其道而行。

- **没事可做时，它会直说。** 如果 swap 为零，顶部会告诉你 Mac 运转良好。
- **先解释数字，再提议改动。** 缓存内存被显示为可用内存，因为它本来就是。
- **不替你勾选任何东西。** 删除文件应该由你来决定。
- **几乎所有东西都进废纸篓，** 所以可以放回去。只有 Disk 标签页里的缓存会被直接删除，界面上也会写明这一点。
- **两层安全防护把关删除。** 一层是允许扫描内容的白名单，另一层是在每次删除前对解析后的路径再检查一次。缓存里有个指向你文档的符号链接，这正是此类工具毁掉数据的方式，而这里有一个专门构造这种陷阱的测试。

刚接触这些概念？[指南](https://kernel-hunter.github.io/boost/guides/)讲解了内存压力、缓存内存、System Data，以及如何彻底卸载一个应用（无论是否使用 Boost）。

## FAQ

<details>
<summary><b>Free Memory 真的有用吗？</b></summary>

<br>

Mem Reduct 这类 Windows 工具会调用 `EmptyWorkingSet`，让一个进程把另一个进程的页面推到页面文件里。macOS 没有对应的公开接口，[Apple 的内核源码](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md)也印证了这一点。而且就算有也没用：macOS 会优先压缩内存而不是过早使用 swap，从内存里读取压缩页面比从 SSD 读回要快得多。

所以 Boost 使用 macOS 实际提供的手段。它通过 Apple 自带的 `memory_pressure` 工具向系统请求内存，促使内核释放闲置页面并尽可能压缩。然后对比前后的读数，只报告真正不再被占用的部分。它不会关闭应用、删除文件或索要密码，一旦 swap 开始增长就会提前停止。

在一般情况下，大约能释放几百 MB 到 1 GB 左右。如果你的 Mac 并不缺内存，可释放的闲置内存就很少。从 1.7 起，Boost 默认请求得更用力，因为这样能取回更多。在这个强度下，macOS 也可能结束闲置的后台辅助进程，就像内存不足时一样。想用更温和的方式，请在 Settings 中关闭 Reclaim more。

</details>

<details>
<summary><b>它需要哪些权限？</b></summary>

<br>

| 项目 | 用途 | 何时需要 |
| --- | --- | --- |
| 无 | 读取进程表和内存统计，并向你自己的应用发送信号 | 始终 |
| Accessibility | 查看应用是否还有打开的窗口 | 仅用于“关闭按钮即退出应用”，以及在点击 Close 后不打扰仍在向你提问的应用 |
| 你的文件夹 | 在 Desktop、Documents 和 Downloads 中查找大文件 | 第一次点击 Scan 时 macOS 可能会询问 |
| Notifications | swap 和内存压力提醒 | 仅在你开启时 |
| Login item | 登录时启动 Boost | 仅在你开启时 |
| Admin password | `/usr/sbin/purge` | 仅在你开启可选的磁盘缓存清理时 |

Boost 不会跟踪你的使用方式。它有两种网络请求。第一种是检查更新：通过 HTTPS 从 `kernel-hunter.github.io` 下载一个列出最新版本的小文件。它不发送任何标识符，只有任何下载都会带的信息（你的 IP 地址，以及标明 Boost 版本的 User-Agent）。它会在 Boost 打开时、运行期间每隔几分钟，以及你点击 Check for Updates 时发生。自动检查可在 Settings 的 Updates 下关闭。

第二种是崩溃报告。如果 Boost 崩溃或卡死，它会发送出错的内容、自身版本、macOS 版本和 Mac 型号，以便修复问题。不含姓名、文件或应用列表。第一次发送前 Boost 会告诉你，也可以在 Settings 中关闭。参见 [SECURITY.md](SECURITY.md)。

</details>

<details>
<summary><b>暂停应用安全吗？</b></summary>

<br>

暂停会向应用及其辅助进程发送 `SIGSTOP`，恢复则发送 `SIGCONT`。Boost 会把它冻结的内容写入一个租约文件，并运行一个小的看门狗，所以即使 Boost 崩溃或被杀掉，它冻结的一切都会被恢复。它从不暂停自己，提醒可以暂停你勾选的应用，但不能关闭它们。

</details>

<details>
<summary><b>真的免费吗？</b></summary>

<br>

是的，而且重要的部分将一直免费。安全、诚实的读数，以及已经免费发布的功能，都不会被放到付费墙后面。规则写在 [`Pro.swift`](Sources/BoostKit/Pro.swift) 里。

侧边栏里还有带锁的界面。它们属于 Boost Pro，这是一个仍在开发、尚未发售的独立应用。你可以在 Settings 的 General 中隐藏它们。

</details>

<details>
<summary><b>有命令行版本吗？</b></summary>

<br>

`boost.sh` 可以无界面地完成同样的工作，适合配合快捷键或脚本使用：

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

在应用里固定的项目会写入 `~/Library/Application Support/Boost/keep.txt`，脚本读取的是同一个文件。

</details>

## 构建与贡献

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

请使用 `Scripts/test.sh`，而不是 `swift test`。它需要的两个参数，以及为什么它们的报错信息会指向错误的原因，请见 [CONTRIBUTING.md](CONTRIBUTING.md)。欢迎提交 issue 和 pull request。bug 报告表单会要求附上弹出窗口里的 Copy Report，这能让内存问题更容易排查。

欢迎参与翻译，也欢迎母语使用者通过 pull request 提出修正。英文 README 为准。

## 许可证

GPL-3.0。参见 [LICENSE](LICENSE)。

<div align="center">
<br>
由 <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a> 开发。如果 Boost 对你有用，点一个 star 能帮助更多人发现它。
</div>
