[English](README.md) | [简体中文](README.zh-CN.md) | **日本語** | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**メモリとディスク容量のための、Mac と Windows 向けの無料オープンソースアプリ。**<br>
メニューバーに常駐し、RAM を本当に使っているものを示し、使っていないアプリを一時停止し、安全に削除できるものを見つけます。ターミナルを閉じたあとも動き続けている開発サーバー、MCP サーバー、コーディングエージェントも見つけます。

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Web サイト](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[ダウンロード](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[ガイド](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[バグを報告](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> 抄訳です。完全で正式な内容は英語版の [README](README.md) です。

CleanMyMac、iStat Menus、AppCleaner を検討したものの、サブスクリプションは避けたい。そんな方に、Boost は多くの人が実際に使う部分をひととおり提供します。アカウントは不要で、解析ツールもなく、通信するのはアップデート確認と、クラッシュ後のレポートだけで、どちらもオフにできます。

## インストール

| お使いのコンピュータ | ダウンロード | そのあと |
| --- | --- | --- |
| **Mac**, macOS 14 以降、Apple Silicon または Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | 開いて Boost を「アプリケーション」にドラッグします |
| **Windows** 10 または 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | 置いておける場所に移して開きます |

Windows では初回に SmartScreen の警告が出ます。**詳細情報**を選び、**実行**を選んでください。

Mac では Homebrew も使えます。

```bash
brew install --cask kernel-hunter/boost/boost
```

自分でビルドすることもできます。かかる時間は同じ程度で、Gatekeeper は一切関わりません。

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

macOS 14 以降が必要です。Apple Silicon と Intel の両方に対応するユニバーサルバイナリです。Command Line Tools でビルドできるため、Xcode は不要です。

### アップデート

1.5.0 以降、Boost は自分で更新します。Boost メニューの Check for Updates… を選ぶか、起動時と 5 分ごとの自動確認に任せてください。新しいバージョンが出ると変更内容が表示されるので、Install をクリックするだけです。手動で削除したりダウンロードしたりする必要はなく、Homebrew でインストールした場合も同じです。

1.4.1 以前をお使いの場合は、一度だけ従来の方法で更新してください（`brew upgrade --cask boost`、または新しい zip のダウンロード）。以降はアプリが自分で行います。

<details>
<summary><b>署名と Gatekeeper について</b></summary>

<br>

Boost は公証（notarization）を受けていません。公証には有料の Apple Developer アカウントが必要なためです。ダウンロードした `.zip` は、初回に Gatekeeper に止められます。Homebrew の cask は隔離フラグを解除してくれますし、ソースからのビルドでは最初から隔離フラグが付かないので、このどちらかを使ってください。

それでも zip をダウンロードした場合は、macOS 14 ではアプリを右クリックして Open を選びます。macOS 15 以降では、一度開いてから System Settings、Privacy & Security の順に進み、Boost に関するメッセージの横にある Open Anyway をクリックします。

</details>

## 機能

| | |
| --- | --- |
| **メニューバーのポップオーバー** | メモリプレッシャー、短いグラフ、スワップ、キャッシュ済みメモリと圧縮メモリ、使用量の多い上位 5 つのアプリ。アプリにポインタを合わせると、一時停止や終了ができます。Free Memory もワンクリックです。 |
| **残ったプロセス** | ターミナルやアプリを閉じた後も動き続ける MCP サーバー、開発サーバー、コーディングエージェントなどを見つけます（画面上は Left Running）。使用メモリ、プロジェクトフォルダ、コマンドを表示します。チェックするまで何も選択されず、launchd や `brew services` のサービスは表示されません。 |
| **1 週間分の履歴** | 7 日間、1 分ごとに 1 回記録します。2 時間、24 時間、7 日間のグラフで、ピーク、平均、Mac がスワップに入った頻度を確認できます。 |
| **終了ではなく一時停止** | アプリとそのヘルパーを凍結します。CPU は使わず、状態は保たれ、まったく同じ場所から再開します。バックグラウンドで 5 分から 60 分たったアプリを自動で一時停止することもできます。 |
| **意味のある通知** | スワップが 1、2、4 GB を超えたとき、またはメモリの逼迫が丸 1 分続いたときに通知します。最も多く使っているアプリの名前も示します。一瞬のスパイクは無視します。 |
| **ディスク** | 持ち主のツールが作り直せるキャッシュ。Homebrew、npm、pip、Cargo、Gradle、Xcode の DerivedData とデバイスサポート、シミュレータ、アプリのキャッシュ、ログ。Docker のディスクイメージは、縮小するためのコマンドとともに表示するだけで、削除はしません。 |
| **プロジェクト** | 30 日から 180 日触れていないプロジェクトの古い `node_modules`、Rust の `target`、SwiftPM の `.build`、virtualenv、CocoaPods。 |
| **大きなファイル** | Downloads、Desktop、Documents、Movies、Music、Pictures にある最大のファイルを、最後に開いた時期とともに表示します。 |
| **AI モデル** | Ollama、Hugging Face、LM Studio がダウンロードしたモデルをサイズ付きで表示します。Ollama のモデルはファイルを共有するため、各サイズはそのモデルを削除したときに空く容量です。 |
| **アンインストール** | アプリを選ぶか、ウィンドウにドロップします。Library に残ったファイルは、何かを動かす前にサイズ付きで一覧表示され、Undo もできます。 |
| **Copy Report** | バグ報告用のプレーンテキストの要約。お使いの Mac、メモリプレッシャー、スワップ、大きなアプリ。含まれるのはアプリ名とサイズだけで、ファイルパスは含まれず、どこにも送信されません。 |

ほかに、ログイン時の起動、Dock のバッジ、任意で設定できるグローバルショートカット（⌥⌘B）、ライトモードとダークモード、macOS 26 での Liquid Glass があります。古いシステムでは、シンプルなマテリアル表示になります。

## スクリーンショット

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>：チェックは自動では入りません</sub></td>
    <td align="center"><sub><b>AI Models</b>：それぞれ削除すると空く容量</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>：何かを動かす前に残りファイルを一覧表示</sub></td>
    <td align="center"><sub><b>メニューバーのポップオーバー</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="動画を見る" width="100%"></a>

## このように作った理由

多くの Mac クリーナーは大きな数字を見せ、それを小さくしましょうと持ちかけます。その数字はたいていキャッシュ済みメモリで、macOS が有効に使っているものです。それを減らすと Mac は遅くなります。Boost はあえてその逆を行きます。

- **することがないときは、そう伝えます。** スワップがゼロなら、ヘッダーに Mac は問題なく動いていると表示されます。
- **数字を変えることを勧める前に、その数字を説明します。** キャッシュ済みメモリは、実際にそうなので、利用可能なメモリとして表示されます。
- **チェックは自動では入りません。** ファイルの削除は、自分で決めるべきことです。
- **ほぼすべてがゴミ箱に移動します。** 元に戻せます。直接削除されるのは Disk タブのキャッシュだけで、画面にもそう表示されます。
- **削除は 2 層の安全策で守られています。** スキャンしてよいものの許可リストと、削除の直前に解決済みパスをもう一度確認する検査です。キャッシュの中にあるドキュメントを指すシンボリックリンクは、この種のツールがデータを壊す典型的な原因で、まさにその罠を作るテストがあります。

このテーマが初めての方へ。[ガイド](https://kernel-hunter.github.io/boost/guides/)では、メモリプレッシャー、キャッシュ済みメモリ、System Data、そして Boost を使う場合も使わない場合も含めたアプリの完全なアンインストール方法を説明しています。

## FAQ

<details>
<summary><b>Free Memory は本当に効くのですか？</b></summary>

<br>

Mem Reduct のような Windows のツールは `EmptyWorkingSet` を呼び出し、あるプロセスが別のプロセスのページをページファイルに押し出せるようにします。macOS にはそれに相当する公開 API がなく、[Apple のカーネルソース](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md)からもそれが分かります。仮にあっても効果はありません。macOS は早い段階でスワップするのではなくメモリを圧縮し、圧縮されたページを RAM から読み出すほうが、SSD から読み戻すよりずっと速いからです。

そこで Boost は、macOS が実際に提供している手段を使います。Apple 純正の `memory_pressure` ツールでシステムにメモリを要求し、カーネルがアイドル状態のページを解放して可能なものを圧縮するよう促します。そのうえで前後の測定値を比較し、実際に使われなくなった分だけを報告します。アプリを閉じたり、ファイルを削除したり、パスワードを求めたりはせず、スワップが増え始めたら早めに止まります。

一般的な実行で、数百 MB から 1 GB 前後が目安です。Mac がメモリ不足でなければ、返せるアイドルメモリはほとんどありません。1.7 からは、より多く取り戻せるため、標準でより強く要求します。このとき macOS は、メモリが足りなくなったときと同じように、使われていないバックグラウンドの補助プロセスを終了することがあります。穏やかな方法にするには、Settings の Reclaim more をオフにしてください。

</details>

<details>
<summary><b>どんな権限が必要ですか？</b></summary>

<br>

| 項目 | 目的 | いつ |
| --- | --- | --- |
| なし | プロセステーブルとメモリ統計の読み取り、自分のアプリへのシグナル送信 | 常時 |
| Accessibility | アプリにまだ開いているウィンドウがあるかの確認 | 「閉じるボタンでアプリを終了」を使う場合と、Close の後もまだ何かを尋ねているアプリをそのままにするためのみ |
| フォルダ | Desktop、Documents、Downloads にある大きなファイルを探すため | 初めて Scan を押したときに macOS が確認することがあります |
| Notifications | スワップとプレッシャーの通知 | オンにした場合のみ |
| Login item | ログイン時に Boost を起動 | オンにした場合のみ |
| Admin password | `/usr/sbin/purge` | 任意のディスクキャッシュのパージをオンにした場合のみ |

Boost は使い方を追跡しません。ネットワーク通信は 2 種類です。1 つ目はアップデート確認です。最新バージョンを記した小さなファイルを、HTTPS で `kernel-hunter.github.io` からダウンロードします。識別子は送らず、どのダウンロードでも送られる情報（IP アドレスと、Boost のバージョンを示す User-Agent）だけです。Boost を開いたとき、動作中の数分ごと、そして Check for Updates をクリックしたときに行われます。自動確認は Settings の Updates でオフにできます。

2 つ目はクラッシュレポートです。Boost がクラッシュまたはフリーズすると、不具合を直せるように、何が壊れたか、Boost のバージョン、macOS のバージョン、Mac の機種を送ります。名前、ファイル、アプリの一覧は送りません。最初のレポートの前に Boost が知らせ、Settings のスイッチで止められます。[SECURITY.md](SECURITY.md) も参照してください。

</details>

<details>
<summary><b>アプリを一時停止しても安全ですか？</b></summary>

<br>

一時停止ではアプリとそのヘルパーに `SIGSTOP` を送り、再開では `SIGCONT` を送ります。Boost は凍結したものをリースファイルに書き出し、小さなウォッチドッグを動かしているので、Boost がクラッシュしたり強制終了されたりしても、凍結したものはすべて再開されます。自分自身を一時停止することはなく、通知はチェックを入れたアプリを一時停止できますが、閉じることはできません。

</details>

<details>
<summary><b>本当に無料ですか？</b></summary>

<br>

はい。大事な部分はこれからもずっと無料です。安全性、正直な測定値、すでに無料で公開された機能は、有料の壁の向こうには置きません。ルールは [`Pro.swift`](Sources/BoostKit/Pro.swift) に書かれています。

サイドバーには鍵の付いた画面もあります。これは Boost Pro という別のアプリのもので、まだ開発中で販売していません。Settings の General で非表示にできます。

</details>

<details>
<summary><b>コマンドライン版はありますか？</b></summary>

<br>

`boost.sh` は同じことを画面なしで行い、ホットキーやスクリプトから使えます。

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

アプリでピン留めした項目は `~/Library/Application Support/Boost/keep.txt` に書き込まれ、スクリプトも同じファイルを読みます。

</details>

## ビルドとコントリビュート

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

`swift test` ではなく `Scripts/test.sh` を使ってください。必要な 2 つのフラグと、そのエラーメッセージが見当違いの原因を指す理由は [CONTRIBUTING.md](CONTRIBUTING.md) にあります。Issue とプルリクエストを歓迎します。バグ報告フォームではポップオーバーの Copy Report の添付をお願いしており、メモリの問題を突き止めやすくなります。

翻訳を歓迎します。ネイティブスピーカーの方からの修正も、プルリクエストでお待ちしています。元になるのは英語版の README です。

## ライセンス

GPL-3.0。[LICENSE](LICENSE) を参照してください。

<div align="center">
<br>
作者は <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a> です。Boost が役に立ったら、スターを付けると、ほかの人が見つけやすくなります。
</div>
