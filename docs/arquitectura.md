# Arquitectura

Cómo conseguir el texto más correcto en el menor tiempo y con el menor peso. Sale de cuatro informes independientes (dos de Claude y dos de GPT-6.3 Astra), una revisión crítica posterior de Astra y mediciones en un M5 Pro. **Aún no hay nada construido.**

Etiquetas: **[M]** medido, **[D]** documentado o leído en el código, **[E]** estimado.

## En una imagen

```
 TECLA ──► COORDINADOR ──► MICRO (Core Audio) ──► audio en disco
              │    │                                   │
              │    └──► CONTEXTO (pantalla + proyecto) │
              │              │ hasta 30 palabras       │
              │              ▼                         ▼
              │        ┌───────── AUXILIAR DE VOZ ─────────┐
              │        │ Parakeet Ultra, 2 pasadas a la vez │
              │        │   sin lista  +  con lista          │
              │        └────────────────┬──────────────────┘
              │                         ▼
              │        FUSIÓN ► CORRECTOR ► LIMPIEZA ► HISTORIAL
              ▼                                           │
        comprueba el destino ◄────────────────────────────┘
              ▼
            PEGA  (y Return, solo si lo pediste)
```

## Dos procesos

| Proceso | Qué hace | Memoria objetivo |
|---|---|---|
| **App** | Menú, botones, micro, contexto, texto, pegado, historial | 40 MB o menos, siempre |
| **Auxiliar de voz** (XPC) | Solo el modelo. Nace al tocar el botón y se cierra tras 60 s sin uso | 90 MB más ~640 MB del chip neuronal, mientras existe |

- Cerrar el proceso es la única forma segura de devolver toda la memoria: al descargar el modelo sin cerrarlo quedaban 59-135 MB [M].
- Arrancar un proceso con el modelo cuesta 0,15-0,33 s [M], que tapa tu voz mientras empiezas a hablar. La primera vez tras instalar tarda 9-13 s [M]: se prepara en ese momento.
- Si el modelo falla, la app y el audio siguen vivos y se reintenta.
- **Por validar:** se midió un proceso normal, no uno XPC. Antes de comprometernos hay que montarlo sin Xcode, firmarlo, interrumpirlo y comprobar que devuelve la memoria. Si no compensa, un solo proceso.

## Módulos

| Módulo | Contenido | Regla |
|---|---|---|
| **Core** | Estados del dictado, selección de palabras, fusión, corrector, limpieza | Sin macOS; todo se prueba sin abrir la app |
| **App** | Interfaz, botones, audio, contexto, pegado, SQLite | No enlaza el modelo |
| **SpeechHelper** | Parakeet Ultra con FluidAudio recortado | Único que conoce el motor |

FluidAudio sin voz sintética, diarización ni normalizador (`traits: []`): el ejecutable baja de 17,8 a 4,3 MB [M]. Versión fijada y modelo verificado por SHA-256.

## Mandos y micro

El mando (⌘ derecho, DJI o menú) y el micro (Mac, DJI u otro) son piezas separadas. Sin DJI, la app no usa Bluetooth.

**El mayor riesgo del DJI, no de la app.** En el DJI Mic Mini, abrir su micro por Bluetooth corta los botones [D]. En el Mic 3 no lo sabemos. Se prueba antes que nada, en este orden:

| Opción | Botones | Voz | A favor | En contra |
|---|---|---|---|---|
| **A** | RFCOMM, canal 12 | Micro Bluetooth del DJI | Lo más simple | Puede cortarse |
| **B** | Bluetooth LE | Micro Bluetooth del DJI | Verificado en un Mic 3 por DJIMicKit (MIT) [D] | Falta probarlo grabando; no documenta el botón de enlace |
| **C** | RFCOMM | El audio que viaja por ese mismo canal | En el Mic Mini da 48 kHz y no corta botones [D] | En el Mic 3 el formato es distinto; no sabemos si lleva audio |
| **D** | RFCOMM | Micro del Mac | Ya funciona con tu micro | Peor si te alejas |

- Nunca se usan los canales 10 y 11: bloquearon un Mic Mini [D].
- Los sonidos de aviso salen por el Mac, nunca por el DJI.
- Si se pierde un botón, siempre se puede parar con un atajo de teclado o desde la píldora.

