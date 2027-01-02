[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | **Español** | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**Una app gratuita y de código abierto para Mac y Windows, para la memoria y el espacio en disco.**<br>
Vive en la barra de menús, muestra qué está usando realmente tu RAM, pausa las apps que no estás usando y encuentra lo que se puede borrar sin riesgo. También encuentra servidores de desarrollo, servidores MCP y agentes de código que siguen activos después de cerrar la terminal.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[Sitio web](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[Descargar](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[Guías](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[Informar de un error](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> Traducción resumida. El [README](README.md) en inglés es la versión completa y la que prevalece.

Si miraste CleanMyMac, iStat Menus o AppCleaner y no querías una suscripción, Boost cubre las partes que la mayoría de la gente usa de verdad. Sin cuenta, sin analíticas, y solo envía dos cosas, que puedes desactivar: una comprobación de actualizaciones y un informe tras un fallo.

## Instalación

| Tu ordenador | Descarga | Después |
| --- | --- | --- |
| **Mac**, macOS 14 o posterior, Apple Silicon o Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | Ábrelo y arrastra Boost a Aplicaciones |
| **Windows** 10 u 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | Ponlo donde pueda quedarse y ábrelo |

En Windows, SmartScreen avisa la primera vez. Elige **Más información** y luego **Ejecutar de todas formas**.

En un Mac también puedes usar Homebrew:

```bash
brew install --cask kernel-hunter/boost/boost
```

O compílala tú mismo. Lleva más o menos lo mismo y no pasa por Gatekeeper en absoluto:

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

Requiere macOS 14 o posterior. Un único binario universal para Apple Silicon e Intel. Se compila con las Command Line Tools, así que no hace falta Xcode.

### Actualización

Desde la 1.5.0, Boost se actualiza solo. Elige Check for Updates… en el menú de Boost, o deja que compruebe al abrirse y cada cinco minutos. Cuando hay una versión nueva ves qué ha cambiado y haces clic en Install. No hay nada que borrar ni descargar a mano, y funciona igual si lo instalaste con Homebrew.

Si tienes la 1.4.1 o una anterior, actualiza una vez a la antigua usanza (`brew upgrade --cask boost`, o descarga el zip nuevo). A partir de ahí lo hace la app.

<details>
<summary><b>Sobre la firma y Gatekeeper</b></summary>

<br>

Boost no está notarizado, porque notarizar requiere una cuenta de desarrollador de Apple de pago. Gatekeeper detendrá un `.zip` descargado la primera vez. El cask de Homebrew quita por ti la marca de cuarentena, y compilar desde el código fuente nunca la pone, así que usa una de esas dos vías.

Si descargaste el zip de todos modos: en macOS 14, haz clic derecho en la app y elige Open. En macOS 15 y posteriores, ábrela una vez, ve a System Settings, Privacy & Security, y haz clic en Open Anyway junto al mensaje sobre Boost.

</details>

## Qué hace

| | |
| --- | --- |
| **Ventana de la barra de menús** | Presión de memoria, un gráfico breve, swap, memoria en caché y comprimida, y las cinco apps que más usan. Apunta a una para pausarla o cerrarla. Free Memory está a un clic. |
| **Procesos huérfanos** | Encuentra servidores MCP, servidores de desarrollo, agentes de código y otras herramientas que siguen en marcha tras cerrar su terminal o app (Left Running en la interfaz). Muestra la memoria, la carpeta del proyecto y el comando de cada uno. Nada se marca solo, y los servicios de launchd o `brew services` no aparecen. |
| **Una semana de historial** | Una lectura por minuto durante siete días. Gráfica de 2 horas, 24 horas o 7 días, con el pico, la media y cuántas veces tu Mac entró en swap. |
| **Pausar, no cerrar** | Congela una app y sus procesos auxiliares. Sin CPU, el estado se conserva y se reanuda exactamente donde estaba. Pausa las apps automáticamente tras 5 a 60 minutos en segundo plano. |
| **Avisos con sentido** | Una notificación cuando el swap supera 1, 2 o 4 GB, o cuando la memoria va justa durante un minuto entero. Nombra la app que más usa. Los picos breves se ignoran. |
| **Disco** | Cachés que la herramienta propietaria vuelve a generar: Homebrew, npm, pip, Cargo, Gradle, Xcode DerivedData y soporte de dispositivos, simuladores, cachés de apps, registros. La imagen de disco de Docker se muestra con el comando para reducirla, nunca se borra. |
| **Proyectos** | `node_modules`, `target` de Rust, `.build` de SwiftPM, virtualenvs y CocoaPods antiguos en proyectos que no has tocado en 30 a 180 días. |
| **Archivos grandes** | Los archivos más grandes de Downloads, Desktop, Documents, Movies, Music y Pictures, con la fecha en que abriste cada uno por última vez. |
| **Modelos de IA** | Los modelos que Ollama, Hugging Face y LM Studio descargaron, con sus tamaños. Los modelos de Ollama comparten archivos, así que cada tamaño es lo que libera quitar ese modelo. |
| **Desinstalar** | Elige una app o suéltala sobre la ventana. Los restos en tu Library se listan con sus tamaños antes de mover nada, con opción de Undo. |
| **Copy Report** | Un resumen en texto plano para un informe de error: tu Mac, la presión, el swap, las apps más grandes. Solo nombres de apps y tamaños, sin rutas de archivos, y no se envía a ninguna parte. |

Además: inicio al arrancar sesión, una insignia en el Dock, un atajo global opcional (⌥⌘B), modo claro y oscuro, y Liquid Glass en macOS 26. Los sistemas anteriores usan un aspecto de material sencillo.

## Capturas de pantalla

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: nada viene marcado de antemano</sub></td>
    <td align="center"><sub><b>AI Models</b>: lo que libera quitar cada uno</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: los restos se listan antes de mover nada</sub></td>
    <td align="center"><sub><b>Ventana de la barra de menús</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="Ver el vídeo" width="100%"></a>

## Por qué está hecho así

La mayoría de los limpiadores de Mac te enseñan un número grande y se ofrecen a hacerlo más pequeño. Ese número suele ser memoria en caché, que macOS está aprovechando bien, y reducirla hace que tu Mac vaya más lento. Boost hace lo contrario a propósito.

- **Te dice cuándo no hay nada que hacer.** Si el swap está en cero, la cabecera dice que tu Mac lo lleva bien.
- **Explica una cifra antes de ofrecerse a cambiarla.** La memoria en caché se muestra como disponible, porque lo es.
- **Nada viene marcado de antemano.** Borrar archivos debe ser una decisión tuya.
- **Casi todo va a la Papelera,** así que puedes recuperarlo. Solo se borran las cachés de la pestaña Disk, y la pantalla lo indica.
- **Dos capas de seguridad protegen el borrado.** Una lista de lo que se puede escanear y una segunda comprobación de la ruta resuelta justo antes de cada eliminación. Un enlace simbólico dentro de una caché que apunta a tus documentos es la forma en que herramientas como esta destruyen datos, y hay una prueba que construye exactamente esa trampa.

¿Eres nuevo en el tema? Las [guías](https://kernel-hunter.github.io/boost/guides/) explican la presión de memoria, la memoria en caché, System Data y cómo desinstalar una app por completo, con Boost o sin él.

## FAQ

<details>
<summary><b>¿Free Memory funciona de verdad?</b></summary>

<br>

Herramientas de Windows como Mem Reduct llaman a `EmptyWorkingSet`, que permite a un proceso empujar las páginas de otro al archivo de paginación. macOS no tiene un equivalente público, como muestra el [código fuente del kernel de Apple](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md). Tampoco ayudaría. macOS comprime la memoria en lugar de hacer swap pronto, y leer una página comprimida de la RAM es mucho más rápido que volver a leerla de un SSD.

Así que Boost usa lo que macOS sí ofrece. Pide memoria al sistema mediante la propia herramienta `memory_pressure` de Apple, que anima al kernel a liberar páginas inactivas y comprimir lo que pueda. Luego compara las lecturas de antes y después e informa solo de lo que realmente dejó de usarse. No cierra apps, no borra archivos ni pide contraseña, y se detiene antes de tiempo si el swap empieza a crecer.

Cuenta con unos cientos de MB hasta cerca de un gigabyte en una ejecución típica. Si a tu Mac no le falta memoria, hay poco inactivo que devolver. Desde la 1.7, Boost pide con más fuerza por defecto, porque así recupera más. A ese nivel, macOS también puede cerrar procesos auxiliares inactivos en segundo plano, como hace siempre que se agota la memoria. Desactiva Reclaim more en Settings si prefieres el modo suave.

</details>

<details>
<summary><b>¿Qué permisos necesita?</b></summary>

<br>

| Qué | Para qué | Cuándo |
| --- | --- | --- |
| Ninguno | Leer la tabla de procesos y las estadísticas de memoria, y enviar señales a tus propias apps | Siempre |
| Accessibility | Ver si una app aún tiene una ventana abierta | Solo para «el botón de cerrar sale de la app» y para no tocar una app que todavía te pregunta algo después de Close |
| Tus carpetas | Encontrar archivos grandes en Desktop, Documents y Downloads | macOS puede preguntar la primera vez que pulsas Scan |
| Notifications | Los avisos de swap y presión | Solo si los activas |
| Login item | Iniciar Boost al arrancar sesión | Solo si lo activas |
| Admin password | `/usr/sbin/purge` | Solo si activas la purga opcional de la caché de disco |

Boost no registra cómo lo usas. Hace dos tipos de petición de red. La primera es la comprobación de actualizaciones: descarga por HTTPS un archivo pequeño que indica la última versión desde `kernel-hunter.github.io`. No envía identificadores, solo lo que envía cualquier descarga (tu dirección IP y un User-Agent con la versión de Boost). Ocurre al abrir Boost, cada pocos minutos mientras funciona y cuando haces clic en Check for Updates. La comprobación automática se desactiva en Settings, en Updates.

La segunda es un informe de fallo. Si Boost se cierra por un error o se bloquea, envía qué falló, su versión, la versión de macOS y el modelo del Mac, para poder corregirlo. Sin nombre, sin archivos, sin lista de apps. Boost te avisa antes del primero, y un ajuste en Settings los detiene. Consulta [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>¿Es seguro pausar una app?</b></summary>

<br>

Pausar envía `SIGSTOP` a la app y a sus procesos auxiliares, y reanudar envía `SIGCONT`. Boost escribe lo que congeló en un archivo de concesión y ejecuta un pequeño watchdog, de modo que si Boost se bloquea o se cierra a la fuerza, todo lo que congeló se reanuda. Nunca se pausa a sí mismo, y una alerta puede pausar las apps que marcaste pero no puede cerrarlas.

</details>

<details>
<summary><b>¿Es realmente gratis?</b></summary>

<br>

Sí, y las partes que importan siempre lo serán. La seguridad, las lecturas honestas y todo lo que ya salió gratis no van a pasar a ser de pago. Las reglas están escritas en [`Pro.swift`](Sources/BoostKit/Pro.swift).

La barra lateral también muestra pantallas con un candado. Son de Boost Pro, una app aparte que todavía se está creando y no está a la venta. Puedes ocultarlas en Settings, en General.

</details>

<details>
<summary><b>¿Hay una versión de línea de comandos?</b></summary>

<br>

`boost.sh` hace el mismo trabajo sin interfaz, para un atajo de teclado o un script:

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

Los elementos fijados en la app se escriben en `~/Library/Application Support/Boost/keep.txt`, y el script lee el mismo archivo.

</details>

## Compilar y contribuir

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

Usa `Scripts/test.sh` en lugar de `swift test`. Consulta [CONTRIBUTING.md](CONTRIBUTING.md) para ver los dos parámetros que necesita y por qué sus mensajes de error culpan a lo que no es. Las issues y los pull requests son bienvenidos. El formulario de informe de error pide un Copy Report de la ventana de la barra de menús, lo que facilita mucho localizar los problemas de memoria.

Las traducciones son bienvenidas, y las correcciones de hablantes nativos también, mediante pull request. El README en inglés es la fuente.

## Licencia

GPL-3.0. Consulta [LICENSE](LICENSE).

<div align="center">
<br>
Creado por <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. Si Boost te resulta útil, una estrella ayuda a que otras personas lo encuentren.
</div>
