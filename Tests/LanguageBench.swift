import Foundation

/// Hand-written sentences for the text rules. No recordings and no personal data.
/// The misheard forms are invented, so they measure the rules and not the recognizer.
enum LanguageBench {
  /// The first half tunes the rules. The second half is only for reporting.
  static let tuningTerms = [
    "README", "Supabase", "merge", "refactor", "commit", "rebase", "GitHub", "backend", "Sidebar",
    "staging", "linter", "hook", "pull request", "deploy", "JSON",
  ]
  static let heldOutTerms = [
    "webhook", "pipeline", "Postgres", "Docker", "TypeScript", "endpoint", "timeout", "GraphQL",
    "Redis", "cache", "query", "Vercel", "Storybook", "middleware", "Kubernetes",
  ]

  static let spanish = """
    Mañana por la mañana llamo a mi madre y luego voy al gimnasio.
    Tengo que comprar pan, leche, huevos y un litro de aceite.
    ¿Puedes mirar la lista y decirme qué falta?
    El código postal de mi calle es distinto.
    Vamos a hacer una reunión el lunes a las diez.
    Quiero comer algo rápido y seguir trabajando.
    La gente vende la casa y se marcha al pueblo.
    No me convence el color del botón, prueba con uno más oscuro.
    Oye, mira por qué la página tarda tanto en cargar.
    ¿Puedes explicarme esto otra vez, pero más sencillo?
    Déjalo todo listo esta noche, por favor.
    Busca dónde se guarda la configuración del micrófono.
    Sí, adelante.
    Vale, perfecto.
    No lo toques todavía.
    Nunca borres los datos sin preguntarme antes.
    Me parece bien, pero no hoy.
    Llegaré tarde, así que empezad sin mí.
    El tren sale a las ocho y cuarto de la mañana.
    Nos vemos a las cinco en la puerta del cine.
    Hace mucho frío para salir en bicicleta.
    La cena estaba riquísima, muchas gracias.
    No sé si podré ir el sábado, luego te digo.
    Si llueve, lo dejamos para otro día.
    El perro de los vecinos no para de ladrar.
    Acuérdate de cerrar las ventanas antes de salir.
    He perdido las llaves del coche otra vez.
    ¿A qué hora abre la farmacia de la esquina?
    Mi hermana se muda en septiembre.
    Prefiero el azul, pero el verde tampoco está mal.
    Hay que cambiar la bombilla de la cocina.
    El médico me ha dicho que descanse unos días.
    Te mando la dirección en cuanto la tenga.
    Eso no es lo que habíamos acordado.
    Lo que es es lo que hay.
    Esta semana está siendo muy muy larga.
    No, no quiero cambiarlo.
    No no, así está bien.
    Ya ya, lo entiendo.
    El autobús para para recoger a los niños.
    Puso la mesa, sirvió la sopa y se sentó.
    ¿Te acuerdas de la película que vimos en verano?
    La niña pequeña dibuja flores en el cuaderno.
    Había tanta gente que no pudimos entrar.
    Cuando termines, avísame y lo reviso.
    Quita la segunda frase y deja el resto igual.
    El primer capítulo es el mejor del libro.
    Quedó en segundo lugar, muy cerca del primero.
    Primero cenamos y luego vemos la película.
    Espera un segundo, que ahora vuelvo.
    El tercero de la lista es mi primo.
    Son doscientos cincuenta euros con impuestos.
    Cuesta 1.250 euros y no incluye el transporte.
    El 14 de enero tengo dentista.
    La sala 3 está ocupada hasta las doce.
    Sube el límite a 2.500 peticiones por minuto.
    Baja el volumen al 30 %, por favor.
    La temperatura ha subido 4 grados desde ayer.
    Mide 1,80 y pesa unos 75 kilos.
    El vuelo dura dos horas y media.
    Quedan tres días para las vacaciones.
    Llevo dos dos semanas seguidas ganando.
    ¿Cuánto cuesta arreglar la pantalla del móvil?
    Dime la verdad, ¿te gusta o no?
    Qué bien, ¿eh?
    ¡Eh, tú, ven aquí!
    Bueno, vale.
    Bueno, pues nada.
    Pues eso, que al final no vino nadie.
    O sea, que tenías razón desde el principio.
    Este libro lo escribió un amigo de mi padre.
    Este, el de la izquierda, me gusta más.
    Me ha dicho que espere, perdona el retraso.
    Perdona, ¿tienes un momento?
    Perdón, no te había visto.
    No, espera, que todavía no he terminado.
    Digo yo que habrá que llamar antes.
    Le pedí perdón, el tema quedó cerrado.
    Quiero decir una cosa antes de empezar.
    Mejor dicho así que de cualquier otra manera.
    El martes no, el jueves.
    Ven el martes, no el jueves.
    Ni el lunes ni el martes me va bien.
    No es el martes, es el miércoles.
    Trabajo de lunes a viernes, de nueve a seis.
    El invierno pasado nevó casi todos los días.
    La abuela cuenta siempre la misma historia.
    Escribe un resumen corto y sin rodeos.
    Revisa el texto y corrige las faltas de ortografía.
    Tradúcelo al inglés cuando puedas.
    Borra eso de la lista de la compra.
    Envíalo mañana a primera hora.
    Pon una nueva línea debajo del título.
    No envíes nada hasta que yo te avise.
    Guarda una copia antes de cambiar nada.
    El archivo está en la carpeta de descargas.
    Abre la ventana de ajustes y mira si está activado.
    Los resultados salen el viernes por la tarde.
    La reunión se ha movido a la semana que viene.
    ¿Has hablado ya con los del equipo de diseño?
    Necesito que me confirmes la fecha cuanto antes.
    El informe tiene veinte páginas y sobran la mitad.
    Me falta la firma del director en la última hoja.
    No entiendo por qué sale ese aviso.
    Cambia el orden de las columnas y ponlas más estrechas.
    El menú tarda en abrirse cuando hay muchos elementos.
    Haz que el botón se vea más grande en el teléfono.
    La imagen de portada sale borrosa.
    Ese texto no se lee bien sobre fondo claro.
    Añade un aviso para cuando no haya conexión.
    La búsqueda no encuentra palabras con acentos.
    Si el usuario cancela, no guardes nada.
    El enlace de la última página está roto.
    Comprueba que todo funciona antes de publicar.
    Explícame el fallo con un ejemplo sencillo.
    Compara las dos opciones y dime cuál prefieres.
    Deja los nombres como estaban al principio.
    La lista tiene que salir ordenada por fecha.
    Quiero que el menú se cierre solo, ¿vale?
    Pregúntale si quiere venir con nosotros.
    Ponme un café con leche y una tostada.
    Se me ha olvidado la contraseña del correo.
    La batería dura menos de lo que prometían.
    Ayer dormí fatal por culpa del calor.
    ¿Quedamos para comer un día de estos?
    El concierto empieza a las nueve en punto.
    Hemos quedado con los padres de Marta.
    Pablo y Lucía se casan en junio.
    Dile a Carmen que ya he llegado.
    Sevilla en agosto es un horno.
    Vivimos en Zaragoza hasta el año pasado.
    El río baja con mucha agua este mes.
    Los niños juegan en el patio después de clase.
    Me duele la espalda de estar tantas horas sentado.
    Esa tienda cierra los domingos.
    La carretera de la costa tiene muchas curvas.
    Hazme un hueco en la mesa, por favor.
    Se cayó al suelo y no se hizo nada.
    Compré los billetes la semana pasada.
    El jefe quiere verlo terminado el miércoles.
    A lo mejor nos vamos de viaje en primavera.
    Recógeme en la estación a las siete y media.
    Llámame cuando salgas del trabajo.
    Dáselo a tu hermano cuando lo veas.
    Enséñame las fotos del fin de semana.
    Avísales de que llegamos tarde.
    Ha sido un placer trabajar contigo.
    Nos quedamos sin gasolina a mitad de camino.
    La película me pareció un poco lenta.
    Todavía no han contestado al mensaje.
    El profesor explicó la lección dos veces.
    Mete la ropa en la lavadora y ponla en marcha.
    Al final compramos la mesa redonda.
    Siempre llego antes que los demás.
    Hoy no me apetece cocinar.
    Se nos hizo de noche volviendo a casa.
    Ojalá salga todo bien mañana.
    El paquete llegó abierto y sin factura.
    Estoy buscando piso cerca del centro.
    ¿Me puedes prestar el cargador un momento?
    Tu mensaje me ha llegado repetido.
    La vecina del quinto toca el piano.
    Cierra la puerta con llave cuando salgas.
    El partido se suspendió por la lluvia.
    Aprendió a nadar con seis años.
    Mis primos viven en un pueblo de la sierra.
    La sopa necesita un poco más de sal.
    Tardamos cuatro horas en subir la montaña.
    Eso depende de cuánto tiempo tengamos.
    Hay que regar las plantas cada dos días.
    Me quedé dormido viendo la tele.
    No encuentro el recibo por ninguna parte.
    El museo es gratis los domingos por la tarde.
    Te lo cuento luego con más calma.
    Han subido el precio de la luz.
    La reunión fue larga pero útil.
    Queda pendiente revisar el presupuesto.
    Guárdame un sitio a tu lado.
    Apunta el teléfono antes de que se me olvide.
    Empezamos otra vez desde el principio.
    La respuesta correcta era la segunda.
    El ascensor lleva roto desde el martes.
    Llegamos justo cuando cerraban.
    Me gusta más cómo quedaba antes.
    Haz una lista con lo que falta.
    No pasa nada, lo repetimos.
    Esa idea tiene bastante sentido.
    Lo vemos mañana con más tranquilidad.
    ¿Dónde has dejado las tijeras?
    La bici tiene una rueda pinchada.
    El queso de cabra está en la nevera.
    Se ha ido la luz en todo el barrio.
    Vuelve a intentarlo dentro de un rato.
    Con dos cucharadas de azúcar es suficiente.
    Ese camino es más corto pero peor.
    La clase de hoy se cancela.
    Mándame un audio y te contesto.
    Aquí huele a quemado.
    No tengo claro que sea buena idea.
    El contrato vence a finales de año.
    Casi casi lo conseguimos.
    Cara a cara se habla mejor.
    Poco a poco vamos avanzando.
    Uno a uno fueron saliendo todos.
    El bebé duerme desde hace una hora.
    Quita el sonido mientras hablo por teléfono.
    Sonríe, que os hago una foto.
    Tienes razón, me he equivocado de día.
    Cuidado con el escalón de la entrada.
    El café está demasiado caliente todavía.
    Se rompió el espejo del baño.
    Vino a verme desde muy lejos.
    La próxima vez traigo yo el postre.
    El suelo resbala cuando está mojado.
    Hemos ahorrado bastante este año.
    """

