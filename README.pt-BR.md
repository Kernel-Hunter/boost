[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | **Português (Brasil)** | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**Um app gratuito e de código aberto para Mac e Windows, para memória e espaço em disco.**<br>
Fica na barra de menus, mostra o que realmente está usando sua RAM, pausa os apps que você não está usando e encontra o que pode ser removido com segurança. Também encontra servidores de desenvolvimento, servidores MCP e agentes de código que continuam rodando depois que você fecha o terminal.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Site](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[Baixar](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[Guias](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[Relatar um bug](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> Tradução resumida. O [README](README.md) em inglês é a versão completa e a que vale.

Se você olhou o CleanMyMac, o iStat Menus ou o AppCleaner e não queria uma assinatura, o Boost cobre as partes que a maioria das pessoas realmente usa. Sem conta, sem analytics, e ele só envia duas coisas, que você pode desativar: a verificação de atualização e um relatório depois de uma falha.

## Instalação

| Seu computador | Download | Depois |
| --- | --- | --- |
| **Mac**, macOS 14 ou posterior, Apple Silicon ou Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | Abra e arraste o Boost para Aplicativos |
| **Windows** 10 ou 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | Coloque em um lugar fixo e abra |

No Windows, o SmartScreen avisa na primeira vez. Escolha **Mais informações** e depois **Executar assim mesmo**.

No Mac, você também pode usar o Homebrew:

```bash
brew install --cask kernel-hunter/boost/boost
```

Ou compile você mesmo. Leva praticamente o mesmo tempo e não passa pelo Gatekeeper de jeito nenhum:

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

Requer macOS 14 ou posterior. Um único binário universal para Apple Silicon e Intel. Compila com as Command Line Tools, então o Xcode não é necessário.

### Atualização

A partir da 1.5.0, o Boost se atualiza sozinho. Escolha Check for Updates… no menu do Boost, ou deixe que ele verifique ao abrir e a cada cinco minutos. Quando há uma versão nova, você vê o que mudou e clica em Install. Não há nada para apagar ou baixar à mão, e funciona do mesmo jeito se você instalou pelo Homebrew.

Se você tem a 1.4.1 ou mais antiga, atualize uma vez do jeito antigo (`brew upgrade --cask boost`, ou baixe o zip novo). Depois disso o app faz isso sozinho.

<details>
<summary><b>Sobre assinatura e Gatekeeper</b></summary>

<br>

O Boost não é notarizado, porque a notarização exige uma conta paga de desenvolvedor Apple. Um `.zip` baixado será barrado pelo Gatekeeper na primeira vez. O cask do Homebrew remove a flag de quarentena para você, e compilar do código-fonte nunca a define, então use um desses dois caminhos.

Se você baixou o zip mesmo assim: no macOS 14, clique com o botão direito no app e escolha Open. No macOS 15 e posteriores, abra uma vez, depois vá em System Settings, Privacy & Security e clique em Open Anyway ao lado da mensagem sobre o Boost.

</details>

## O que ele faz

| | |
| --- | --- |
| **Popover da barra de menus** | Pressão de memória, um gráfico curto, swap, memória em cache e comprimida, e os cinco apps que mais usam. Aponte para um deles para pausar ou fechar. Free Memory está a um clique. |
| **Processos órfãos** | Encontra servidores MCP, servidores de desenvolvimento, agentes de código e outras ferramentas que continuam rodando depois que o terminal ou o app fechou (Left Running na interface). Mostra a memória, a pasta do projeto e o comando de cada um. Nada vem marcado, e serviços do launchd ou do `brew services` não são listados. |
| **Uma semana de histórico** | Uma leitura por minuto durante sete dias. Veja em gráfico de 2 horas, 24 horas ou 7 dias, com o pico, a média e quantas vezes o seu Mac entrou em swap. |
| **Pausar, não fechar** | Congela um app e seus processos auxiliares. Sem CPU, o estado é mantido e retoma exatamente de onde parou. Pausa apps automaticamente depois de 5 a 60 minutos em segundo plano. |
| **Alertas que fazem sentido** | Uma notificação quando o swap passa de 1, 2 ou 4 GB, ou quando a memória fica apertada por um minuto inteiro. Ela diz qual app está usando mais. Picos breves são ignorados. |
| **Disco** | Caches que a ferramenta dona recria: Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData e suporte a dispositivos, simuladores, caches de apps, logs. A imagem de disco do Docker é mostrada com o comando para reduzi-la, nunca apagada. |
| **Projetos** | `node_modules`, `target` do Rust, `.build` do SwiftPM, virtualenvs e CocoaPods antigos em projetos que você não toca há 30 a 180 dias. |
| **Arquivos grandes** | Os maiores arquivos em Downloads, Desktop, Documents, Movies, Music e Pictures, com a data em que você abriu cada um pela última vez. |
| **Modelos de IA** | Modelos que o Ollama, o Hugging Face e o LM Studio baixaram, com os tamanhos. Os modelos do Ollama compartilham arquivos, então cada tamanho é o que remover aquele modelo libera. |
| **Desinstalar** | Escolha um app ou solte um na janela. Os restos na sua Library são listados com os tamanhos antes de qualquer coisa ser movida, com Undo. |
| **Copy Report** | Um resumo em texto simples para um relato de bug: seu Mac, pressão, swap, maiores apps. Apenas nomes de apps e tamanhos, sem caminhos de arquivos, e nada é enviado para lugar nenhum. |

Também: iniciar no login, um selo no Dock, um atalho global opcional (⌥⌘B), modo claro e escuro, e Liquid Glass no macOS 26. Sistemas mais antigos ficam com um visual de material simples.

## Capturas de tela

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: nada vem marcado por você</sub></td>
    <td align="center"><sub><b>AI Models</b>: o que remover cada um libera</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: os restos são listados antes de mover qualquer coisa</sub></td>
    <td align="center"><sub><b>Popover da barra de menus</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="Ver o vídeo" width="100%"></a>

## Por que ele foi feito assim

A maioria dos limpadores de Mac mostra um número grande e se oferece para diminuí-lo. Esse número costuma ser memória em cache, que o macOS está usando bem, e diminuí-lo deixa o seu Mac mais lento. O Boost faz o contrário de propósito.

- **Ele diz quando não há nada a fazer.** Se o swap está em zero, o cabeçalho diz que o seu Mac está dando conta.
- **Ele explica um número antes de se oferecer para mudá-lo.** A memória em cache aparece como disponível, porque é.
- **Nada vem marcado por você.** Remover arquivos deve ser uma decisão.
- **Quase tudo vai para a Lixeira,** então você pode devolver. Só os caches da aba Disk são apagados, e a tela avisa isso.
- **Duas camadas de segurança protegem a exclusão.** Uma lista de permissões do que pode ser escaneado e uma segunda checagem do caminho resolvido logo antes de cada remoção. Um link simbólico dentro de um cache apontando para os seus documentos é como ferramentas assim destroem dados, e existe um teste que monta exatamente essa armadilha.

Novo no assunto? Os [guias](https://kernel-hunter.github.io/boost/guides/) explicam pressão de memória, memória em cache, System Data e como desinstalar um app por completo, com ou sem o Boost.

## FAQ

<details>
<summary><b>O Free Memory realmente funciona?</b></summary>

<br>

Ferramentas do Windows como o Mem Reduct chamam `EmptyWorkingSet`, que permite a um processo empurrar as páginas de outro para o arquivo de paginação. O macOS não tem equivalente público, como mostra o [código-fonte do kernel da Apple](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md). Também não ajudaria. O macOS comprime a memória em vez de fazer swap cedo, e ler uma página comprimida da RAM é muito mais rápido do que lê-la de volta de um SSD.

Então o Boost usa o que o macOS oferece. Ele pede memória ao sistema pela própria ferramenta `memory_pressure` da Apple, que incentiva o kernel a liberar páginas ociosas e comprimir o que puder. Depois compara as leituras de antes e depois e relata apenas o que realmente deixou de ser usado. Ele não fecha apps, não apaga arquivos nem pede senha, e para mais cedo se o swap começar a crescer.

Espere de algumas centenas de MB até cerca de um gigabyte numa execução típica. Se o seu Mac não está com pouca memória, há pouco ocioso para devolver. Desde a 1.7, o Boost pede com mais força por padrão, porque assim recupera mais. Nesse nível, o macOS também pode encerrar processos auxiliares ociosos em segundo plano, como faz sempre que a memória acaba. Desligue Reclaim more em Settings para o modo mais suave.

</details>

<details>
<summary><b>De que permissões ele precisa?</b></summary>

<br>

| O quê | Para quê | Quando |
| --- | --- | --- |
| Nenhuma | Ler a tabela de processos e as estatísticas de memória, e enviar sinais aos seus próprios apps | Sempre |
| Accessibility | Ver se um app ainda tem uma janela aberta | Só para «o botão de fechar encerra o app» e para deixar em paz um app que ainda pergunta algo depois de Close |
| Suas pastas | Encontrar arquivos grandes em Desktop, Documents e Downloads | O macOS pode perguntar na primeira vez que você clica em Scan |
| Notifications | Os alertas de swap e de pressão | Só se você ativar |
| Login item | Iniciar o Boost no login | Só se você ativar |
| Admin password | `/usr/sbin/purge` | Só se você ativar a limpeza opcional do cache de disco |

O Boost não acompanha como você o usa. Ele faz dois tipos de requisição de rede. A primeira é a verificação de atualização: ele baixa por HTTPS, de `kernel-hunter.github.io`, um arquivo pequeno com a versão mais recente. Não envia identificadores, apenas o que qualquer download envia (seu endereço IP e um User-Agent com a versão do Boost). Isso acontece quando o Boost abre, a cada poucos minutos enquanto ele roda e quando você clica em Check for Updates. Desative a verificação automática em Settings, em Updates.

A segunda é um relatório de falha. Se o Boost fechar por um erro ou travar, ele envia o que quebrou, a própria versão, a versão do macOS e o modelo do Mac, para que o defeito possa ser corrigido. Sem nome, sem arquivos, sem lista de apps. O Boost avisa antes do primeiro, e um ajuste em Settings interrompe os envios. Veja [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>É seguro pausar um app?</b></summary>

<br>

Pausar envia `SIGSTOP` ao app e aos seus auxiliares, e retomar envia `SIGCONT`. O Boost grava o que congelou em um arquivo de lease e executa um pequeno watchdog, então, se o Boost travar ou for encerrado, tudo o que ele congelou é retomado. Ele nunca pausa a si mesmo, e um alerta pode pausar os apps que você marcou, mas não pode fechá-los.

</details>

<details>
<summary><b>É realmente gratuito?</b></summary>

<br>

Sim, e as partes que importam sempre serão. Segurança, leituras honestas e tudo o que já saiu gratuito não vão para trás de um paywall. As regras estão escritas em [`Pro.swift`](Sources/BoostKit/Pro.swift).

A barra lateral também mostra telas com um cadeado. Elas são do Boost Pro, um app separado que ainda está sendo feito e não está à venda. Você pode ocultá-las em Settings, em General.

</details>

<details>
<summary><b>Existe uma versão de linha de comando?</b></summary>

<br>

O `boost.sh` faz o mesmo trabalho sem interface, para um atalho de teclado ou um script:

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

Os itens fixados no app são gravados em `~/Library/Application Support/Boost/keep.txt`, e o script lê o mesmo arquivo.

</details>

## Compilar e contribuir

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

Use `Scripts/test.sh` em vez de `swift test`. Veja [CONTRIBUTING.md](CONTRIBUTING.md) para saber quais são as duas flags necessárias e por que as mensagens de erro culpam a coisa errada. Issues e pull requests são bem-vindos. O formulário de relato de bug pede um Copy Report do popover, o que facilita muito rastrear problemas de memória.

Traduções são bem-vindas, e correções de falantes nativos também, por pull request. O README em inglês é a fonte.

## Licença

GPL-3.0. Veja [LICENSE](LICENSE).

<div align="center">
<br>
Feito por <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. Se o Boost for útil para você, uma estrela ajuda outras pessoas a encontrá-lo.
</div>
