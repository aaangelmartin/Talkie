# Talkie: plan

Dictado para Mac: tocas una tecla, hablas y el texto aparece donde tienes el cursor. Funciona con el micro del Mac y, si lo tienes, con los botones del DJI Mic 3. Privado, ligero y pensado para español con términos técnicos.

**Estado:** investigación. No hay nada construido. El motor de voz ya está elegido con las [frases de prueba](frases.md): Parakeet Ultra. Lo marcado con ❓ sigue abierto. El cómo está en la [arquitectura](arquitectura.md) y el reparto del trabajo en [construcción](construccion.md).

## Principios

1. **Nunca inventa.** Ante la duda, deja lo que oyó.
2. **Nunca pierde un dictado.** Si no puede pegar, lo guarda en el historial y lo copia.
3. **Todo se queda en el Mac.** Ni audio, ni texto, ni contexto salen a internet.
4. **Una tecla o un botón.** Sin DJI funciona completo; con él, no hace falta el teclado.

## Los botones del DJI (opcional)

Sin DJI se usa ⌘ derecho: mantener para hablar o tocar para manos libres. Detalles en [construcción](construccion.md#sin-dji).

El micro solo permite dos gestos seguros. Mantener pulsado apaga o empareja, y el doble toque en enlace puede cambiar el modo inalámbrico.

| Momento | Naranja | Enlace |
|---|---|---|
| En reposo | Empieza a dictar | Return |
| Dictando | Termina y pega | Termina, pega **y envía** |

- **Riesgo principal:** puede que los botones dejen de llegar mientras el Mac graba con el DJI. Se prueba antes de construir y hay cuatro opciones preparadas.
- Si la app no puede comprobar que el texto ha entrado, no pulsa Return: pide otro toque de enlace.
- El naranja también enciende y apaga la grabación interna del micro. La app usa ese estado para detectar toques perdidos.
- El micro guardará un archivo por dictado. No sabemos evitarlo por Bluetooth.
- `Esc` cancela.
- Se puede usar el DJI como mando y el micro del Mac para la voz, o al revés.

## Qué pasa en cada dictado

1. **Tocas.** Se abre el micro, arranca el modelo y se lee el contexto, todo a la vez.
2. **Suena el aviso** cuando ya entra tu voz de verdad.
3. **Hablas.** Una píldora pequeña muestra el nivel de sonido.
4. **Tocas otra vez.** El modelo transcribe dos veces a la vez, sin y con tus palabras, y se queda con lo mejor de cada una.
5. **Se corrige y se limpia** con reglas, sin tocar cifras, negaciones ni comandos.
6. **Se guarda y se pega.** Objetivo: unos 0,3 s desde el toque, y casi siempre menos de 0,5 s.
7. **Aprende** si corriges alguna palabra, y a los 60 s sin uso libera la memoria.

## Funciones

Comparado con Wispr Flow, Granola Voice Typing y ElevenAI (11.ai). «?» significa que no lo encontré en las páginas leídas.

| Función | Wispr | Granola | ElevenAI | Talkie |
|---|---|---|---|---|
| Dictar en cualquier app | Sí | Sí | Sí | **Fase 1** |
| Manos libres | Sí | Sí | ? | **Fase 1**, con el DJI |
| Funciona sin internet | ? | No | No | **Fase 1** |
| Cancelar | Sí | Sí | ? | **Fase 1** |
| Historial y volver a pegar | Sí | Sí | ? | **Fase 1** |
| Reintentar con el audio guardado | ? | Sí, 24 h | ? | **Fase 1** |
| Vocabulario propio | Sí | Sí | Sí | **Fase 2** |
| Contexto de pantalla | Sí | Sí | ? | **Fase 2** |
| Aprender de tus correcciones | Sí | Sí | ? | **Fase 2** |
| Quitar muletillas | Sí | Sí | Sí | **Fase 3** |
| «El martes, no, el jueves» | Sí | ? | ? | **Fase 3** |
| Listas y párrafos | Sí | Sí | ? | **Fase 3** |
| Modo literal | Sí | ? | Sí | **Fase 3** |
| Nombres de código (`getUserById`) | Sí | Sí | ? | **Fase 3** |
| Estilo según la app | Solo en inglés | Sí | ? | **Fase 3** |
| Fragmentos («mi correo») | Sí | Sí | ? | **Fase 3** |
| Reescribir lo seleccionado por voz | Sí | ? | ? | **Fase 4** |
| Mezclar idiomas | Uno por dictado | Sí | ? | ❓ |
| Susurrar | Sí | ? | ? | ❓ |
| Notas de reuniones | Sí | Sí | Sí | **Fase 5**, a futuro |
| Equipos, sincronización, móvil | Sí | Sí | ? | No |

## Órdenes de voz

Solo cuentan si son lo único que dices: «borra eso», «envíalo», «nueva línea». Dentro de una frase son texto normal.

## Seguridad y privacidad

- Permisos: micrófono, Bluetooth y Accesibilidad. macOS puede pedir también el del portapapeles.
- El audio se borra a las 24 h; el historial, cuando quieras.
- Return nunca se pulsa solo: siempre lo pides tú, con el botón o por voz.
- Si cambias de app mientras transcribe, no pega ni envía: guarda el texto y avisa.
- No pega en campos de contraseña.

## Entregas

| Entrega | Qué incluye |
|---|---|
| **v0.1.0** | Todo lo de las fases 1 a 4 de la tabla de funciones, en una sola versión |
| **A futuro** | Reuniones (fase 5) |

Las fases quedan como orden interno de trabajo, no como versiones. El reparto y las condiciones para publicar están en [construcción](construccion.md).

**Objetivos de calidad:** texto a la vista en menos de medio segundo, ningún daño en 300 frases normales, 40 MB o menos en reposo y unos 700 MB al dictar.

## Stack

Todo en Swift, solo para Apple silicon y macOS 26 o posterior. Sin Electron, Rust ni servidor.

| Pieza | Tecnología |
|---|---|
| Barra de menús y píldora | AppKit |
| Ajustes e historial | SwiftUI |
| Botones del DJI | IOBluetooth o Bluetooth LE, según la prueba con el DJI |
| Audio del micro | Core Audio |
| Transcripción | Parakeet Ultra con FluidAudio, en un proceso auxiliar |
| Contexto y pegado | Accesibilidad, portapapeles y CGEvent |
| Corrección y limpieza | Swift propio |
| Reescritura (fase 4) | Modelo local de Apple |
| Historial y vocabulario | SQLite, incluido en macOS |
| Compilación | Swift Package Manager y un script, sin Xcode |

**Firma:** un certificado propio y estable, creado una vez en tu Mac, para que macOS no vuelva a pedir permisos en cada versión. Para que otros la instalen sin avisos hará falta una cuenta de desarrollador de Apple.

**Licencia:** Apache 2.0. Se conservan los créditos de los proyectos MIT que se reutilicen.

## Reuniones (fase 5)

Aprovecha el motor, el vocabulario y el historial. Lo nuevo:

- **Audio del Mac:** capturar a los demás con Core Audio, además de tu micro.
- **Quién habla:** «yo» y «los demás» sale de separar las dos fuentes. Para distinguir a cada persona, FluidAudio incluye modelos que habrá que probar.
- **Resumen:** el modelo local de Apple puede quedarse corto en reuniones largas. Habrá que probar otro local o, solo si lo eliges, uno en la nube.
- **Consentimiento:** avisar a los demás de que se transcribe.

Desde la v0.1.0, el motor aceptará audio largo y el historial distinguirá dictados de reuniones, para no rehacerlo después.

## Decisión del modelo: Parakeet Ultra

Medido el 30-12-2026 con 20 frases grabadas con el DJI por Bluetooth, en un M5 Pro. El Mac estaba ocupado, por eso los tiempos son rangos.

| | TinyASR | Apple | Parakeet Redux | Parakeet v3 | **Parakeet Ultra** | Qwen3-ASR 1.7B |
|---|---|---|---|---|---|---|
| Español normal | Flojo | Muy bien | Bien, con fallos raros | Muy bien | **Casi perfecto** | Bien |
| Términos técnicos | Flojo | Regular | Regular | Bien | **Muy bien** | Muy bien |
| Mejora con vocabulario | Apenas | No | Algo | Sí | **Sí, mucho** | Sí |
| Descarga | 40 MB | La gestiona macOS | 213 MB | 461 MB | 603 MB | 2,35 GB |
| Memoria cargado | ~130 MB | 7 MB en la app, más un proceso aparte | ~140 MB (pico 320) | ~550 MB | ~700 MB | 3,5 GB (pico) |
| Carga | 0,1 s | 0,1-0,3 s, con la primera frase | 1,5 s + 7 s la primera frase | 0,3 s | 0,3 s | Sin medir |
| Tiempo por frase | ~50 ms | 95-175 ms | 60-140 ms | 60-130 ms | 60-140 ms | 230-350 ms |

- **Reposo:** el modelo se descarga de la memoria y vuelve en 0,2-0,45 s. Sin él, el programa de prueba ocupaba unos 60 MB.
- **Chip:** neuronal, no la gráfica. En la gráfica, la primera frase tardó casi 8 s.
- **Silencio:** añadir 0,3 s al principio y al final del audio. Sin eso, Parakeet v3 dejó una frase vacía.
- **Alternativa ultraligera:** el motor de Apple, como opción futura. Buen español, pero ignoró el vocabulario y escribe «cómic» por «commit».
- **Fallo conocido:** «pásale el linter» sale «pasle el Inter». Lo arregla el corrector, solo si estás programando.
- **Licencias:** el modelo es CC BY 4.0, con uso comercial si se cita a los autores (Moondream y NVIDIA). FluidAudio es Apache 2.0.
- **Reentrenarlo** pediría una GPU de NVIDIA, que se puede alquilar. Usarlo, no.

## Lo que aún no sabemos

- Si Ultra acierta igual con más dictados: solo hay 20 frases y una grabación.
- Si el contexto de pantalla elige bien la lista corta de palabras.
- Cuánto tarda la primera carga tras instalar la app.
- **Cómo te entiende con el micro del Mac:** todo se midió con el DJI.
- **Si los botones siguen llegando mientras se graba con el DJI.**
- Cuánto tarda el micro en activarse y si se come la primera palabra.
- Qué texto dejan leer Claude, ChatGPT, los editores y la terminal.
- Si se puede dictar en español con frases enteras en inglés sin cambiar de idioma.

## Piezas reutilizables

- **DJIMicKit** (MIT): lectura del botón naranja del Mic 3 por Bluetooth LE.
- **MicPilot** (MIT): lectura de los botones del DJI por Bluetooth. Hay que conservar los créditos y cerrar MicPilot al usar Talkie.
- **TinyDictate** (GPL-3): sirve de referencia, pero copiar su código obligaría a publicar Talkie con esa licencia.

## Fuentes

- Wispr Flow: [funciones](https://wisprflow.ai/features), [contexto](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness), [idiomas](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages), [estilos](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles)
- Granola: [Voice Typing](https://docs.granola.ai/help-center/voice-typing/intro)
- ElevenAI: [documentación](https://elevenlabs.io/docs/eleven-ai/overview)
- Parakeet Ultra: [modelo original](https://huggingface.co/moondream/parakeet-ultra), [versión para Mac](https://huggingface.co/FluidInference/parakeet-ultra-coreml)
- FluidAudio: [código](https://github.com/FluidInference/FluidAudio)
- TinyASR: [modelo y resultados](https://huggingface.co/TelegramMessenger/TinyASR)
