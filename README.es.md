<a id="top"></a>

<div align="center">

<img width="100%" alt="Banner de Aiber Typer: una cita de Marco Aurelio se escribe sola, con una errata corregida por el camino, mientras se actualizan las ppm, la precisión y el tiempo" src="docs/assets/banner-es.gif" />

<p><strong>Práctica de mecanografía en la barra de menús de tu Mac o en la bandeja de Windows.</strong><br/>
Pulsa <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>T</kbd> (<kbd>Alt+Shift+T</kbd> en Windows) desde cualquier sitio, escribe una cita y mira tus palabras por minuto y tu precisión. Luego, vuelve al trabajo.</p>

<p>
<a href="https://github.com/AitorBermeRuiz/AiberTyper/releases"><img src="https://img.shields.io/github/v/release/AitorBermeRuiz/AiberTyper?style=for-the-badge&labelColor=1B1113&color=F497A9" alt="Versión"></a>
<a href="https://github.com/AitorBermeRuiz/AiberTyper/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/AitorBermeRuiz/AiberTyper/ci.yml?branch=main&style=for-the-badge&labelColor=1B1113&color=F497A9&label=CI" alt="CI"></a>
<img src="https://img.shields.io/badge/macOS-14%2B-E83A59?style=for-the-badge&labelColor=1B1113" alt="macOS 14 o posterior">
<img src="https://img.shields.io/badge/Windows-10%20%7C%2011-E83A59?style=for-the-badge&labelColor=1B1113" alt="Windows 10 u 11">
<img src="https://img.shields.io/badge/Swift-sin%20dependencias-E83A59?style=for-the-badge&labelColor=1B1113" alt="Swift, sin dependencias">
<a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-AA989C?style=for-the-badge&labelColor=1B1113" alt="Licencia: MIT"></a>
</p>

<p>
<a href="#instalación"><strong>Instalación</strong></a> &bull;
<a href="#ligera-por-diseño"><strong>Ligera</strong></a> &bull;
<a href="#cómo-funciona"><strong>Cómo funciona</strong></a> &bull;
<a href="#atajos"><strong>Atajos</strong></a> &bull;
<a href="#tus-propias-colecciones"><strong>Tus colecciones</strong></a> &bull;
<a href="#compilar-desde-el-código"><strong>Compilar</strong></a>
</p>

<p><a href="README.md">English</a> &bull; <strong>Español</strong></p>

<a href="https://github.com/Gentleman-Programming/gentle-ai"><img width="220" src="https://raw.githubusercontent.com/Gentleman-Programming/gentle-ai/main/docs/assets/brand/built-with-gentle-ai.png" alt="Built with Gentle-AI" /></a>

</div>

---

<!-- The video is a GitHub attachment: a README plays videos uploaded through the web, not files in the repository. -->
<div align="center">
<video src="https://github.com/user-attachments/assets/4eb3bd5d-bddc-4017-ae46-80547b1d3c48" controls width="720"></video>
<br/><sub>La app entera en 57 segundos, con sonido.</sub>
</div>