  static let english = """
    Can you check why the page takes so long to load?
    I have a meeting tomorrow morning, so please finish it tonight.
    Please don't change anything until I say so.
    The second paragraph is too long and hard to read.
    Add a short note about how to install it.
    What do you think about this idea?
    I never said that we should remove it.
    We need two more days to finish the report.
    Let's meet at half past four in the lobby.
    The file is in the downloads folder.
    Make the button bigger on small screens.
    It had had a good effect on the team.
    I know that that is not what you meant.
    No, no, leave it as it is.
    She said she would call back after lunch.
    The train leaves at nine fifteen.
    Could you explain it again in simpler words?
    We are not going to ship this today.
    The results were better than we expected.
    Move the title to the left and add some space.
    I don't think that's the right approach.
    Keep the old names for now.
    There are three things left to do.
    First we eat and then we talk about it.
    Wait a second, I will be right back.
    He finished second in the race.
    The meeting was moved to Thursday.
    Thanks for your help with this.
    Tell me when you are done.
    The search does not find words with accents.
    Nothing works without a connection.
    Show me an example before you change it.
    It costs 1,250 dollars plus tax.
    The limit is 2,500 requests per minute.
    Turn the volume down to 30 percent.
    My sister is moving to Dublin in March.
    We left early because of the rain.
    The kids are playing in the garden.
    I forgot my password again.
    Sorry, I did not see your message.
    Sorry, the shop is closed today.
    Send it to me before noon.
    Delete that file when you are finished.
    Put a new line between the two sections.
    Is it better to wait or to try again?
    The coffee is still too hot.
    Nobody answered the phone this morning.
    I would rather stay home tonight.
    You can find the keys on the table.
    Both options have the same problem.
    This is exactly what I was looking for.
    The door was open when we arrived.
    Read the whole thing before you answer.
    It rained for most of the weekend.
    I will write the summary tomorrow.
    They have been waiting for an hour.
    Please keep the tone friendly and brief.
    The colors look wrong in dark mode.
    We should ask the design team first.
    Nothing changed after the update.
    How much time do we have left?
    The last page is missing a number.
    It's very, very important to test this.
    I can hear you, but I can't see you.
    Take the first street on the right.
    The report is due on Friday.
    He asked for a quiet room with a view.
    We bought the tickets last week.
    You were right about the weather.
    The battery lasts about six hours.
    Leave a message after the tone.
    I would like a table for two.
    That was not my intention at all.
    The new version is much faster.
    Compare both files and list the differences.
    There is no need to hurry.
    The window does not close by itself.
    My brother works at the hospital.
    Ask them if they need anything else.
    We can talk about it over lunch.
    I read the book in two days.
    The music was too loud to talk.
    Try again in a few minutes.
    She wrote the letter by hand.
    The answer depends on the context.
    Do not save anything if the user cancels.
    The garden looks lovely in spring.
    I am still thinking about it.
    We will need a bigger boat.
    That sounds good to me.
    """

