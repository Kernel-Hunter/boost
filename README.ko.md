[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | **한국어** | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**메모리와 디스크 공간을 위한 Mac 및 Windows용 무료 오픈 소스 앱.**<br>
메뉴 막대에 상주하면서 RAM을 실제로 쓰는 것이 무엇인지 보여 주고, 쓰지 않는 앱을 일시 정지하고, 안전하게 지울 수 있는 것을 찾아 줍니다. 터미널을 닫은 뒤에도 계속 실행 중인 개발 서버, MCP 서버, 코딩 에이전트도 찾아 줍니다.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[웹사이트](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[다운로드](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[가이드](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[버그 신고](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> 요약 번역본입니다. 전체 내용과 기준이 되는 문서는 영어 [README](README.md)입니다.

CleanMyMac, iStat Menus, AppCleaner를 살펴봤지만 구독은 원하지 않았다면, Boost가 대부분의 사람이 실제로 쓰는 기능을 다룹니다. 계정도, 분석 도구도 없고, 네트워크로 보내는 것은 업데이트 확인과 충돌 후 보고서뿐이며 둘 다 끌 수 있습니다.

## 설치

| 사용 중인 컴퓨터 | 다운로드 | 그다음 |
| --- | --- | --- |
| **Mac**, macOS 14 이상, Apple Silicon 또는 Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | 열어서 Boost를 응용 프로그램으로 끌어다 놓습니다 |
| **Windows** 10 또는 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | 계속 둘 수 있는 곳에 놓고 엽니다 |

Windows에서는 처음에 SmartScreen 경고가 나옵니다. **추가 정보**를 누른 다음 **실행**을 누르세요.

Mac에서는 Homebrew도 쓸 수 있습니다.

```bash
brew install --cask kernel-hunter/boost/boost
```

직접 빌드할 수도 있습니다. 시간은 비슷하게 걸리고 Gatekeeper가 전혀 관여하지 않습니다.

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

macOS 14 이상이 필요합니다. Apple Silicon과 Intel을 모두 지원하는 유니버설 바이너리 하나입니다. Command Line Tools만으로 빌드되므로 Xcode는 필요 없습니다.

### 업데이트

1.5.0부터 Boost는 스스로 업데이트합니다. Boost 메뉴에서 Check for Updates…를 선택하거나, 열 때와 그 뒤 5분마다 자동으로 확인하게 두면 됩니다. 새 버전이 나오면 바뀐 내용이 표시되고 Install을 누르면 됩니다. 직접 지우거나 내려받을 것이 없으며, Homebrew로 설치했어도 똑같이 동작합니다.

1.4.1 이하 버전이라면 예전 방식으로 한 번만 업데이트하세요(`brew upgrade --cask boost` 또는 새 zip 다운로드). 그 뒤로는 앱이 알아서 합니다.

<details>
<summary><b>서명과 Gatekeeper에 대해</b></summary>

<br>

Boost는 공증(notarization)을 받지 않았습니다. 공증에는 유료 Apple Developer 계정이 필요하기 때문입니다. 내려받은 `.zip`은 처음 열 때 Gatekeeper에 막힙니다. Homebrew cask는 격리 플래그를 대신 지워 주고, 소스에서 빌드하면 애초에 격리 플래그가 붙지 않으므로 둘 중 하나를 사용하세요.

그래도 zip을 내려받았다면, macOS 14에서는 앱을 우클릭하고 Open을 선택하세요. macOS 15 이상에서는 한 번 열어 본 뒤 System Settings, Privacy & Security로 가서 Boost에 관한 메시지 옆의 Open Anyway를 누르세요.

</details>

## 기능

| | |
| --- | --- |
| **메뉴 막대 팝오버** | 메모리 압력, 짧은 그래프, 스왑, 캐시된 메모리와 압축 메모리, 가장 많이 쓰는 앱 다섯 개. 앱에 포인터를 올리면 일시 정지하거나 종료할 수 있습니다. Free Memory도 한 번의 클릭이면 됩니다. |
| **남은 프로세스** | 터미널이나 앱을 닫은 뒤에도 실행 중인 MCP 서버, 개발 서버, 코딩 에이전트 등의 개발 도구를 찾습니다(화면 이름은 Left Running). 각각의 메모리, 프로젝트 폴더, 명령을 보여 줍니다. 직접 선택하기 전에는 아무것도 선택되지 않으며 launchd나 `brew services`의 서비스는 표시되지 않습니다. |
| **일주일치 기록** | 7일 동안 1분에 한 번씩 기록합니다. 2시간, 24시간, 7일 단위로 차트를 볼 수 있으며, 최고치, 평균, Mac이 스왑에 들어간 빈도를 보여 줍니다. |
| **종료가 아니라 일시 정지** | 앱과 헬퍼를 얼립니다. CPU를 쓰지 않고, 상태는 그대로 유지되며, 멈췄던 바로 그 자리에서 다시 시작합니다. 백그라운드에서 5분에서 60분이 지난 앱을 자동으로 일시 정지할 수도 있습니다. |
| **의미 있는 알림** | 스왑이 1, 2, 4 GB를 넘거나 메모리 부족이 꼬박 1분 동안 이어지면 알려 줍니다. 가장 많이 쓰는 앱의 이름도 알려 줍니다. 잠깐의 급증은 무시합니다. |
| **디스크** | 원래 도구가 다시 만들 수 있는 캐시: Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData와 기기 지원 파일, 시뮬레이터, 앱 캐시, 로그. Docker의 디스크 이미지는 줄이는 명령과 함께 보여 줄 뿐 삭제하지 않습니다. |
| **프로젝트** | 30일에서 180일 동안 손대지 않은 프로젝트의 오래된 `node_modules`, Rust `target`, SwiftPM `.build`, virtualenv, CocoaPods. |
| **큰 파일** | Downloads, Desktop, Documents, Movies, Music, Pictures에서 가장 큰 파일을 마지막으로 연 시점과 함께 보여 줍니다. |
| **AI 모델** | Ollama, Hugging Face, LM Studio가 내려받은 모델을 크기와 함께 보여 줍니다. Ollama 모델은 파일을 공유하므로, 각 크기는 그 모델 하나를 지웠을 때 확보되는 용량입니다. |
| **제거** | 앱을 고르거나 창에 끌어다 놓습니다. Library에 남은 파일은 무엇이든 옮기기 전에 크기와 함께 나열되며, Undo가 있습니다. |
| **Copy Report** | 버그 신고에 쓸 일반 텍스트 요약: 사용 중인 Mac, 압력, 스왑, 가장 큰 앱. 앱 이름과 크기만 담기고 파일 경로는 없으며, 어디로도 전송되지 않습니다. |

그 밖에 로그인 시 시작, Dock 배지, 선택 사항인 전역 단축키(⌥⌘B), 라이트 모드와 다크 모드, macOS 26의 Liquid Glass가 있습니다. 오래된 시스템에서는 단순한 머티리얼 모양을 씁니다.

## 스크린샷

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: 선택 표시가 미리 되어 있지 않습니다</sub></td>
    <td align="center"><sub><b>AI Models</b>: 각 모델을 지웠을 때 확보되는 용량</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: 무엇이든 옮기기 전에 남은 파일을 나열</sub></td>
    <td align="center"><sub><b>메뉴 막대 팝오버</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="동영상 보기" width="100%"></a>

## 이렇게 만든 이유

대부분의 Mac 클리너는 큰 숫자를 보여 주고 그걸 줄여 주겠다고 제안합니다. 그 숫자는 대개 캐시된 메모리이고, macOS가 잘 활용하고 있는 것입니다. 그걸 줄이면 Mac이 오히려 느려집니다. Boost는 일부러 반대로 합니다.

- **할 일이 없으면 없다고 말합니다.** 스왑이 0이면 헤더에 Mac이 잘 버티고 있다고 표시됩니다.
- **수치를 바꾸자고 하기 전에 먼저 설명합니다.** 캐시된 메모리는 실제로 그렇기 때문에 사용 가능한 메모리로 표시됩니다.
- **미리 선택해 두는 것은 없습니다.** 파일을 지우는 일은 직접 결정해야 합니다.
- **거의 모든 것이 휴지통으로 갑니다.** 그래서 되돌릴 수 있습니다. Disk 탭의 캐시만 삭제되며, 화면에도 그렇게 표시됩니다.
- **삭제는 두 겹의 안전장치가 지킵니다.** 스캔해도 되는 대상의 허용 목록, 그리고 각 삭제 직전에 확정된 경로를 다시 확인하는 검사입니다. 캐시 안에서 문서를 가리키는 심볼릭 링크는 이런 도구가 데이터를 날려 버리는 대표적인 원인이며, 바로 그런 함정을 만드는 테스트가 있습니다.

이 주제가 처음이라면 [가이드](https://kernel-hunter.github.io/boost/guides/)에서 메모리 압력, 캐시된 메모리, System Data, 그리고 Boost를 쓰든 쓰지 않든 앱을 완전히 제거하는 방법을 설명합니다.

## FAQ

<details>
<summary><b>Free Memory는 실제로 효과가 있나요?</b></summary>

<br>

Mem Reduct 같은 Windows 도구는 `EmptyWorkingSet`을 호출해 한 프로세스가 다른 프로세스의 페이지를 페이지 파일로 밀어내게 합니다. macOS에는 이에 해당하는 공개 API가 없으며, [Apple의 커널 소스](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md)에서도 그렇게 확인됩니다. 있더라도 도움이 되지 않습니다. macOS는 일찍 스왑하는 대신 메모리를 압축하고, 압축된 페이지를 RAM에서 읽는 것이 SSD에서 다시 읽어 오는 것보다 훨씬 빠르기 때문입니다.

그래서 Boost는 macOS가 실제로 제공하는 수단을 씁니다. Apple 자체의 `memory_pressure` 도구로 시스템에 메모리를 요청해, 커널이 유휴 페이지를 풀고 가능한 것을 압축하도록 유도합니다. 그런 다음 전후 측정값을 비교해서 실제로 사용이 멈춘 양만 보고합니다. 앱을 닫거나 파일을 지우거나 암호를 묻지 않으며, 스왑이 늘어나기 시작하면 일찍 멈춥니다.

일반적으로 실행하면 수백 MB에서 1 GB 정도를 기대할 수 있습니다. Mac의 메모리가 부족하지 않다면 돌려줄 유휴 메모리가 별로 없습니다. 1.7부터 Boost는 더 많이 되찾기 위해 기본으로 더 세게 요청합니다. 이때 macOS는 메모리가 부족할 때처럼 쓰이지 않는 백그라운드 보조 프로세스를 종료할 수도 있습니다. 더 부드러운 방식을 원하면 Settings에서 Reclaim more를 끄세요.

</details>

<details>
<summary><b>어떤 권한이 필요한가요?</b></summary>

<br>

| 항목 | 이유 | 시점 |
| --- | --- | --- |
| 없음 | 프로세스 테이블과 메모리 통계를 읽고, 사용자의 앱에 시그널을 보냄 | 항상 |
| Accessibility | 앱에 아직 열린 창이 있는지 확인 | “닫기 버튼으로 앱 종료”를 쓸 때와, Close 뒤에도 아직 무언가를 묻고 있는 앱을 그대로 두기 위해서만 |
| 내 폴더 | Desktop, Documents, Downloads에서 큰 파일 찾기 | 처음 Scan을 누를 때 macOS가 물어볼 수 있음 |
| Notifications | 스왑과 메모리 압력 알림 | 켠 경우에만 |
| Login item | 로그인 시 Boost 시작 | 켠 경우에만 |
| Admin password | `/usr/sbin/purge` | 선택 사항인 디스크 캐시 비우기를 켠 경우에만 |

Boost는 사용 방식을 추적하지 않습니다. 네트워크 요청은 두 가지입니다. 첫 번째는 업데이트 확인입니다. 최신 버전을 적은 작은 파일을 HTTPS로 `kernel-hunter.github.io`에서 내려받습니다. 식별자는 보내지 않으며, 어떤 다운로드에서든 전달되는 정보(IP 주소, 그리고 Boost 버전을 밝히는 User-Agent)만 전달됩니다. Boost를 열 때, 실행 중 몇 분마다, 그리고 Check for Updates를 눌렀을 때 일어납니다. 자동 확인은 Settings의 Updates에서 끌 수 있습니다.

두 번째는 충돌 보고서입니다. Boost가 충돌하거나 멈추면 문제를 고칠 수 있도록 무엇이 고장 났는지, Boost 버전, macOS 버전, Mac 모델을 보냅니다. 이름, 파일, 앱 목록은 보내지 않습니다. 첫 보고서 전에 Boost가 알려 주며, Settings의 스위치로 끌 수 있습니다. [SECURITY.md](SECURITY.md)를 참고하세요.

</details>

<details>
<summary><b>앱을 일시 정지해도 안전한가요?</b></summary>

<br>

일시 정지는 앱과 헬퍼에 `SIGSTOP`을 보내고, 재개는 `SIGCONT`를 보냅니다. Boost는 얼린 대상을 리스 파일에 기록하고 작은 워치독을 실행하므로, Boost가 충돌하거나 강제 종료되어도 얼려 둔 것은 모두 재개됩니다. 자기 자신은 절대 일시 정지하지 않으며, 알림은 선택해 둔 앱을 일시 정지할 수는 있지만 닫지는 못합니다.

</details>

<details>
<summary><b>정말 무료인가요?</b></summary>

<br>

네. 중요한 부분은 앞으로도 계속 무료입니다. 안전성, 정직한 수치, 이미 무료로 공개된 기능은 유료 장벽 뒤로 가지 않습니다. 규칙은 [`Pro.swift`](Sources/BoostKit/Pro.swift)에 적혀 있습니다.

사이드바에는 자물쇠가 달린 화면도 있습니다. 아직 만드는 중이고 판매하지 않는 별도의 앱 Boost Pro의 화면입니다. Settings의 General에서 숨길 수 있습니다.

</details>

<details>
<summary><b>명령줄 버전이 있나요?</b></summary>

<br>

`boost.sh`는 같은 일을 화면 없이 해 주며, 단축키나 스크립트에서 쓸 수 있습니다.

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

앱에서 고정한 항목은 `~/Library/Application Support/Boost/keep.txt`에 기록되고, 스크립트도 같은 파일을 읽습니다.

</details>

## 빌드와 기여

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

`swift test` 대신 `Scripts/test.sh`를 사용하세요. 필요한 두 가지 플래그와, 그 오류 메시지가 엉뚱한 원인을 가리키는 이유는 [CONTRIBUTING.md](CONTRIBUTING.md)에 있습니다. 이슈와 풀 리퀘스트를 환영합니다. 버그 신고 양식은 팝오버의 Copy Report를 첨부하도록 요청하며, 그러면 메모리 문제를 훨씬 쉽게 추적할 수 있습니다.

번역을 환영하며, 원어민의 수정도 풀 리퀘스트로 환영합니다. 기준이 되는 문서는 영어 README입니다.

## 라이선스

GPL-3.0. [LICENSE](LICENSE)를 참고하세요.

<div align="center">
<br>
<a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>가 만들었습니다. Boost가 도움이 되었다면 star를 눌러 주세요. 다른 사람들이 찾는 데 도움이 됩니다.
</div>