**Audio.** Core Audio directo sobre el micro elegido. Se consulta el formato real que entrega y se convierte a 16 kHz mono fuera del hilo de audio, que solo copia muestras. Se escribe a disco cada 250 ms. Si se llena el disco, se pierden muestras o cambia el micro, se conserva lo captado y no se envía. El aviso suena cuando ya entra voz real: perder 150 ms borra palabras como «Crea» o «Busca» [M]. El micro nunca queda abierto en secreto.

## Estados del dictado

Son dos piezas separadas, para que un dictado nuevo no pise al anterior:

- **Captura**, solo una a la vez: `Reposo → Abriendo → Grabando → Cerrando`
- **Cola de entregas**, en orden: `Transcribiendo → Pegando → Terminado`

Cada dictado lleva su propio destino, su permiso de envío y su cancelación.

| Suceso | Respuesta |
|---|---|
| Naranja otra vez en los primeros 300 ms | Cancela |
| Enlace repetido en 400 ms | Se ignora |
| Naranja mientras transcribe | Empieza otro dictado; se entregan en orden |
| Enlace mientras transcribe | Marca para enviar el último dictado terminado, si no hay otro grabando |
| Enlace mientras graba | Termina ese dictado y lo marca para enviar |
| `Esc` | Descarta el que se graba o, si no hay, el último de la cola |
| Se desconecta el micro | Transcribe lo captado y nunca envía |
| Cambias de app o de campo | Ese dictado ya no se pega ni se envía solo, aunque vuelvas: historial y aviso |
| El Mac se suspende | Igual: guarda, sin pegar al despertar |

Empezar otro dictado no cancela los anteriores. Solo los cancelan `Esc` o perder el destino.

## Del audio al texto

1. **Nivel.** Si la voz llega muy baja, se sube. Con 30 dB menos fallaban 14 de 20 frases y al igualarlo casi todo volvía [M].
2. **Silencio.** 0,3 s delante y detrás: 0,1 y 0,5 fueron peores [M].
3. **Dos pasadas a la vez.** Una sin lista y otra con tus palabras. A la vez tardan 84 ms, frente a 48 de una sola [M]. Los textos se compararon ejecutándolas seguidas; falta confirmar que a la vez salen iguales.
4. **Fusión.** Manda el texto sin lista. El otro solo puede aportar una palabra de la lista que se parezca a lo oído, y **se cambia solo esa palabra, nunca lo de alrededor**. Negaciones, cifras y comandos están protegidos desde aquí: el prototipo cambiaba el bloque entero y podía borrar un «no». En esas 20 frases y 24 trampas, el prototipo recuperó Supabase, merge y refactor, y rechazó los daños que aparecieron [M]. Se ajustó con esas mismas frases. Falta README, que necesita su forma hablada («ridmi»).
5. **Corrector por sonido.** No toca palabras válidas en español. Así «el Inter», «línea» y «Jason» se quedan como están. La contrapartida: «pásale el linter» puede salir mal hasta que lo corrijas y lo aprenda.
6. **Limpieza con reglas.** Quita «eh» y repeticiones; resuelve «el martes, no, perdona, el jueves»; ordena listas y números. Nunca toca negaciones, cifras, rutas, comandos ni citas.
7. **Original guardado.** Cada cambio se puede deshacer.

**Más de 15 s.** Se transcribe por adelantado mientras hablas, sin mostrar texto a medias, con **una sola pasada sin lista** y después el corrector. Así, un minuto tarda 91 ms al terminar en vez de 441, con el mismo texto [M]. FluidAudio no permite ese adelanto con lista de palabras [D], así que un dictado largo acertará menos términos al principio. Límite: 5 minutos.

## Las 30 palabras

Se eligen mientras hablas, desde un índice en memoria. Máximo 30, **sin rellenar**: las que no vienen al caso estropean el texto [M].

| Fuente | Puntos | Máximo |
|---|---|---|
| Selección o texto junto al cursor | 5 | 10 |
| Tu vocabulario, por uso y recencia | 4 | 12 |
| Resto de la ventana | 2 | 6 |
| Archivos y nombres del proyecto que autorices | 2 | 6 |
| Lista técnica, solo programando | 1 | 6 |

