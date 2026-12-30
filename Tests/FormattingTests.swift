import Contracts
import Foundation
import Language

/// Lists, layout commands, paragraphs and official names. All invented text.
/// Every rule has at least as many traps, which must come out as they went in.
extension LanguageTests {
  static func formatting() {
    let rules: [(String, [(String, String)], [String])] = [
      ("numbered lists", numbered, numberedTraps), ("bullets", bullets, bulletTraps),
      ("layout commands", breaks, breakTraps), ("official names", names, nameTraps),
    ]
    for (name, good, traps) in rules {
      precondition(traps.count >= good.count, "\(name) needs more traps")
      let before = failures
      for (said, want) in good { check(text(said), want) }
      for said in traps { check(text(said), said) }
      print("BENCH \(name): \(good.count) right, \(traps.count) traps, \(failures - before) failed")
    }
    paragraphs()
    // A terminal stays on one line, and literal mode changes nothing.
    for (said, _) in numbered + bullets + breaks {
      precondition(!text(said, app: "com.apple.Terminal").contains("\n"), said)
    }
    for (said, _) in numbered + bullets + breaks + names {
      check(text(said) { $1.literal = true }, said)
      check(text(said) { $1.styles["notes"] = "literal" }, said)
      check(text(text(said)), text(said))
    }
    ownWords()
    undo()
    cost()
    finish("formatting")
  }

  static let numbered = [
    (
      "Primero, arregla el login. Segundo, escribe los tests. Tercero, avisa al equipo.",
      "1. Arregla el login\n2. Escribe los tests\n3. Avisa al equipo"
    ),
    (
      "Mañana hacemos esto. Primero, arregla el login. Está roto desde ayer. Segundo, escribe los tests. Y tercero, avisa al equipo. Luego me cuentas.",
      "Mañana hacemos esto.\n1. Arregla el login. Está roto desde ayer.\n2. Escribe los tests\n3. Avisa al equipo\nLuego me cuentas."
    ),
    (
      "Uno, arregla el login. Dos, escribe los tests. Tres, avisa al equipo.",
      "1. Arregla el login\n2. Escribe los tests\n3. Avisa al equipo"
    ),
    (
      "1. Arregla el login. 2. Escribe los tests. 3. No borres nada.",
      "1. Arregla el login\n2. Escribe los tests\n3. No borres nada"
    ),
    (
      "Número uno, sube el timeout a 30 segundos. Número dos, revisa los logs. Número tres, despliega.",
      "1. Sube el timeout a 30 segundos\n2. Revisa los logs\n3. Despliega"
    ),
    (
      "Son tres pasos: paso uno abre la app, paso dos dale a guardar y paso tres cierra la ventana.",
      "Son tres pasos:\n1. Abre la app\n2. Dale a guardar\n3. Cierra la ventana"
    ),
    (
      "Punto uno, el diseño. Punto dos, los textos. Punto tres, las pruebas.",
      "1. El diseño\n2. Los textos\n3. Las pruebas"
    ),
    (
      "En primer lugar, quiero revisar el menú. En segundo lugar, cambia los iconos. Por último, prueba en oscuro.",
      "1. Quiero revisar el menú\n2. Cambia los iconos\n3. Prueba en oscuro"
    ),
    (
      "Primero arregla el login, segundo escribe los tests y por último avisa al equipo.",
      "1. Arregla el login\n2. Escribe los tests\n3. Avisa al equipo"
    ),
    (
      "Tengo dos preguntas. Primero, ¿funciona el login? Segundo, ¿quién lo revisa?",
      "Tengo dos preguntas.\n1. ¿Funciona el login?\n2. ¿Quién lo revisa?"
    ),
    (
      "Lo primero, cierra la rama. Lo segundo, borra los logs. Lo tercero, avísame.",
      "1. Cierra la rama\n2. Borra los logs\n3. Avísame"
    ),
    (
      "Tengo tres tareas, primero npm install, segundo git push origin main y tercero avisar.",
      "Tengo tres tareas:\n1. npm install\n2. git push origin main\n3. Avisar"
    ),
    (
      "First, fix the login. Second, write the tests. Finally, tell the team.",
      "1. Fix the login\n2. Write the tests\n3. Tell the team"
    ),
    (
      "There are three things to do: first fix the login, second write the tests and third tell the team.",
      "There are three things to do:\n1. Fix the login\n2. Write the tests\n3. Tell the team"
    ),
    (
      "Step one, open the app. Step two, press save. Step three, close the window.",
      "1. Open the app\n2. Press save\n3. Close the window"
    ),
    (
      "A, arregla el login. B, escribe los tests. C, avisa al equipo.",
      "a. Arregla el login\nb. Escribe los tests\nc. Avisa al equipo"
    ),
    (
      "Hay dos opciones. Opción A, dejarlo como está. Opción B, hacerlo de nuevo.",
      "Hay dos opciones.\n- Opción A, dejarlo como está\n- Opción B, hacerlo de nuevo"
    ),
  ]
  static let numberedTraps = [
    "Primero cenamos. Luego vemos la película. Por último, recogemos la mesa.",
    "Primero fuimos al museo. Segundo, no me acuerdo.",
    "Marta quedó primero. Segundo quedó Juan. Tercero quedó Luis.",
    "En primer lugar quedó Marta, en segundo lugar quedó Juan y en tercer lugar quedó Ana.",
    "First attempt failed. Second attempt worked. Third attempt failed again.",
    "At first it worked. Second, I am not sure.",
    "Uno, dos, tres, probando.",
    "Cuenta uno, dos y tres, y luego empieza.",
    "Uno está bien. Dos fallan. Tres faltan.",
    "Tenemos uno, el rojo, y dos, los azules.",
    "Han venido tres: uno rojo, dos verdes y tres azules.",
    "Punto uno está bien. Punto dos falla. Punto tres falta.",
    "El paso uno está bien, el paso dos falla y el paso tres falta.",
    "Es el número uno, el número dos no importa.",
    "Vamos a ver si va a, b o c.",
    "Prefiero la opción A, la opción B es más lenta.",
    "Opción A, sin duda.",
    "Por un lado, es más rápido. Por otro lado, cuesta más.",
    "Por un lado me gusta, por otro lado no lo veo claro.",
    "Curso primero, segundo y tercero, todos llenos.",
    "Primero de mayo, segundo puente. Tercero de la lista, mi primo.",
    "Dijo «primero, calla, segundo, escucha y tercero, piensa» y se fue.",
    "¿Hago primero el login, segundo los tests y tercero el aviso?",
    "La versión 1. 2 personas la usan. 3 no.",
    "Primero, el login. Tercero, los tests. Segundo, el aviso.",
    "Espera un segundo. Tercero, no toques nada.",
  ]

