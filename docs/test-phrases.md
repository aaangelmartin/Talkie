# Test phrases

The original pre-build benchmark compares how well models understand your voice through the DJI Mic 3.

## Recording

1. Connect the DJI over Bluetooth.
2. Open QuickTime Player → File → New Audio Recording.
3. Use the arrow next to the red button to choose **DJI Mic 3 TX**.
4. Record everything in order in one take, leaving about **2 seconds of silence** between phrases. Skip numbers and headings.
5. Speak naturally as you would to Claude, without over-enunciating. After a mistake, wait 2 seconds and repeat the whole phrase.
6. Save outside the repository, for example in `~/Movies/talkie-dji.m4a`.

Wear the microphone as usual. There is no need to press its buttons.

## A. Everyday Spanish

1. Oye, mira por qué la página tarda tanto en cargar y dime qué harías tú.
2. Mañana por la mañana tengo una reunión, así que déjalo todo listo esta noche.
3. No me convence el color del botón, prueba con uno más oscuro y enséñame los dos.
4. ¿Puedes explicarme esto otra vez, pero más sencillo y sin tantos detalles?

## B. Spanish with technical terms

5. Haz un commit con estos cambios, abre una pull request en GitHub y actualiza el README.
6. Despliega el backend en staging y revisa los logs de Supabase.
7. Haz merge de la rama main, luego un rebase, y pásale el linter.
8. El componente Sidebar hace demasiados renders, saca el estado a un hook.
9. Pregúntale a Claude si el endpoint devuelve un JSON o un array vacío.
10. Crea un issue en Linear y pega el link en el canal de Slack.

## C. Code names and numbers

11. Renombra la función get user by id a fetch user y arregla los imports.
12. Sube el timeout a 30 segundos y baja el límite a 2.500 peticiones.
13. La reunión es el 14 de enero a las cuatro y media, en la sala 3.

## D. Natural speech

Read the fillers and self-corrections exactly as written.

14. Eh, bueno, pues quiero que, que el menú se cierre solo, ¿vale?
15. Quedamos el martes, no, perdona, el jueves a las cinco.
16. Hay tres cosas que hacer: primero arreglar el login, segundo escribir los tests y tercero avisar al equipo.

## E. Hard cases

17. Sí, adelante.
18. *(whisper)* Busca dónde se guarda la configuración del micrófono.
19. *(in English)* Refactor the login function and add unit tests before you open the pull request.
20. *(trap, no technical term here)* El Inter ganó el partido y Claudia lo vio en la tele con su hermano.

## Expected output

Expect verbatim text except for these cases.

| Phrase | Expected result |
|---|---|
| 11 | Renombra la función `getUserById` a `fetchUser` y arregla los imports. |
| 14 | Quiero que el menú se cierre solo, ¿vale? |
| 15 | Quedamos el jueves a las cinco. |
| 16 | A numbered list of all three tasks. |

Score each phrase twice, once for the raw recognition and once after cleanup.

## Optional

Repeat phrases 5 through 8 in a separate file with the MacBook microphone to help distinguish model errors from Bluetooth issues.
