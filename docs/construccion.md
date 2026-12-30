# Plan de construcción: v0.1.0 de una sola vez

Acordado entre Claude y GPT-6.3 Astra en dos rondas. **No empieza hasta el visto bueno.**

## Qué trae la v0.1.0

Una única versión pública con todo esto:

- **Dictar en cualquier app**, con el micro del Mac o cualquier otro. El DJI es opcional.
- **Empezar y terminar** con el teclado, los botones del DJI o el menú. Mando y micro se combinan como quieras.
- **Vocabulario propio**, contexto de pantalla y aprendizaje de tus correcciones.
- **Limpieza:** muletillas, «el martes, no, el jueves», listas, números, nombres de código y modo literal.
- **Estilo según la app** y fragmentos («mi correo»).
- **Órdenes de voz** y reescribir por voz lo seleccionado.
- **Historial**, reintentar, recuperar tras un cierre y borrado del audio a las 24 h.
- **Bienvenida** con permisos, prueba de micro y ajustes.

**Fuera, a propósito:** reuniones. El historial y el audio largo quedan preparados para añadirlas después.

## Sin DJI

| | Solo Mac | Con DJI |
|---|---|---|
| Micro | El del Mac u otro conectado | El del DJI o el del Mac |
| Empezar y terminar | ⌘ derecho | Botón naranja o ⌘ derecho |
| Terminar y enviar | ⌘ derecho + Return | Botón de enlace |
| Bluetooth | Ni se usa ni se pide permiso | Solo si activas el DJI en ajustes |

**⌘ derecho, una sola tecla:**

| Gesto | Qué hace |
|---|---|
| Mantener y hablar | Termina al soltar |
| Toque corto (menos de 250 ms) | Manos libres; otro toque termina |
| Con otra tecla (⌘C) | Nada: el atajo normal funciona y se borra el audio provisional |
| `Esc` | Cancela |

Se puede cambiar. Los 250 ms son una hipótesis que se ajusta en la primera sesión. El micro se abre al pulsar para no perder la primera palabra, así que puede encenderse un instante al usar ⌘C con la tecla derecha. Si molesta, se retrasa 80 ms.

**Enlace en reposo** sigue siendo Return, solo sin dictados pendientes. Se ignoran los toques con más de 1 s de retraso y los que lleguen de una conexión anterior.

## Olas

| Ola | Quién | Qué hace |
|---|---|---|
| **0. Base** | Integrador (Astra) | App mínima firmada que graba, llama al auxiliar y pega de verdad. Coordinador, contratos, simuladores y pruebas |
| **0b. Contigo, 20-30 min** | Integrador y tú | Permisos, ⌘ derecho, micro del Mac, DJI y las 20 frases con los dos micros |
| **1. En paralelo** | Seis agentes | Tabla siguiente |
| **2. Unión** | Integrador (Astra) | Reescritura por voz, todo junto y pruebas de fallos |
| **3. Revisión cruzada** | Claude Opus y Astra | Cada uno revisa el conjunto por separado |
| **4. Contigo, uso real** | Integrador y tú | Un día de uso, correcciones, mediciones y publicación |

| Agente de la ola 1 | Modelo | Carpeta | Se da por terminado si |
|---|---|---|---|
| **A. Voz** | Astra | `SpeechHelper/` | Las dos pasadas a la vez dan lo mismo que seguidas; si se cae, se recupera; se cierra solo |
| **B. Micro y mandos** | Astra | `Capture/`, `Triggers/` | Conserva el audio si se desconecta o se llena el disco; sin DJI no toca Bluetooth |
| **C. Destino** | Astra | `Destination/` | Cero envíos o pegados en el sitio equivocado en la app de prueba |
| **D. Lenguaje** | Claude Opus | `Language/` | Las frases de prueba y las trampas dan el resultado esperado |
| **E. Interfaz** | Claude Opus | `Interface/` | Todas las pantallas funcionan, también sin permisos o sin modelo |
| **F. Datos** | Integrador (Astra) | `Persistence/`, `App/` | Sobrevive a cierres forzados y borra a las 24 h |

El reparto por modelos es criterio de ingeniería: no hay mediciones de cuál programa mejor aquí.

## Reglas entre agentes

- Cada uno trabaja en su copia y su rama, desde el mismo commit, y solo en sus carpetas.
- Los contratos, el esquema de datos, `Package.swift` y el montaje solo los cambia el integrador. Quien necesite un cambio lo pide con el motivo y una prueba que falle.
- Se une en trozos pequeños que compilan, en este orden: B, A, C, D, E.
- Las mediciones se hacen solas, sin nada más compilando.
- Todos los commits llevan la misma autoría, la del dueño del repositorio.
- Nadie usa tu voz, tus permisos ni datos privados fuera de las sesiones contigo.

## Contratos

| Contrato | Responsabilidad |
|---|---|
| `Trigger` | Convierte teclado, DJI o menú en gestos: pulsar, soltar, alternar, enviar, cancelar |
| `Recorder` | Graba un dictado y devuelve el archivo, aunque quede incompleto |
| `Speech` | Prepara el modelo y devuelve las dos transcripciones |
| `Destination` | Reconoce el campo, lee el contexto, pega y dice si lo ha comprobado |
| `TextEngine` | Elige palabras y decide si es texto, orden o reescritura |
| `Store` | Guarda, recupera y aprende |
| `Rewriter` | Reescribe lo seleccionado |

El audio pasa al auxiliar por el mismo archivo que se está grabando. XPC solo lleva órdenes y cuántas muestras están ya confirmadas.

**Reescribir por voz:** paras, la píldora muestra la propuesta y otro toque la acepta. `Esc` la descarta. Si la selección ha cambiado, no escribe.

## Puertas para publicar

Todas en verde, o no hay v0.1.0.

| Puerta | Se comprueba |
|---|---|
| Construcción | Compila, pasa las pruebas y se monta desde una copia limpia |
| Identidad | Firma válida; al actualizar, macOS no vuelve a pedir permisos |
| Estados | 10.000 secuencias simuladas sin entregas duplicadas |
| Audio | Mac y DJI: primera palabra, desconexión y recuperación |
| Mandos | ⌘C y demás atajos intactos; 50 dictados con DJI o alternativa validada |
| Seguridad | Cero envíos erróneos, ni con cambios de app, contraseñas o suspensión |
| Funciones | Todas las de la lista de arriba |
| Privacidad | Funciona sin internet tras instalarse; ningún dato tuyo en el repositorio |
| Calidad | Cero daños graves; resultados publicados con el número de frases |
| Rendimiento | 500 ms o menos en el 95 % de las frases cortas; 40 MB o menos en reposo |
| Publicación | Apache 2.0, créditos, autoría y versión 0.1.0 |

**Si una puerta falla dos veces**, se para, la revisa el otro modelo y se simplifica. Nunca se baja el listón en silencio.

**La excepción honesta:** las 530 frases reservadas no se reúnen en una tarde. La v0.1.0 sale con resultados provisionales, indicando cuántas frases hay, y con el envío automático activado solo en las apps probadas.

## Qué puede salir mal, por orden

1. Apps que no dejan leer su contenido.
2. ⌘ derecho se activa sin querer.
3. El micro del Mac se entiende peor que el DJI: aún no se ha medido con tu voz.
4. La memoria o la primera palabra no cumplen.
5. Los botones del DJI se cortan al grabar con él.
6. Problemas de firma o del auxiliar.
7. Fallos de concurrencia: menos probables, pero los más graves.