  /// term | what was heard, already right | what the list could wrongly suggest
  static let termTraps = """
    linter | El Inter ganó el partido de ayer por la noche. | El linter ganó el partido de ayer por la noche.
    linter | El Interior del coche está sucio. | El linter del coche está sucio.
    linter | Vimos el Inter de Milán en la tele. | Vimos el linter de Milán en la tele.
    linter | Apagó la linterna y se fue a dormir. | Apagó la linter y se fue a dormir.
    linter | En invierno anochece muy pronto. | En linter anochece muy pronto.
    JSON | Dile a Jason que me llame cuando pueda. | Dile a JSON que me llame cuando pueda.
    JSON | Jason viene mañana con su hermano. | JSON viene mañana con su hermano.
    JSON | Los hijos de Jason son muy altos. | Los hijos de JSON son muy altos.
    commit | El cómic que me regalaste está en la mesa. | El commit que me regalaste está en la mesa.
    commit | Hay que sentarse a comer juntos en la mesa grande. | Hay que sentarse a commit juntos en la mesa grande.
    commit | El comité se reúne los jueves. | El commit se reúne los jueves.
    commit | Me comí dos platos de lentejas. | Me commit dos platos de lentejas.
    commit | Es un actor muy cómico. | Es un actor muy commit.
    README | El ritmo de la canción es muy lento. | El README de la canción es muy lento.
    README | Se rinde demasiado pronto y luego se arrepiente. | Se README demasiado pronto y luego se arrepiente.
    README | Hay que medir la pared del salón. | Hay que README la pared del salón.
    README | El remedio fue peor que la enfermedad. | El README fue peor que la enfermedad.
    merge | Tiene mérito lo que has hecho este año. | Tiene merge lo que has hecho este año.
    merge | La gente se marcha a Mérida el lunes. | La gente se merge a Mérida el lunes.
    merge | No hagas ruido, que duermen. | Haz merge, que duermen.
    merge | No mezcles la ropa blanca. | Haz merge de la ropa blanca.
    merge | Marge es la madre de Bart. | merge es la madre de Bart.
    merge | El margen de la página es estrecho. | El merge de la página es estrecho.
    rebase | El texto se repite dos veces en la página. | El texto se rebase dos veces en la página.
    rebase | No rebases el límite de velocidad. | No rebase el límite de velocidad.
    rebase | Que nadie rebase esa línea. | Que nadie rebase esa línea.
    rebase | Compré dos camisas en las rebajas. | Compré dos camisas en las rebase.
    hook | Ese hueco de la pared hay que taparlo. | Ese hook de la pared hay que taparlo.
    hook | Se juntaron unos cuantos amigos. | Se hook unos cuantos amigos.
    hook | El humo entraba por la ventana. | El hook entraba por la ventana.
    refactor | El factor humano es lo más difícil. | El refactor humano es lo más difícil.
    refactor | Pídele la factura al fontanero. | Pídele la refactor al fontanero.
    refactor | Es el rector de la universidad. | Es el refactor de la universidad.
    deploy | Depón tu actitud y hablemos. | deploy tu actitud y hablemos.
    deploy | Los empleados cobran a fin de mes. | Los deploy cobran a fin de mes.
    Supabase | Su base de datos de clientes es enorme. | Supabase de datos de clientes es enorme.
    Supabase | Su papá se fue de viaje a Jamaica. | Supabase se fue de viaje a Jamaica.
    Supabase | Que supiese cocinar fue una sorpresa. | Que Supabase cocinar fue una sorpresa.
    Sidebar | Vamos al bar de siempre. | Vamos al Sidebar de siempre.
    Sidebar | Hay que cebar el pavo con tiempo. | Hay que Sidebar el pavo con tiempo.
    staging | Está sin terminar todavía. | staging terminar todavía.
    staging | El estadio estaba lleno. | El staging estaba lleno.
    GitHub | El gitano tocaba la guitarra. | El GitHub tocaba la guitarra.
    backend | Bailando se pasa mejor el rato. | backend se pasa mejor el rato.
    pull request | El pulpo a la gallega estaba buenísimo. | El pull request a la gallega estaba buenísimo.
    cache | Me gusta la leche con el café de la mañana. | Me gusta la cache con el café de la mañana.
    cache | Aparcó el coche en la calle de atrás. | Aparcó el cache en la calle de atrás.
    cache | Esta noche hay luna llena. | Esta cache hay luna llena.
    Redis | Se tejen redes de pesca en el puerto. | Se tejen Redis de pesca en el puerto.
    Redis | Los reyes llegan en enero. | Los Redis llegan en enero.
    Redis | Rediseña la portada con más color. | Redis la portada con más color.
    query | Quería pedirte un favor. | query pedirte un favor.
    query | El cuero de este sofá es bueno. | El query de este sofá es bueno.
    query | María me quiere mucho. | María me query mucho.
    Docker | El doctor dice que no es nada. | El Docker dice que no es nada.
    Docker | El décimo piso no tiene terraza. | El Docker piso no tiene terraza.
    Vercel | Voy a verte el domingo. | Voy a Vercel el domingo.
    Vercel | Quiere verse con ella en Bruselas. | Quiere Vercel con ella en Bruselas.
    pipeline | Compra pepinos para la ensalada. | Compra pipeline para la ensalada.
    Postgres | De postre hay flan casero. | De Postgres hay flan casero.
    Postgres | Los postres de tu abuela son los mejores. | Los Postgres de tu abuela son los mejores.
    endpoint | El punto final va fuera. | El endpoint va fuera.
    timeout | El timón del barco está roto. | El timeout del barco está roto.
    timeout | Timoteo llega siempre tarde. | timeout llega siempre tarde.
    webhook | Escribió un ensayo sobre el buque. | Escribió un ensayo sobre el webhook.
    Storybook | Me contó una historia muy larga. | Me contó una Storybook muy larga.
    TypeScript | Los turistas escriben postales. | Los TypeScript postales.
    GraphQL | La gráfica de ventas no cuadra. | La GraphQL de ventas no cuadra.
    middleware | Mide la mesa antes de comprarla. | middleware la mesa antes de comprarla.
    Kubernetes | Los cubiertos van en el cajón. | Los Kubernetes van en el cajón.
    """