Las webs de mecanografía piden una pestaña, una cuenta y tu atención. **Aiber Typer** es un panel flotante a un atajo de distancia: una ronda de 30 a 60 segundos entre dos tareas, puntuada con honestidad, y fuera con <kbd>Esc</kbd>. Sin icono en el Dock ni en la barra de tareas, sin cuenta, sin red salvo el ranking en línea (en macOS, vacía tu nombre para salir; en Windows está apagado hasta que escribas uno) y con [unos 12 MB de memoria](#ligera-por-diseño) en macOS mientras espera.

<div align="center">
<img width="720" alt="Una ronda completa en Aiber Typer: la cita se escribe en tiempo real, se corrigen algunas erratas y la pantalla de resultados muestra las ppm, un nuevo récord y el historial" src="docs/assets/demo-es.gif" />
<br/><sub>Una ronda real, escrita en tiempo real y renderizada con las vistas de la propia app.</sub>
</div>

## Características

- **Un atajo, en cualquier app.** <kbd>⌥⇧T</kbd> abre el panel encima de lo que estés usando y <kbd>Esc</kbd> te devuelve donde estabas. Puedes cambiar el atajo en **Ajustes…** (<kbd>⌘,</kbd> en macOS, en el menú de la bandeja en Windows).
- **Ligera.** Una app nativa de pocos MB y sin dependencias; en reposo apenas usa CPU, y escribir cuesta unos 4 ms de CPU por tecla. [Benchmarks más abajo](#ligera-por-diseño).
- **Rondas a tu medida.** Cada ronda elige citas enteras para llenar de 30 a 60 segundos a tu velocidad reciente, así que nunca se hace larga.
- **Puntuación honesta.** Las ppm cuentan solo los caracteres correctos. La precisión cuenta cada pulsación, incluidos los errores que corregiste.
- **Escribe como un campo de texto normal.** Los acentos y las teclas muertas (´ + a → á, ñ) se componen como siempre: el español es de primera.
- **Citas que merece la pena escribir.** Seis colecciones incluidas, en español e inglés, y cada cita temática con su fuente.
- **Tu historial.** Cada ronda terminada se guarda en tu Mac; la pantalla de resultados muestra si la ronda es un récord en su idioma, cómo vas frente a tu media, tus últimas 15 rondas, la velocidad de la ronda a lo largo del tiempo con su regularidad (`Regularidad: 82%`) y los logros que haya ganado.
- **Un hábito diario.** Los resultados muestran tu racha de días seguidos y las rondas de hoy frente a un objetivo de 3, y un punto en el icono de la barra de menús o de la bandeja te lo recuerda mientras hoy no tengas ninguna ronda.
- **Aprende tus teclas débiles.** La app cuenta en qué teclas y pares de teclas fallas o dudas, te dice por qué en un consejo corto, te avisa cuando una deja de ser débil y elige citas que las practican. También muestra tus fallos por dedo y por mano.
- **Tus propios textos.** Importa cualquier colección en JSON y marca tus favoritas.
- **Ranking en línea.** Tu mejor ronda en cada idioma y colección integrada entra en un ranking público. En macOS participas desde tu primera ronda, con un nombre aleatorio como `RandomUser-3F9A1C2B`; en Windows, solo cuando escribes un nombre. El nombre se pone en **Ajustes → Ranking**; uno nuevo aparece con tu siguiente ronda que cuente. Sin cuenta: la app envía el nombre y un identificador aleatorio de tu ordenador. Sin nombre, nada sale de tu ordenador.

<table>
<tr>
<td width="50%"><img alt="Vista de escritura: las líneas actuales enfocadas, una errata resaltada en carmesí, el cursor, la fuente de la cita, las ppm y la precisión en vivo y la barra de progreso" src="docs/assets/typing-es.png" /></td>
<td width="50%"><img alt="Vista de resultados: las ppm de la ronda con la etiqueta NUEVO RÉCORD, precisión, tiempo, caracteres correctos, errores, un gráfico de barras del historial, la curva de velocidad de la ronda con su regularidad (Regularidad: 88%) y, junto a los botones, una racha de 13 días y 1 de 3 rondas hoy" src="docs/assets/results.png" /></td>
</tr>
<tr>
<td align="center"><sub><strong>Escribe.</strong> Los errores siguen en rojo hasta que los corriges.</sub></td>
<td align="center"><sub><strong>Puntúa.</strong> Récords, tu media, tu evolución y tu racha.</sub></td>
</tr>
<tr>
<td width="50%"><img alt="Vista de resultados con un consejo: bajo los números de la ronda y el gráfico del historial, una línea CONSEJO dice que la P falla el 18% de las veces porque se escribe la O, la tecla de al lado, y cómo corregirlo" src="docs/assets/tip.png" /></td>
<td width="50%"><img alt="Pestaña Análisis con un mapa de calor de las teclas, barras de fallos por dedo y el primero de cuatro consejos en una tarjeta con borde rosa y flechas de navegación" src="docs/assets/analysis.png" /></td>
</tr>
<tr>
<td align="center"><sub><strong>Aprende.</strong> Un consejo sobre lo que más fallas, bajo los resultados.</sub></td>
<td align="center"><sub><strong>Analiza.</strong> Cuánto fallas cada tecla de letra y por qué.</sub></td>
</tr>
</table>

## Ligera por diseño

Aiber Typer espera en tu barra de menús todo el día, así que está hecha para no gastar casi nada mientras espera y poco mientras escribes.

- **Nativa, sin dependencias.** Swift y AppKit en macOS, Go y Win32 en Windows: sin Electron, sin vista web, sin nada más que instalar y sin peticiones de red salvo el ranking en línea.
- **Pequeña.** La app de macOS ocupa 6 MB (1,9 MB de descarga, Apple silicon e Intel en una); la de Windows es un único `.exe` de 3,7 MB (1,6 MB de descarga).
- **No construye nada hasta que lo necesitas.** El panel se crea la primera vez que lo abres, así que la app que arranca al iniciar sesión es solo su icono en la barra de menús: unos 12 MB.
- **Sin temporizadores en reposo.** Las estadísticas en vivo se actualizan dos veces por segundo solo mientras el panel está en pantalla y la ronda ha empezado; el punto de la racha se actualiza cuando cambia el día, no con un temporizador.
- **Pulsaciones baratas.** Cada pulsación va a una pequeña vista de entrada propia en lugar de a un campo de texto oculto, solo se vuelven a dibujar la línea, las cifras y la barra que cambian, y el cursor, la barra de progreso y tu marca los desliza Core Animation: unos 4 ms de CPU por tecla en macOS y 3 ms en Windows, medidos en las máquinas de CI.

**macOS**, medido con [`src/mac/bench.sh`](src/mac/bench/main.swift) en un M2 con pantalla de 120 Hz (media de 4 ejecuciones), antes y después de rehacer en la v0.6.0 el camino de cada pulsación:

| | Antes | v0.6.0 |
|---|---:|---:|
| Memoria en reposo, antes de abrir el panel | 27,5 MB | **11,7 MB** |
| Memoria en reposo, después de una ronda | 30,6 MB | **27,0 MB** |
| Pico de memoria | 34,4 MB | **30,8 MB** |
| CPU escribiendo una ronda a 80 ppm (% de un núcleo) | 15,4 % | **6,0 %** |
| Activaciones por segundo mientras escribes | 67,2 | **14,8** |
| Energía mientras escribes | 62,5 mW | **11,1 mW** |
| Tiempo de CPU al arrancar | 161 ms | **77 ms** |
| Tiempo de CPU de la primera apertura (ahí se construye el panel, una vez) | 41 ms | 86 ms |

Después de la v0.6.0, la línea que escribes, las cifras en vivo y la barra pasaron a capas propias, fuera de SwiftUI. Eso aún no está medido en el M2. En los runners de macOS 26 de GitHub, con la versión anterior y la nueva en la misma máquina y con el mismo texto (media de 7 ejecuciones), escribir pasó **del 4,9 % al 2,7 % de CPU**, el tiempo de gráfica de la app de unos 180 ms por ronda a cero, y la memoria después de una ronda de 22,7 a 21,0 MB.

**Windows**, medido por el job `windows` de CI en un runner `windows-latest` de GitHub con `src/windows/bench` (una ejecución, con las animaciones activadas): 0,01 % de CPU en reposo y oculta, 1,8 % escribiendo una ronda a 80 ppm (0,2 ms por fotograma de media), 0,6 % en una pausa, cuando solo se mueve tu marca, 20 MB de memoria privada con el panel oculto después de una ronda y 29 MB después de que el diálogo de importar cargue el selector de archivos del sistema.

Estas cifras están vigiladas, no medidas una sola vez: los jobs `bench` (macOS) y `windows` de la [CI](.github/workflows/ci.yml) hacen fallar cualquier cambio que pase de **1 % de CPU y 5 activaciones/s en reposo, 20 % de CPU escribiendo o 50 MB de memoria**.

## Instalación

### macOS

En el Terminal (macOS 14 Sonoma o posterior):

```sh
curl -fsSL https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.sh | bash
```

Descarga la última versión en Aplicaciones y la abre. Vuelve a ejecutarlo para actualizar.

La primera vez, el panel se abre solo con una línea de bienvenida que nombra tu atajo. Después, pulsa <kbd>⌥⇧T</kbd>. La app vive en la barra de menús (el icono con el logo de Aiber), no en el Dock. Para que se abra sola al empezar la sesión, marca **Abrir al iniciar sesión** bajo **Inicio** en **Ajustes…** (<kbd>⌘,</kbd>); desmárcala ahí para que deje de hacerlo.

<details>
<summary><b>Con Homebrew</b></summary>

```sh
brew trust --cask aitorbermeruiz/tap/aibertyper
brew install --cask aitorbermeruiz/tap/aibertyper
```

Desde Homebrew 6, los casks de taps de terceros solo se cargan después de confiar en ellos, una vez. Si la instalaste antes como `aitortyper`, `brew update` la pasa a `aibertyper`, y tu historial, tus colecciones y tus ajustes se conservan.

</details>

<details>
<summary><b>A mano</b></summary>

Descarga `AiberTyper-<versión>.zip` desde [Releases](https://github.com/AitorBermeRuiz/AiberTyper/releases), descomprímelo y mueve `AiberTyper.app` a Aplicaciones. Las compilaciones aún no están notarizadas por Apple, así que una app descargada con el navegador necesita esto una vez antes de abrirse (el script y Homebrew lo hacen por ti):

```sh
xattr -dr com.apple.quarantine /Applications/AiberTyper.app
```

</details>

### Windows

En PowerShell (Windows 10 u 11), sin permisos de administrador:

```powershell
irm https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.ps1 | iex
```

Instala la última versión solo para tu usuario, en `%LOCALAPPDATA%\Programs\AiberTyper`, añade **Aiber Typer** al menú Inicio y la abre. Vuelve a ejecutarlo para actualizar.

La primera vez, el panel se abre solo con una línea de bienvenida que nombra tu atajo. Después, pulsa <kbd>Alt+Shift+T</kbd>. La app vive en el área de notificación (la bandeja), no en la barra de tareas; Windows puede esconder su icono bajo la flecha <kbd>^</kbd>. Para que se abra sola al empezar la sesión, marca **Abrir al iniciar sesión** bajo **Inicio** en **Ajustes…**, en el menú de su icono; desmárcala ahí para que deje de hacerlo. Si habías puesto un acceso directo en `shell:startup`, como decían versiones anteriores de esta página, bórralo, o la app se arrancará dos veces.

<details>
<summary><b>Desinstalar, a mano</b></summary>

- Desinstalar (tu historial y tus colecciones se quedan): `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AitorBermeRuiz/AiberTyper/main/install/install.ps1))) -Uninstall`
- A mano: descarga `AiberTyper-<versión>-windows-x64.zip` desde [Releases](https://github.com/AitorBermeRuiz/AiberTyper/releases), descomprímelo donde quieras y ejecuta `AiberTyper.exe`. Aún no está firmada, así que SmartScreen puede avisar de un archivo descargado con el navegador: **Más información** → **Ejecutar de todas formas**. El Control inteligente de aplicaciones (Windows 11) bloquea las apps sin firmar y no deja ejecutarlas de todas formas.
- Es una app de 64 bits (x64) de unos 4 MB, sin nada más que instalar. Windows 11 en ARM la ejecuta con su emulación x64.

</details>

> [!TIP]
> En macOS el texto usa SF Mono y la interfaz SF Pro Rounded, sin instalar nada. En Windows el texto usa [IosevkaTerm Nerd Font](https://github.com/ryanoasis/nerd-fonts) si está instalada y, si no, Cascadia Mono o Consolas.

## Cómo funciona

| | |
|---|---|
| **Ronda** | Un intento con un texto hecho de citas enteras, de unos 30 a 60 segundos a tus ppm recientes (40 la primera vez), nunca más de 90. |
| **ppm** | Caracteres correctos por minuto, divididos entre cinco. Los errores no suman, ni siquiera los corregidos. |
| **Precisión** | La proporción de pulsaciones acertadas, contando los errores que corregiste después. |
| **ppm recientes** | La media de tus últimas 10 rondas, en cualquier idioma. Decide la duración de la siguiente ronda. |
| **Tu marca** | Una marca tenue en la barra de progreso, desde tu primera pulsación: dónde irías escribiendo a tus ppm recientes. Se detiene al final de la barra, y no aparece hasta que tengas una ronda. VoiceOver dice si vas por delante o por detrás de ella. Se desactiva con "Mostrar tu marca en la barra de progreso" en **Ajustes → Ajustes**. |
| **Récord** | Una ronda que supera a todas las anteriores en el mismo idioma. Te llevas la etiqueta <code>NUEVO RÉCORD</code> (macOS: las ppm suben contando y la etiqueta aparece con un rebote, sin animación si tienes activado Reducir movimiento). |
| **Logro** | Algo que gana tu historial: la primera ronda, 100, 500 y 1000 rondas, una ronda sin errores, una ronda a 50, 60, 80 o 100 ppm, una ronda en cada idioma y 7 o 30 días seguidos. No se guarda nada: un historial copiado trae sus logros. Los resultados muestran los que ha ganado una ronda como <code>LOGRO: Primera ronda, 50 ppm</code>, con los nombres separados por comas. |
| **Racha** | Los días seguidos con al menos una ronda, contados hacia atrás desde hoy (desde ayer mientras hoy no tengas ninguna, para que no marque 0 cada mañana). Los resultados muestran <code>Racha: 12 días</code> a partir de 2 días; **Ajustes → Historial** también muestra tu mejor racha. Mientras hoy no tengas ninguna ronda, el icono de la barra de menús o de la bandeja lleva un pequeño punto. |
| **Objetivo diario** | 3 rondas al día, fijo. Los resultados muestran <code>Hoy: 2 de 3</code>, y <code>Objetivo de hoy cumplido</code> a partir de la tercera. Basta una ronda al día para mantener la racha. |
| **Ranking** | La mejor ronda de cada persona en cada idioma y colección integrada (12 rankings), los 20 primeros. Solo cuentan las rondas con al menos un 95 % de precisión; tus propias colecciones nunca. En macOS participas desde tu primera ronda, con un nombre aleatorio `RandomUser-` hasta que lo cambies; en Windows, cuando escribes un nombre. Vacía el nombre para salir. |
| **Tecla débil** | Una tecla que fallas más que tus teclas en conjunto, cuando ya tiene al menos 20 pulsaciones. Un par débil es una tecla que fallas más justo después de otra concreta. Las pulsaciones recientes de una tecla cuentan más que las antiguas, así que deja de ser débil cuando mejoras; una tecla que dejas de escribir conserva su consejo hasta que la practicas otra vez. Una **tecla lenta** es lo mismo con el tiempo: una tecla en la que tardas más que en tus teclas en conjunto, cuando ya tiene 20 pulsaciones con tiempo (el tiempo desde la pulsación anterior; las pausas de más de 2 s y las letras que piden pulsar antes el acento, como la á, no cuentan). Un par lento es una tecla en la que tardas más justo después de otra concreta. |
| **Consejo** | Una frase por cada tecla o par débil, según lo que escribiste en su lugar: la tecla de al lado, el mismo dedo en otra fila, la otra mano, un estiramiento del índice, una letra saltada, un Shift o un acento que falta o que sobra. Después, una por cada tecla o par lento, según dónde están los dedos (`Dudas en «B»: tardas un 41% más que en el resto.`): un estiramiento del índice, una tecla fuera de la fila central, el mismo dedo dos veces, un cambio de fila, una letra doble. El peor aparece bajo los resultados, salvo en la ronda que saca una tecla o un par de la lista al bajar su propio porcentaje de fallos: esa ronda muestra **Progreso** en su lugar (`«P» ya no es una tecla débil.`). **Ajustes → Análisis** tiene el mapa del teclado, el porcentaje de fallos de cada dedo y de cada mano, y el resto. |
| **Práctica adaptativa** | Las citas con más teclas y pares débiles o lentos tuyos tienen más probabilidad de salir en la siguiente ronda. |

La interfaz está en español. Las citas, en español o en inglés: <kbd>Tab</kbd> cambia de idioma.

### Colecciones incluidas

| Colección | Qué escribes |
|---|---|
| **General** | Frases cotidianas, para calentar |
| **Estoicismo** | Marco Aurelio, Séneca, Epicteto |
| **Programación** | Citas de quienes dieron forma al software |
| **El arte de la guerra** | Sun Tzu |
| **Cine** | Frases de películas |
| **Libros de culto** | Libros de culto |

Cada colección temática tiene al menos 30 citas en cada idioma, todas con una fuente verificable que se muestra bajo el texto.

## Atajos

| Tecla | Acción |
|-------|--------|
| <kbd>⌥⇧T</kbd><br/><kbd>Alt+Shift+T</kbd> en Windows | Abrir / cerrar (cámbialo con **Cambiar** en **Ajustes…**). En macOS debe incluir ⌘, ⌥ o ⌃, y se rechaza ⌘+letra o ⌘+número (con o sin ⇧) porque las apps los usan, igual que ⌥ más cualquier tecla que escriba un carácter, como ⌥+letra o ⌥+ (`]` en un teclado español). En Windows debe incluir Ctrl, Alt o Win, y se rechaza Ctrl+letra o Ctrl+número (con o sin Shift), igual que Alt con una tecla que escribe (la usan los menús) y Ctrl+Alt con una tecla que escribe (Ctrl+Alt es AltGr: `@`, `€`, `#` en un teclado español), además de los atajos de ventanas Ctrl o Alt con Tab, Esc o F4, y Alt+Espacio. |
| <kbd>Tab</kbd> | Cambiar de idioma (Español / English) |
| <kbd>⇧Tab</kbd> | Elegir una colección |
| <kbd>Enter</kbd> | Nueva ronda |
| <kbd>Esc</kbd> | Cerrar |
| <kbd>⌘,</kbd> | macOS: abrir **Ajustes** (también el engranaje de la cabecera del panel) |

<img align="right" width="380" alt="Selector de colecciones: un campo de filtro, las favoritas con estrella y primero, la colección actual marcada y el botón de importar" src="docs/assets/picker.png" />

En el selector de colecciones:

- escribe para filtrar (sin distinguir mayúsculas ni acentos)
- <kbd>Ctrl+J</kbd>/<kbd>Ctrl+K</kbd> o <kbd>↑</kbd><kbd>↓</kbd> para moverte
- <kbd>Ctrl+F</kbd> para marcar una favorita (las favoritas salen primero, con ★)
- <kbd>Ctrl+I</kbd> o el botón **＋ Importar colección…** para importar
- <kbd>Enter</kbd> para elegir, <kbd>Esc</kbd> para volver

Mientras escribes, <kbd>⌥⌫</kbd> (<kbd>Ctrl+Retroceso</kbd> en Windows) borra la última palabra, como en cualquier campo de texto.

Los botones **Otra ronda** y **Cerrar**, las píldoras de idioma y de colección y las filas del selector también admiten clic.

<br clear="right"/>

## Tus propias colecciones

Una colección es un archivo JSON:

```json
{
  "name": "Programación",
  "quotes": [
    {"text": "Simplicity is prerequisite for reliability.", "source": "Edsger W. Dijkstra"},
    {"text": "Una frase sin fuente."}
  ]
}
```

- `name` es obligatorio; es lo que muestra el selector.
- Cada cita necesita `text`; `source` es opcional y se muestra bajo el texto.
- Las frases de más de 300 caracteres (90 s a 40 ppm) o vacías se omiten.
- Los grupos de espacios en blanco (saltos de línea, tabuladores) se convierten en un solo espacio.
- Las frases con emoji o caracteres anchos (chino, japonés, coreano) se omiten.
- Los archivos de más de 1 MB se rechazan al importar y se ignoran en la carpeta.
- Tus colecciones no tienen idioma: se usan las mismas frases sea cual sea la pestaña elegida.

Los archivos viven en `~/Library/Application Support/AiberTyper/Colecciones`. En **Ajustes… → Colecciones** (icono de la barra de menús de macOS) puedes elegir la colección activa, marcar favoritas (☆) y:

- **Importar…** (también en el selector) explica primero el formato (con la casilla "No volver a mostrar este mensaje nunca más"), luego comprueba los archivos que elijas y copia los válidos en esa carpeta. Si ya existe un archivo con el mismo nombre, se mueve a la Papelera antes de escribir el nuevo; reimportar un archivo de la propia carpeta es seguro.
- **Abrir carpeta** abre la carpeta para editar o borrar archivos a mano. Los cambios aparecen la próxima vez que abras el selector o Ajustes.

<img width="100%" alt="La ventana de ajustes en Windows, con sus cinco pestañas una al lado de otra: Ajustes con el atajo, el idioma y las opciones; Colecciones con las colecciones y sus estrellas; Historial con la racha, el calendario de actividad y los logros; Análisis con el mapa de calor de las teclas, los dedos y un consejo; Ranking con el nombre y las mejores rondas" src="docs/assets/windows-settings.png" />

**Ajustes → Ajustes** también tiene el idioma, la casilla "Mostrar tu marca en la barra de progreso" (bajo **Panel**), la casilla "Cursor que se desliza" (bajo **Panel**: el cursor se desliza de una letra a la siguiente en lugar de saltar, nunca con Reducir movimiento o, en Windows, con los efectos de animación desactivados), la casilla "Abrir al iniciar sesión" (bajo **Inicio**, leída del sistema, así que refleja lo que cambies en Ajustes del Sistema o en el Administrador de tareas de Windows) y la casilla "Mostrar el formato al importar"; **Ajustes → Historial** muestra tu racha actual y tu mejor racha y un calendario de actividad de las últimas semanas (una celda por día, más intensa cuantas más rondas; pasa el puntero o haz clic en un día para ver cuántas), luego, bajo **Logros**, todos los logros, los ganados con la fecha de la ronda que los ganó y el resto atenuados con su regla, y después, bajo **Velocidad**, tu media, el récord de cada idioma que hayas practicado, la precisión media, las últimas 20 rondas (haz clic en una barra para ver la velocidad, la precisión y el tiempo de esa ronda) y las más recientes; **Ajustes → Análisis** muestra cuánto fallas cada tecla de letra (o, con **Velocidad** junto a **Teclas**, cuánto más lenta o más rápida que tu media es cada una), cada dedo (ocho barras, sin los pulgares) y cada mano, y tus consejos; **Ajustes → Ranking** tiene el nombre con el que participas (vacío: no participas) y muestra los 20 primeros del idioma y la colección que elijas, con tu fila en rosa.

En **Consejos**, usa las flechas para leer hasta cuatro consejos, uno por tarjeta. Puedes recorrer el mazo en bucle en ambos sentidos. Si tienes activado Reducir movimiento, las tarjetas cambian sin animación. Los consejos nombran los dedos según las posiciones de las letras en QWERTY, que comparten los teclados español y estadounidense.

Mira [`examples/Programming.json`](examples/Programming.json) para un ejemplo listo para importar. [`examples/AIProgramming.es.json`](examples/AIProgramming.es.json) es uno más grande en español: 64 tácticas para programar con IA, cada una etiquetada con la lectura que la inspira ([fuentes](examples/AIProgramming.es.sources.md)).

## Tus datos

En Windows, todo se queda en tu ordenador hasta que escribas un nombre en **Ajustes → Ranking**. Mientras tengas un nombre (en macOS, uno aleatorio desde el principio), tras cada ronda que cuenta la app envía ese nombre, un identificador aleatorio de tu ordenador, el idioma, la colección, las ppm y la precisión al servidor del ranking (un Worker de Cloudflare, [`server/`](server/)), que solo guarda tu mejor ronda de cada ranking. La pestaña **Ranking** lee el ranking del mismo servidor. Vacía el nombre para detener las dos cosas; para borrar tus filas del servidor, abre una issue.

| Qué | Dónde |
|---|---|
| Rondas terminadas | `~/Library/Application Support/AiberTyper/history.json` |
| Aciertos, fallos y tiempo por tecla (totales por tecla, incluida la tecla que pulsaste en su lugar y el tiempo sumado; sin registro de lo que escribiste. Una versión anterior que lea este archivo descarta los tiempos) | `~/Library/Application Support/AiberTyper/stats.json` |
| Tus colecciones | `~/Library/Application Support/AiberTyper/Colecciones/` |
| Idioma, colección, favoritas, atajo | `defaults read com.aiber.AiberTyper` |

`brew uninstall --zap aibertyper` lo borra todo. Sin Homebrew, borra la app y las rutas de arriba.

En Windows los mismos archivos viven en `%APPDATA%\AiberTyper`: `history.json`, `stats.json`, `Colecciones\` y `settings.json` (idioma, colección, favoritas, atajo, y el nombre y el identificador del ranking cuando participas). `history.json` y `stats.json` tienen el mismo formato en los dos sistemas, así que puedes copiarlos de un ordenador a otro. Desinstalar conserva esta carpeta; bórrala para eliminar tus datos.

## Compilar desde el código

Basta con Swift 5.10 y las Command Line Tools; no hay dependencias.

```sh
src/mac/test.sh    # autocomprobación, debe imprimir "self-check OK"
src/mac/build.sh   # genera build/AiberTyper.app (UNIVERSAL=1 para arm64 + x86_64)
open build/AiberTyper.app
```

El inicio de sesión apunta a la app desde la que marcas la casilla, así que la compilación de desarrollo en `build/` se registra a sí misma si marcas **Abrir al iniciar sesión** mientras la ejecutas (también en Windows). Desmárcala antes de borrar esa compilación.

La app de Windows está en [`src/windows/`](src/windows): Go, sin dependencias, Win32 y GDI+ (sin vista web). Se compila desde macOS, Linux o Windows:

```sh
src/windows/build.sh   # genera build/windows/AiberTyper.exe
src/windows/test.sh    # sus tests, incluidos los vectores exportados del código Swift
```

El código Swift es la referencia de las dos apps. `src/mac/export-shared.sh` exporta de él las colecciones incluidas y los vectores de test a `src/windows/shared`, y el CI falla cuando están desactualizados o cuando el port en Go no coincide con ellos.

`src/mac/readme-assets.sh` renderiza el banner, las capturas y los GIF de [`docs/assets`](docs/assets) con las vistas reales de la app. Las notas para contribuir están en [`AGENTS.md`](AGENTS.md), el vocabulario en [`GLOSSARY.md`](GLOSSARY.md), el benchmark en [`src/mac/bench.sh`](src/mac/bench.sh) (cerca de un minuto; falla si se pasa del presupuesto) y el trabajo previsto en [`ROADMAP.md`](ROADMAP.md) (en inglés).

<details>
<summary><b>Publicar una versión</b></summary>

Sube una etiqueta como `v0.2.0` sobre `main` (`git tag -a v0.2.0 origin/main -m "AiberTyper 0.2.0" && git push origin v0.2.0`, o **Draft a new release** con destino `main`); las etiquetas sobre cualquier otro commit se rechazan. El [workflow de release](.github/workflows/release.yml) ejecuta la autocomprobación, compila una app universal, publica `AiberTyper-0.2.0.zip` y `AiberTyper-0.2.0-windows-x64.zip` en GitHub Releases y actualiza el cask en [AitorBermeRuiz/homebrew-tap](https://github.com/AitorBermeRuiz/homebrew-tap).

Secretos del repositorio que lee (todos opcionales):

| Secreto | Para qué |
|---------|----------|
| `HOMEBREW_TAP_TOKEN` | Token fine-grained con *Contents: read and write* sobre `homebrew-tap`; sin él no se actualiza el tap. |
| `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `MACOS_SIGN_IDENTITY` | Certificado Developer ID Application (`.p12` en base64), su contraseña y su nombre. Sin ellos la app se firma ad hoc. |
| `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID`, `NOTARY_PASSWORD` | Apple ID, team id y contraseña específica de app para la notarización (necesita también los secretos del certificado; los tres o ninguno). Una vez configurados, el cask deja de quitar la marca de cuarentena. |

| `SIGNPATH_API_TOKEN` | Token de la API de SignPath de un usuario con permiso para enviar firmas; junto con la variable del repositorio `SIGNPATH_ORGANIZATION_ID`, firma el exe de Windows (ver [Code signing policy](#code-signing-policy)). Sin él el exe no se firma. |

</details>

## Code signing policy

Firma de código gratuita de [SignPath.io](https://about.signpath.io), certificado de [SignPath Foundation](https://signpath.org).

- Solo se firma `AiberTyper.exe`, compilado desde este repositorio por el [workflow de release](.github/workflows/release.yml). Cada solicitud de firma se aprueba a mano.
- Autores y revisores: [Aitor Bermejo Ruiz](https://github.com/AitorBermeRuiz)
- Aprobadores: [Aitor Bermejo Ruiz](https://github.com/AitorBermeRuiz)
- Privacidad: el programa de Windows, el que se firma con SignPath, no transfiere información a otros sistemas en red salvo que lo pida expresamente el usuario o quien lo instala o lo usa. El instalador descarga la app desde GitHub; la app de Windows en sí no hace ninguna petición de red salvo que el usuario entre en el ranking en línea escribiendo un nombre en **Ajustes → Ranking**. Entonces envía ese nombre, un identificador aleatorio del PC y cada ronda que cuenta al servidor del ranking, y lee de él el ranking, hasta que el usuario vacíe el nombre. La app de macOS envía cada ronda que cuenta al ranking en línea con un nombre aleatorio salvo que el usuario vacíe el nombre en **Ajustes → Ranking**.

## Licencia

[MIT](LICENSE). Las skills de agente en `.agents/skills/` mantienen sus propias licencias MIT.

<div align="center">
<br/>
<img src="design/brand/logo.svg" width="48" alt="Logo de Aiber" />
<br/>
<sub>Un producto <strong>Aiber</strong> · <a href="#top">volver arriba ↑</a></sub>
</div>
