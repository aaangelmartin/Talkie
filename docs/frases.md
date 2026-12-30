# Frases de prueba

Sirven para medir qué entiende cada modelo con tu voz y tu DJI Mic 3, antes de construir nada.

## Cómo grabar

1. Conecta el DJI por Bluetooth.
2. Abre QuickTime Player → Archivo → Nueva grabación de audio.
3. En la flecha junto al botón rojo, elige **DJI Mic 3 TX**.
4. Graba todo seguido, en orden, con unos **2 segundos de silencio** entre frases. No leas los números ni los títulos.
5. Habla como hablarías a Claude, sin vocalizar de más. Si te equivocas, espera 2 segundos y repite la frase entera.
6. Guárdalo fuera del repo, por ejemplo en `~/Movies/talkie-dji.m4a`.

No hace falta pulsar los botones del micro. Lleva el micro donde lo llevarías siempre.

## A. Español normal

1. Oye, mira por qué la página tarda tanto en cargar y dime qué harías tú.
2. Mañana por la mañana tengo una reunión, así que déjalo todo listo esta noche.
3. No me convence el color del botón, prueba con uno más oscuro y enséñame los dos.
4. ¿Puedes explicarme esto otra vez, pero más sencillo y sin tantos detalles?

## B. Español con términos técnicos

5. Haz un commit con estos cambios, abre una pull request en GitHub y actualiza el README.
6. Despliega el backend en staging y revisa los logs de Supabase.
7. Haz merge de la rama main, luego un rebase, y pásale el linter.
8. El componente Sidebar hace demasiados renders, saca el estado a un hook.
9. Pregúntale a Claude si el endpoint devuelve un JSON o un array vacío.
10. Crea un issue en Linear y pega el link en el canal de Slack.

## C. Nombres de código y números

11. Renombra la función get user by id a fetch user y arregla los imports.
12. Sube el timeout a 30 segundos y baja el límite a 2.500 peticiones.
13. La reunión es el 14 de enero a las cuatro y media, en la sala 3.

## D. Hablar de verdad

Lee también las muletillas y las correcciones, tal cual.

14. Eh, bueno, pues quiero que, que el menú se cierre solo, ¿vale?
15. Quedamos el martes, no, perdona, el jueves a las cinco.
16. Hay tres cosas que hacer: primero arreglar el login, segundo escribir los tests y tercero avisar al equipo.

## E. Casos difíciles

17. Sí, adelante.
18. *(susurrando)* Busca dónde se guarda la configuración del micrófono.
19. *(en inglés)* Refactor the login function and add unit tests before you open the pull request.
20. *(trampa: aquí no hay ningún término técnico)* El Inter ganó el partido y Claudia lo vio en la tele con su hermano.

## Qué debería salir

En casi todas, el texto tal cual. Las excepciones:

| Frase | Resultado esperado |
|---|---|
| 11 | Renombra la función `getUserById` a `fetchUser` y arregla los imports. |
| 14 | Quiero que el menú se cierre solo, ¿vale? |
| 15 | Quedamos el jueves a las cinco. |
| 16 | Una lista numerada con las tres tareas. |

Cada frase se puntúa dos veces: lo que oye el modelo y lo que queda después de limpiarlo.

## Opcional

Repite las frases 5 a 8 con el micro del MacBook, en otro archivo. Así sabremos si un fallo viene del modelo o del Bluetooth.