  static let bullets = [
    (
      "Guion arregla el login, guion escribe los tests, guion avisa al equipo.",
      "- Arregla el login\n- Escribe los tests\n- Avisa al equipo"
    ),
    (
      "Guion. Arregla el login. Guion. Escribe los tests. Guion. Avisa al equipo.",
      "- Arregla el login\n- Escribe los tests\n- Avisa al equipo"
    ),
    (
      "Compra esto: viñeta leche, viñeta pan, viñeta huevos.",
      "Compra esto:\n- Leche\n- Pan\n- Huevos"
    ),
    (
      "Hay dos cosas: guion el login no va, guion faltan los textos.",
      "Hay dos cosas:\n- El login no va\n- Faltan los textos"
    ),
    (
      "Bullet fix the login. Bullet write the tests. Bullet tell the team.",
      "- Fix the login\n- Write the tests\n- Tell the team"
    ),
    (
      "Hay tres cosas que hacer: arreglar el login de la web, escribir los tests del menú y avisar al equipo.",
      "Hay tres cosas que hacer:\n- Arreglar el login de la web\n- Escribir los tests del menú\n- Avisar al equipo"
    ),
    (
      "We have three tasks: fix the login page, write the missing tests, and tell the whole team.",
      "We have three tasks:\n- Fix the login page\n- Write the missing tests\n- Tell the whole team"
    ),
  ]
  static let bulletTraps = [
    "Necesito tres cosas: leche, pan y huevos.",
    "Necesito tres cosas: leche entera, pan de molde y huevos.",
    "Me pasaron dos cosas: perdí el tren, llegué tarde y me quedé en la calle.",
    "Hay tres cosas: arreglar el login, que está roto, y escribir los tests.",
    "Hay tres temas: el pan y la leche, el queso y el vino y la fruta.",
    "Compra lo de siempre: una barra de pan, un litro de leche y una docena de huevos.",
    "El archivo se llama año, guion, mes, guion, día, guion, hora.",
    "Escribe nombre guion apellido guion fecha guion hora.",
    "Guion bajo delante, guion medio en el centro, guion bajo detrás.",
    "El guion de la película es bueno. Guion y dirección son suyos.",
    "Guion terminado, guion revisado.",
    "The bullet hit the wall. Bullet points are fine.",
    "Pon una viñeta delante, una viñeta detrás y otra viñeta en medio.",
    "There are three colors: red, green and blue.",
  ]