- Leer la pantalla tiene un límite de 40 ms. Si no responde, se usa tu vocabulario.
- Apps como Claude o Slack (Electron) necesitan activar antes su accesibilidad; tarda 2 s [D] y puede cambiar su rendimiento, así que se hace al entrar en la app y solo en las que permitas.
- Nunca lee contraseñas ni apps excluidas. El contexto se olvida al terminar.

**Aprendizaje.** Una corrección cuenta como voto si es una palabra parecida. Con dos votos en dictados distintos entra en tu lista. Deshacer resta votos y bloquea la pareja.

## Pegado e historial

1. El texto se guarda en SQLite **antes** de pegar.
2. Se comprueba que sigues en la misma app y campo.
3. Se pega con ⌘V. El portapapeles se restaura cuando la app ya ha leído el texto y solo si nadie lo cambió.
4. **Return, solo si lo pediste y se ve que el texto ha entrado** en ese campo. Enviar ⌘V no demuestra que se haya pegado [D].

- Si la app no deja comprobarlo, el texto queda pegado y la píldora pide otro toque de enlace para enviar. Nunca hay Return con texto vacío o destino dudoso.
- macOS puede pedir permiso para leer el portapapeles [D]. Sin él, pega pero no restaura.
- Si la app se cierra de golpe, recupera el audio al volver. Nunca pega ni envía por su cuenta.
- El audio se borra a las 24 h.

## Presupuesto

Desde que tocas para terminar hasta que ves el texto, en frases de hasta 15 s:

| Etapa | Normal | Casi siempre (p95) | Base |
|---|---|---|---|
| Llega el botón | 30 ms | 60 ms | [E] |
| Cola de voz | 100 ms | 130 ms | diseño |
| Dos pasadas | 85 ms | 140 ms | [M] 84 y 98, más margen |
| Fusión, corrector y limpieza | 10 ms | 25 ms | [E] |
| Guardar, comprobar y pegar | 20 ms | 60 ms | [E] |
| La app lo dibuja | 30 ms | 100 ms | [E] |
| **Total** | **~275 ms** | **≤ 500 ms** | |

## Banco de pruebas

Decide él, no la intuición. Las 20 frases quedan como prueba rápida; no bastan para demostrar nada.

- **Dos grupos separados.** Para ajustar: unas 300 grabaciones. Reservado, que solo se mira antes de publicar: 300 normales, 100 trampas, 100 con términos y 30 sin voz. Incluye susurros y ruido.
- **Poco a poco.** Salen del uso diario, si las autorizas, y se quedan en tu Mac.
- **Hasta completarlo**, los límites de abajo son provisionales y el envío automático se activa app por app, tras probarlo en cada una.
- **Listas reales:** las elige la app, nunca a mano.

| Bloquea la publicación si, en el grupo reservado, | Límite |
|---|---|
| Daña una frase normal | más de 0 de 300 |
| Cambia una trampa | más de 1 de 100 |
| Acierta tus términos | menos del 95 % |
| Altera una negación o una cifra | 1 |
| Escribe algo sin voz | 1 |
| Tiempo p95 hasta ver el texto | más de 500 ms |

## Donde los modelos no coincidieron

| Tema | Opciones | Decisión y motivo |
|---|---|---|
| Pasadas | Una (Astra) o dos (Claude) | **Dos**: 36 ms más y evita daños de la lista [M]. Si el banco grande no lo confirma, una |
| Procesos | Uno (Astra) o dos (Claude) | **Dos**, si pasa la prueba de montaje: el modelo no devuelve toda la memoria [M] |
| Audio | AVAudioEngine (Astra) o Core Audio (Claude) | **Core Audio**: elige el micro sin tocar la salida |
| Pegado | Accesibilidad primero (Astra) o ⌘V (Claude) | **⌘V**: algunas apps aceptan el otro sin escribir nada |
| Descargar el modelo | 60 s (Astra) o 5 min (Claude) | **60 s**: recargar no se nota |

## Descartado

Micro siempre abierto, texto parcial en pantalla, teclear letra a letra, capturas de pantalla, modelo de lenguaje por defecto y modelo siempre cargado.