  /// Sentences that look like an order, a slip, a list or a figure and are none of them.
  static let ruleTraps = """
    Le dije que no, perdona que insista, y se marchó.
    No quiero el martes, no, perdona, el jueves tampoco.
    Vino el martes, perdona, el jueves no puede venir.
    Son treinta, no, perdona, cuarenta personas.
    Sube 30, no, perdona, 40 euros.
    Compró el coche rojo, no, perdona, el azul.
    Pregunté por el perro. No, perdona, el coche es de Juan.
    El capítulo primero, segundo y tercero están revisados.
    Quedó primero, segundo quedó su hermano y tercero su primo.
    El primero es rojo, el segundo es verde y el tercero es azul.
    Primero de mayo, segundo puente del año.
    Ejecuta git push --force solo si te lo pido.
    Lanza npm run build y dime si falla.
    Ejecuta rm -rf node_modules y vuelve a instalar.
    No ejecutes git reset --hard en esa rama.
    Abre src/app/main.swift y busca el fallo.
    El archivo ~/.zshrc no se toca.
    Entra en https://example.com/docs, busca la guía y léela.
    Escribe "el el gato" tal cual, con las dos palabras.
    Pon el título «eh, bueno, pues nada» en la portada.
    El margen es de 2 em a cada lado.
    El tornillo mide 5 mm de largo.
    La clave termina en 0 0 7.
    Llámame al 600 000 000 a partir de las 6.
    La versión 2.0.1 corrige el fallo.
    Son 3,5 millones y no 35.
    Nunca nunca lo haría sin avisarte.
    Sin, repito, sin tocar la base de datos.
    La letra a a veces se pronuncia distinto.
    A la una una persona llamó a la puerta.
    Poco a poco a poco se llega lejos.
    La, la, la, cantaba la niña.
    Borra eso y vuelve a empezar.
    ¿Borra eso los datos?
    Dijo «envíalo» y nadie lo envió.
    Revisa mi correo cuando puedas.
    El dos de mayo es fiesta en Madrid.
    La función obtiene el usuario por su número.
    Llegó a las 4 y media docena de personas lo esperaba.
    Dame un segundo, tercero no viene nadie más.
    """