  static let breaks = [
    (
      "Arregla el login. Nueva línea. Escribe los tests.",
      "Arregla el login.\nEscribe los tests."
    ),
    (
      "Hola equipo, nueva línea, mañana no hay reunión.", "Hola equipo\nMañana no hay reunión."
    ),
    (
      "El login ya funciona, punto y aparte, faltan los tests.",
      "El login ya funciona.\n\nFaltan los tests."
    ),
    (
      "El login ya funciona. Nuevo párrafo. faltan los tests.",
      "El login ya funciona.\n\nFaltan los tests."
    ),
    ("Fix the login. New line. Write the tests.", "Fix the login.\nWrite the tests."),
    (
      "The login works now. New paragraph. The tests are missing.",
      "The login works now.\n\nThe tests are missing."
    ),
    ("Ejecuta esto. Nueva línea. npm install.", "Ejecuta esto.\nnpm install."),
    ("Hola. Nueva línea. Nueva línea. ¿Qué tal?", "Hola.\n\n¿Qué tal?"),
  ]
  static let breakTraps = [
    "Añade una nueva línea al fichero.",
    "El punto y aparte no se usa aquí.",
    "Los botones son negrita, nueva línea, cursiva y subrayado del texto.",
    "Hay que pulsar negrita, nueva línea, cursiva.",
    "Cuando digo, nueva línea, tiene que saltar de línea.",
    "Nueva línea de metro en la ciudad.",
    "La nueva línea, que abre mañana, llega al centro.",
    "Han abierto una tienda. Nueva línea, nuevos precios y más color.",
    "Escribe «hola, nueva línea, qué tal estás hoy» en el campo.",
    "¿Nueva línea? No lo tengo claro.",
    "Marta merece punto y aparte.",
    "Empieza un nuevo párrafo después del título.",
    "Add a new line at the end of the file.",
    "The new paragraph, which is longer, reads better.",
    "Usa el comando, nueva línea. Luego sigue.",
  ]

  static let names = [
    ("Pregunta a chat gpt.", "Pregunta a ChatGPT."),
    ("Lo he visto en chat GPT y en Chatgpt.", "Lo he visto en ChatGPT y en ChatGPT."),
    ("Súbelo a git hub y a github.", "Súbelo a GitHub y a GitHub."),
    ("Mira el vídeo de you tube.", "Mira el vídeo de YouTube."),
    ("Mándalo por whats app.", "Mándalo por WhatsApp."),
    ("iphone nuevo, macos viejo.", "iPhone nuevo, macOS viejo."),
    ("Lo publico en linkedin.", "Lo publico en LinkedIn."),
    ("Está escrito en java script y typescript.", "Está escrito en JavaScript y TypeScript."),
    ("Uso whisper flow y dji.", "Uso Wispr Flow y DJI."),
    ("La empresa es open ai.", "La empresa es OpenAI."),
    ("Díselo a claude code.", "Díselo a Claude Code."),
    ("Ponlo en slack.", "Ponlo en Slack."),
    ("Abre el canal de slack.", "Abre el canal de Slack."),
    ("Crea el ticket en linear.", "Crea el ticket en Linear."),
    ("Usamos figma, notion y slack.", "Usamos Figma, Notion y Slack."),
    ("Las notas de granola están bien.", "Las notas de Granola están bien."),
    ("Abro el proyecto en cursor.", "Abro el proyecto en Cursor."),
    ("Los iconos de chat gpt y de slack.", "Los iconos de ChatGPT y de Slack."),
    ("We use slack, notion and linear.", "We use Slack, Notion and Linear."),
    ("Post it on slack.", "Post it on Slack."),
    ("Open the notion page.", "Open the Notion page."),
    (
      "Hoy hacemos esto. Nueva línea. iphone primero.", "Hoy hacemos esto.\niPhone primero."
    ),
  ]
  static let nameTraps = [
    "I have no notion of time.",
    "There is some slack in the rope.",
    "Tenemos dos días de slack en el calendario.",
    "It is a linear function.",
    "We use linear regression in Python.",
    "Usamos una regresión linear sencilla.",
    "Mueve el cursor a la derecha.",
    "Desayuno yogur con granola.",
    "Hoy en granola y yogur gastamos poco.",
    "Haz zoom en la imagen.",
    "Hay slack y GitHub falla.",
    "Usa linear regression para esto.",
    "Both teams won.",
    "Give me your word.",
    "You can google it later.",
    "I ate an apple.",
    "He was linked in the report.",
    "Open AI models are great.",
    "Please react to the message.",
    "This is a swift answer.",
    "Send me a telegram.",
    "Let's have a chat about it.",
    "Entra en github.com y mira.",
    "Abre src/github/chatgpt.ts ahora.",
    "Escribe «chat gpt» tal cual.",
    "Escribe a soporte@openai.com hoy.",
    "Clona con git clone github ahora.",
    "Tengo un chat, GPT aparte.",
    "Le pedí a Claude code review de la rama.",
  ]

