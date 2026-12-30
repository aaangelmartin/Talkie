# Desarrollo de Talkie · ola 0

Mac con Apple Silicon, macOS 26 o posterior y Command Line Tools con Swift 6.2 o posterior. Ejecuta las órdenes desde la raíz. SwiftPM necesita red la primera vez. Solo SpeechHelper enlaza FluidAudio, con los rasgos opcionales desactivados.

```sh
scripts/check build
scripts/check states
scripts/check sign
```

La primera orden compila en release, ejecuta las pruebas y monta `.build/Talkie.app`. Las otras repiten las 10.000 secuencias con reloj simulado y verifican la firma de ambos procesos. Para una sola tarea usa `scripts/build`, `scripts/test`, `scripts/bundle` o `scripts/sign`. El ejecutable de pruebas usa precondiciones activas en release y funciona sin XCTest, micro, permisos ni modelo. La firma ad hoc por defecto comprueba integridad. La estabilidad de permisos se prueba aparte.

## Prueba local sin micro

```sh
app=.build/Talkie.app/Contents/MacOS/Talkie
"$app" --idle
"$app" --probe
"$app" --probe "$MODELO" "$WAV" 60
```

Usa el directorio compilado de Parakeet Ultra y un WAV mono a 16 kHz. La primera prueba mide la app sin activar el atajo. Las otras usan texto fijo y el modelo local respectivamente. Ambas matan su propio auxiliar, exigen un PID nuevo y el mismo resultado no vacío y esperan su salida. El último argumento ajusta los segundos de inactividad. No se imprime el texto. Mide sin otras compilaciones en curso.

## Sesión con el usuario

1. Crea la identidad una sola vez con `scripts/identity`. Si ya existe, se conserva. Ejecuta `TALKIE_SIGN="Talkie Local Signing" scripts/sign` y revisa `scripts/check sign`. Si el llavero requiere intervención, para aquí. No cambies la confianza del sistema.
2. Ejecuta `scripts/model "$MODELO"` y `scripts/install`. El modelo se copia tras comprobar los SHA-256. El instalador no sobrescribe otra app.
3. Abre Talkie. En su menú concede micrófono y Accesibilidad, cierra Talkie y vuelve a abrirla. Empieza en un documento vacío de TextEdit. Prueba mantener ⌘ derecho, toque de menos de 250 ms, segundo toque, ⌘C, Esc, cambio de foco y ⌘ derecho con Return. Comprueba el texto antes de enviar manualmente.
4. Prueba el micro del Mac y después el DJI como entrada predeterminada. Mide la primera palabra y las 20 frases por micro. La prueba de botones DJI requiere el banco aparte. No hay Bluetooth en esta app.
5. Con la misma identidad, comprueba los permisos tras una actualización.

## Integración

Contratos v1 en `Contracts/Contracts.swift`, mensajes XPC en `Contracts/Wire.swift`, simuladores en `Harness/`. El integrador mantiene estos contratos, el paquete, SQLite y los scripts. Los adaptadores viven en sus propias carpetas. `Core/Coordinator.handle` recibe milisegundos monotónicos. Cada captura tiene UUID propio. El host confirma el guardado antes de publicar el resultado al coordinador. Una notificación de pérdida de foco invalida todos los destinos anteriores de forma permanente.

El PCM es Float32 little-endian mono a 16 kHz. Solo se puede leer el prefijo confirmado. Datos en `~/Library/Application Support/Talkie`. Esta base conserva audio e historial sin purga automática todavía. Usa datos de prueba. El pegado provisional sustituye el portapapeles, no verifica la inserción y no envía automáticamente. El menú señala los errores. La recuperación de grabaciones, la restauración del portapapeles y el historial visible quedan para las olas siguientes.