  /// term | plain | biased, or - when there was no second pass | expected
  static let terms = """
    README | Actualiza el Ritmi antes de publicar. | Actualiza el README antes de publicar. | Actualiza el README antes de publicar.
    README | El redmi está sin terminar. | El README está sin terminar. | El README está sin terminar.
    README | Lee primero el ridmi del proyecto. | - | Lee primero el README del proyecto.
    README | Añade una nota al ridmi. | Añade una nota al README. | Añade una nota al README.
    Supabase | Revisa los logs de su pabés. | Revisa los logs de supabase. | Revisa los logs de Supabase.
    Supabase | Conecta la app con supabeis. | - | Conecta la app con Supabase.
    Supabase | La tabla está en supavase. | La tabla está en Supabase. | La tabla está en Supabase.
    Supabase | Migra los datos a su pavase. | Migra los datos a Supabase. | Migra los datos a Supabase.
    merge | No hagas merch de esa rama. | Haz merge de esa rama. | No hagas merge de esa rama.
    merge | Hazmerch de la rama principal. | Haz merge de la rama principal. | Haz merge de la rama principal.
    merge | Haz un merch con los cambios. | Haz un merge con los cambios. | Haz un merge con los cambios.
    merge | El merch ha fallado otra vez. | - | El merge ha fallado otra vez.
    refactor | Refacture the login functions before lunch. | Refactor the login functions before lunch. | Refactor the login functions before lunch.
    refactor | Haz un rifactor de esa clase. | Haz un refactor de esa clase. | Haz un refactor de esa clase.
    refactor | El refáctor quedó a medias. | - | El refactor quedó a medias.
    commit | Haz un comit con estos cambios. | - | Haz un commit con estos cambios.
    commit | Sube el comis de ayer. | Sube el commit de ayer. | Sube el commit de ayer.
    commit | No hagas komit todavía. | No hagas commit todavía. | No hagas commit todavía.
    rebase | Luego haz un revase sin tocar nada más. | Luego haz un rebase sin tocar nada más. | Luego haz un rebase sin tocar nada más.
    rebase | El ribeis ha dado conflictos. | - | El rebase ha dado conflictos.
    GitHub | Abre el repo en git hub. | - | Abre el repo en GitHub.
    GitHub | Súbelo a guitjab esta tarde. | Súbelo a GitHub esta tarde. | Súbelo a GitHub esta tarde.
    GitHub | La página de github no carga. | - | La página de GitHub no carga.
    backend | El baquen devuelve un error. | El backend devuelve un error. | El backend devuelve un error.
    backend | Reinicia el back end. | - | Reinicia el backend.
    backend | Falla el bakend en producción. | - | Falla el backend en producción.
    Sidebar | El componente sidevar no se cierra. | El componente Sidebar no se cierra. | El componente Sidebar no se cierra.
    Sidebar | Haz más ancho el saidbar. | - | Haz más ancho el Sidebar.
    Sidebar | El side var tapa el menú. | El Sidebar tapa el menú. | El Sidebar tapa el menú.
    staging | Despliega el servidor en staling. | Despliega el servidor en staging. | Despliega el servidor en staging.
    staging | Pruébalo antes en esteiyin. | - | Pruébalo antes en staging.
    linter | Pásale el linte al proyecto. | Pásale el linter al proyecto. | Pásale el linter al proyecto.
    linter | El lintér marca tres avisos. | - | El linter marca tres avisos.
    hook | Saca el estado a un huk. | Saca el estado a un hook. | Saca el estado a un hook.
    hook | Ese juk se llama dos veces. | Ese hook se llama dos veces. | Ese hook se llama dos veces.
    pull request | Abre una pool request con esto. | Abre una pull request con esto. | Abre una pull request con esto.
    pull request | Revisa la pul riquest de ayer. | - | Revisa la pull request de ayer.
    pull request | Cierra la pool requeste sin mezclarla. | Cierra la pull request sin mezclarla. | Cierra la pull request sin mezclarla.
    deploy | Lanza el diploy a las 5. | Lanza el deploy a las 5. | Lanza el deploy a las 5.
    deploy | El deplói ha tardado mucho. | - | El deploy ha tardado mucho.
    JSON | Devuelve un yeison vacío. | Devuelve un JSON vacío. | Devuelve un JSON vacío.
    JSON | El archivo es un jeison. | - | El archivo es un JSON.
    webhook | Configura el uebjuk de pagos. | Configura el webhook de pagos. | Configura el webhook de pagos.
    webhook | El web huk no responde. | - | El webhook no responde.
    webhook | Falta el webjuk de avisos. | Falta el webhook de avisos. | Falta el webhook de avisos.
    webhook | No borres el güebhook. | No borres el webhook. | No borres el webhook.
    pipeline | El paiplain se ha parado. | El pipeline se ha parado. | El pipeline se ha parado.
    pipeline | Arregla el pipelain de pruebas. | Arregla el pipeline de pruebas. | Arregla el pipeline de pruebas.
    pipeline | El piplain tarda 12 minutos. | - | El pipeline tarda 12 minutos.
    pipeline | Mira el pipe line entero. | - | Mira el pipeline entero.
    Postgres | La base es posgres. | - | La base es Postgres.
    Postgres | Actualiza pos gres a la última. | Actualiza Postgres a la última. | Actualiza Postgres a la última.
    Postgres | No reinicies posgre sin avisar. | No reinicies Postgres sin avisar. | No reinicies Postgres sin avisar.
    Postgres | Guarda los datos en postgrés. | - | Guarda los datos en Postgres.
    Docker | Levanta el doquer en local. | Levanta el Docker en local. | Levanta el Docker en local.
    Docker | La imagen de doker pesa mucho. | - | La imagen de Docker pesa mucho.
    Docker | Instala dócker en el servidor. | Instala Docker en el servidor. | Instala Docker en el servidor.
    TypeScript | Pasa el archivo a taipescrip. | Pasa el archivo a TypeScript. | Pasa el archivo a TypeScript.
    TypeScript | Está escrito en type script. | - | Está escrito en TypeScript.
    TypeScript | El error es de taipscript. | El error es de TypeScript. | El error es de TypeScript.
    TypeScript | Migramos a tipescript en verano. | - | Migramos a TypeScript en verano.
    endpoint | El enpoint devuelve un error. | El endpoint devuelve un error. | El endpoint devuelve un error.
    endpoint | Crea un end point nuevo. | - | Crea un endpoint nuevo.
    endpoint | Ese empoin ya no existe. | Ese endpoint ya no existe. | Ese endpoint ya no existe.
    endpoint | Documenta el endpoin de usuarios. | - | Documenta el endpoint de usuarios.
    timeout | Sube el taimaut a 30 segundos. | Sube el timeout a 30 segundos. | Sube el timeout a 30 segundos.
    timeout | El time out es muy corto. | - | El timeout es muy corto.
    timeout | Da taimout al conectar. | Da timeout al conectar. | Da timeout al conectar.
    timeout | No toques el timeaut. | No toques el timeout. | No toques el timeout.
    GraphQL | La API usa grafcuel. | La API usa GraphQL. | La API usa GraphQL.
    GraphQL | Cambia a graph ql cuando puedas. | - | Cambia a GraphQL cuando puedas.
    GraphQL | El esquema de grafql está mal. | El esquema de GraphQL está mal. | El esquema de GraphQL está mal.
    Redis | Guarda la sesión en redís. | Guarda la sesión en Redis. | Guarda la sesión en Redis.
    Redis | Limpia riddis cada noche. | Limpia Redis cada noche. | Limpia Redis cada noche.
    Redis | El servidor de reddis no arranca. | - | El servidor de Redis no arranca.
    cache | Vacía la cach del navegador. | Vacía la cache del navegador. | Vacía la cache del navegador.
    cache | La kache caduca en una hora. | La cache caduca en una hora. | La cache caduca en una hora.
    cache | No uses la cash para eso. | No uses la cache para eso. | No uses la cache para eso.
    query | Esa cueri tarda demasiado. | Esa query tarda demasiado. | Esa query tarda demasiado.
    query | Optimiza la kweri de ventas. | Optimiza la query de ventas. | Optimiza la query de ventas.
    query | La cuery no devuelve nada. | - | La query no devuelve nada.
    Vercel | Publícalo en versel. | Publícalo en Vercel. | Publícalo en Vercel.
    Vercel | El panel de bercel no abre. | - | El panel de Vercel no abre.
    Vercel | Mira los avisos de vercél. | Mira los avisos de Vercel. | Mira los avisos de Vercel.
    Storybook | Añade el botón al storibuk. | Añade el botón al Storybook. | Añade el botón al Storybook.
    Storybook | Abre el story book del equipo. | - | Abre el Storybook del equipo.
    Storybook | Falta documentarlo en estoribuk. | Falta documentarlo en Storybook. | Falta documentarlo en Storybook.
    middleware | El midelware corta la petición. | El middleware corta la petición. | El middleware corta la petición.
    middleware | Pon el control en el middle ware. | - | Pon el control en el middleware.
    middleware | Revisa el midelguer de acceso. | Revisa el middleware de acceso. | Revisa el middleware de acceso.
    Kubernetes | El clúster de cubernetes está caído. | El clúster de Kubernetes está caído. | El clúster de Kubernetes está caído.
    Kubernetes | Aprende kubernetis poco a poco. | Aprende Kubernetes poco a poco. | Aprende Kubernetes poco a poco.
    Kubernetes | Lo movemos a cubernetis en junio. | - | Lo movemos a Kubernetes en junio.
    linter | Ejecuta el línter antes de subirlo. | - | Ejecuta el linter antes de subirlo.
    staging | La rama de steiyin está rota. | La rama de staging está rota. | La rama de staging está rota.
    deploy | Para el diplói ahora mismo. | Para el deploy ahora mismo. | Para el deploy ahora mismo.
    JSON | Pega aquí el yéison completo. | - | Pega aquí el JSON completo.
    refactor | Termina el refactór de pagos. | Termina el refactor de pagos. | Termina el refactor de pagos.
    rebase | Prefiero revase a merch. | Prefiero rebase a merge. | Prefiero rebase a merge.
    Docker | El contenedor de doquer se apaga. | - | El contenedor de Docker se apaga.
    GraphQL | Aprende graf cuel este mes. | - | Aprende GraphQL este mes.
    """
  static func lines(_ text: String) -> [String] { text.split(separator: "\n").map(String.init) }
  static func rows(_ text: String) -> [[String]] {
    lines(text).map { $0.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } }
  }
}