  private static func paragraphs() {
    let one =
      "He estado mirando el login con calma esta mañana. Falla cuando la sesión lleva abierta más de una hora. El error sale en la consola y no en la pantalla. Creo que el problema está en el servidor."
    let two =
      "Quiero que el menú se cierre solo al elegir una opción. Ahora se queda abierto y tapa el botón de guardar. En el móvil pasa lo mismo y molesta bastante más."
    let three = "Dime cuánto tardas y si necesitas algo de mi parte para empezar hoy mismo."
    for (a, b) in [
      ("Otra cosa. ", "Por último, d"), ("Por otro lado, q", "Aparte de eso, d"),
      ("Otra cosa, q", "Además, d"),
    ] {
      let second = a.hasSuffix(" q") ? a + two.dropFirst() : a + two
      let third = b + three.dropFirst()
      // "Además" joins more than it separates, so it needs more text before it.
      let gap = b.hasPrefix("Además") ? " " : "\n\n"
      check(text("\(one) \(second) \(third)"), "\(one)\n\n\(second)\(gap)\(third)")
    }
    check(
      text("\(one) \(two) Además, \(three)"), "\(one) \(two)\n\nAdemás, \(three)")
    let said = [
      // Short, few sentences, a pair, the same topic, and openers too close together.
      "He mirado el login. Falla siempre. Otra cosa, el menú no se cierra. Por último, avísame.",
      "\(one) Otra cosa, dime algo.",
      "Por un lado, me gusta. \(one) Por otro lado, \(two) \(three)",
      "\(one) Otra cosa es el precio. \(two) \(three)",
      "\(one) \(two) Luego me dices cuánto tardas y si necesitas algo de mi parte para empezar.",
      "\(one) \(two) \(three) Por último, gracias.",
      "\(one) \(two) Dijo «vale. Otra cosa, me voy a casa ahora mismo con mis hermanos» y se fue.",
    ]
    for text in said { check(self.text(text), text) }
    // Never inside a list, and the list does not count as part of the paragraph.
    let list =
      "\(one) Primero, arregla el login. Otra cosa que falla es el menú. Segundo, escribe los tests. Tercero, avisa. \(three)"
    let got = text(list)
    precondition(got.contains("\n1. Arregla el login. Otra cosa que falla es el menú.\n2. "), got)
    precondition(!got.contains("\n\n"), got)
    print("BENCH paragraphs: 5 right, \(said.count + 1) traps")
  }

  private static func ownWords() {
    // The vocabulary wins, whatever the official spelling is.
    check(text("Mira github y slack.", words: ["Github"]), "Mira Github y Slack.")
    check(text("Ponlo en slack.", words: ["slack"]), "Ponlo en slack.")
    // In a terminal prose gets its capitals, but a command stays as typed.
    let terminal = "com.apple.Terminal"
    check(text("Súbelo a github y pregunta a chat gpt.", app: terminal),
      "Súbelo a GitHub y pregunta a ChatGPT")
    check(text("Lanza claude aquí.", app: terminal), "Lanza claude aquí")
    check(text("Lanza claude aquí.") { $1.styles["notes"] = "casual" }, "Lanza Claude aquí")
  }

  /// Two lists, a name and a line break: four changes, each undone alone.
  private static func undo() {
    let said =
      "Habla con chat gpt. Nueva línea. Primero, a casa. Segundo, a comer. Tercero, a dormir. Hay tres cosas: arreglar el login hoy, escribir los tests mañana y avisar al equipo."
    let out = output(said)
    precondition(out.revision.edits.map(\.kind) == [.term, .format, .list, .list], "\(out.revision)")
    for i in out.revision.edits.indices {
      let edit = out.revision.edits[i]
      let undone = out.revision.reverting(i)
      precondition(undone.edits.count == 3 && undone.text.contains(edit.before))
    }
  }

  private static func cost() {
    let said =
      "He mirado chat gpt con calma. Primero, arregla el login. Segundo, escribe los tests. Tercero, avisa al equipo. Otra cosa, ponlo en slack. Nueva línea. Hay tres cosas: arreglar el menú hoy, escribir los textos mañana y avisar al equipo. "
    let long = String(
      repeating: said, count: 1 + 1000 / said.split(separator: " ").count
    ).split(separator: " ").prefix(1000).joined(separator: " ")
    func median(_ said: String, literal: Bool = false) -> Double {
      var preferences = Preferences()
      preferences.literal = literal
      return (0..<50).map { _ in
        measure {
          _ = engine.process(
            Transcript(said), context: Context(), words: [], app: "notes", preferences: preferences)
        }
      }.sorted()[25]
    }
    let plain = LanguageBench.lines(LanguageBench.spanish).joined(separator: " ")
      .split(separator: " ").prefix(1000).joined(separator: " ")
    print(
      String(
        format: "BENCH 1,000 words: plain %.1f ms, full of structure %.1f ms, literal %.1f ms",
        median(plain), median(long), median(long, literal: true)))
  }
}
