import Contracts
import Foundation
import Language

/// Text rules: exact cases, properties and the regression bench.
enum LanguageTests {
  /// `TALKIE_NO_WORDS=1` pretends that macOS has no word lists.
  static let lexicon =
    ProcessInfo.processInfo.environment["TALKIE_NO_WORDS"] == nil
    ? Lexicon.system : Lexicon(spanish: nil, english: nil)
  static let engine = Engine(lexicon: lexicon)
  static let coding = "com.microsoft.VSCode"

  static func run() {
    missingWords()
    guard engine.status == .ready else {
      let environment = ProcessInfo.processInfo.environment
      let reason = "language rules and bench not run, macOS word lists: \(engine.status)"
      guard environment["CI"] == "true" else {
        print("FAIL \(reason)")
        exit(1)
      }
      // GitHub shows this line on the summary of the run.
      print("::warning title=Language checks SKIPPED::\(reason)")
      print("SKIPPED \(reason)")
      return
    }
    fusion()
    corrector()
    cleanup()
    formatting()
    tools()
    commands()
    selection()
    learning()
    bench()
    fflush(nil)
    precondition(failures == 0, "\(failures) language failures")
  }

  static func output(
    _ plain: String, _ biased: String? = nil, words: [String] = [], app: String = "notes",
    engine: Engine = engine, _ setup: (inout Context, inout Preferences) -> Void = { _, _ in }
  ) -> Engine.Output {
    var context = Context()
    var preferences = Preferences()
    setup(&context, &preferences)
    let out = engine.process(
      Transcript(plain, biased: biased), context: context, words: words, app: app,
      preferences: preferences)
    // Undoing everything always gives back what was heard, in any order.
    precondition(out.revision.original == plain, "not reversible: \(plain)")
    var step = out.revision
    while !step.edits.isEmpty { step = step.reverting(0) }
    precondition(step.text == plain, "not reversible one by one: \(plain)")
    for (a, b) in zip(out.revision.edits, out.revision.edits.dropFirst()) {
      precondition(a.range.upperBound <= b.range.lowerBound, "edits overlap: \(plain)")
    }
    return out
  }
  static func text(
    _ plain: String, _ biased: String? = nil, words: [String] = [], app: String = "notes",
    engine: Engine = engine, _ setup: (inout Context, inout Preferences) -> Void = { _, _ in }
  ) -> String {
    let out = output(plain, biased, words: words, app: app, engine: engine, setup)
    guard case .text(let text) = out.intent else { return "\(out.intent)" }
    precondition(text == out.revision.text)
    return text
  }
  nonisolated(unsafe) static var failures = 0
  static func check(_ got: String, _ want: String, line: Int = #line) {
    if got != want {
      failures += 1
      print("FAIL line \(line)\n  got:  \(got)\n  want: \(want)")
    }
  }
  static func finish(_ name: String) {
    print(failures == 0 ? "PASS language \(name)" : "FAIL language \(name): \(failures) so far")
  }

  static func fusion() {
    let w = LanguageBench.tuningTerms
    check(text("No hagas merch.", "Haz merge.", words: w), "No hagas merge.")
    check(text("No hagas merch", "Haz merge", words: w), "No hagas merge")
    check(text("Hazmerch de la rama.", "Haz merge de la rama.", words: w), "Haz merge de la rama.")
    check(
      text("Revisa los logs de su pabés.", "Revisa los logs de supabase.", words: w),
      "Revisa los logs de Supabase.")
    // Neighbours, added words and missing words never come from the second transcript.
    check(
      text("Despliega el backend staging.", "Despliega el backend en staging.", words: w),
      "Despliega el backend staging.")
    check(text("Sube 30 comit hoy.", "Sube 13 commit ayer.", words: w), "Sube 30 commit hoy.")
    check(text("Hola", "Hola merge", words: w), "Hola")
    check(text("", "merge", words: w), "")
    // Only listed words, and only over words that are not valid.
    check(text("El merch está listo.", "El merge está listo.", words: []), "El merch está listo.")
    check(text("Los comits de ayer.", "Los commit de ayer.", words: w), "Los commit de ayer.")
    check(text("Los commits de ayer.", "Los commit de ayer.", words: w), "Los commits de ayer.")
    // Literal mode still fuses, and nothing else.
    check(
      text("Eh, haz merch, que que falla.", "Eh, haz merge, que que falla.", words: w) {
        $1.literal = true
      }, "Eh, haz merge, que que falla.")
    check(text("Borra eso.") { $1.literal = true }, "Borra eso.")
    // Whatever the second transcript says, negations, figures and commands survive.
    let locked = ["No", "nunca", "sin", "30", "2.500", "dos", "--force", "src/main.swift"]
    for word in locked {
      for term in w + LanguageBench.heldOutTerms {
        let plain = "Hoy \(word) quiero eso."
        for biased in [
          "Hoy \(term) quiero eso.", "\(term) eso.", "Hoy \(term) \(word) quiero.", term,
        ] {
          check(text(plain, biased, words: [term]), plain)
        }
      }
    }
    finish("fusion")
  }

  static func corrector() {
    let w = LanguageBench.tuningTerms
    for same in [
      "El Inter ganó.", "Es una línea recta.", "Jason llega hoy.", "Mergea la rama.",
      "Los merges de hoy.", "Refactoriza la clase.", "Haz commits pequeños.", "Vive con Marge.",
    ] { check(text(same, words: w + ["Linear"]), same) }
    check(text("Está en git hub.", words: w), "Está en GitHub.")
    // Two terms too close to each other: leave it.
    check(text("Mira el stagin.", words: ["staging", "stagin2", "stacin"]), "Mira el stagin.")
    finish("corrector")
  }

  static func cleanup() {
    check(
      text("Eh, bueno, pues quiero que, que el menú se cierre solo, ¿vale?"),
      "Quiero que el menú se cierre solo, ¿vale?")
    check(text("Vale, eh, lo miro."), "Vale, lo miro.")
    check(text("Quiero, eh, que funcione."), "Quiero que funcione.")
    check(text("Está listo, eh."), "Está listo.")
    check(text("Eh."), "Eh.")
    check(text("Um, I think the the test is wrong."), "I think the test is wrong.")
    check(text("Está en el en el cajón."), "Está en el cajón.")
    check(
      text("Quedamos el martes, no, perdona, el jueves a las cinco."),
      "Quedamos el jueves a las cinco.")
    check(
      text("Quedamos el martes. No, perdona, el jueves mejor, a las cinco."),
      "Quedamos el jueves mejor, a las cinco.")
    check(text("Dáselo a Marta, perdón, a Lucía."), "Dáselo a Lucía.")
    check(text("Llego a las cinco, no, mejor dicho, a las seis."), "Llego a las seis.")
    check(text("Está en la cocina, digo, en el salón."), "Está en la cocina, digo, en el salón.")
    check(
      text(
        "Hay tres cosas que hacer: primero, arreglar el login, segundo, escribir los tests y, tercero, avisar al equipo."
      ),
      "Hay tres cosas que hacer:\n1. Arreglar el login\n2. Escribir los tests\n3. Avisar al equipo")
    check(
      text("Primero compra pan, segundo limpia la mesa y tercero descansa. Luego me avisas."),
      "1. Compra pan\n2. Limpia la mesa\n3. Descansa\nLuego me avisas.")
    check(
      text(
        "Primero compra pan, segundo limpia la mesa y tercero descansa.", app: "com.apple.Terminal"),
      "Primero compra pan, segundo limpia la mesa y tercero descansa")
    check(
      text("La reunión es el 14 de enero a las 4 y media en la sala 3."),
      "La reunión es el 14 de enero a las 4:30 en la sala 3.")
    check(text("Nació el catorce de enero de 2.027."), "Nació el 14 de enero de 2027.")
    check(text("Baja un 30 por ciento y espera 200 milisegundos."), "Baja un 30 % y espera 200 ms.")
    check(text("Hola , qué tal  estás ."), "Hola, qué tal estás.")
    check(text("Crea el archivo .env aquí."), "Crea el archivo .env aquí.")
    check(text("Hola. Adiós.") { $1.styles["notes"] = "casual" }, "Hola. Adiós.")
    check(text("Voy para allá.") { $1.styles["notes"] = "casual" }, "Voy para allá")
    // English sentences keep Spanish rules out.
    check(text("It was on Tuesday, digo, on Friday."), "It was on Tuesday, digo, on Friday.")
    // Code names, only when known.
    let said = "Renombra la función get user by id a fetch user y arregla los imports."
    check(text(said), said)
    check(
      text(said) { context, _ in context.project = ["getUserById", "fetchUser"] },
      "Renombra la función getUserById a fetchUser y arregla los imports.")
    check(
      text("Llama a FetchUser ahora.") { context, _ in context.nearby = "let a = fetchUser()" },
      "Llama a fetchUser ahora.")
    check(
      text("I need to log in now.") { context, _ in context.project = ["logIn"] },
      "I need to log in now.")
    check(
      text("Usa la función get user.") { context, _ in context.project = ["getUser", "get_user"] },
      "Usa la función get user.")
    finish("cleanup")
  }

  /// Without word lists the app must say so and touch as little as possible.
  static func missingWords() {
    let yes: @Sendable (String) -> Bool = { _ in true }
    for (es, en) in [(false, false), (true, false), (false, true)] {
      let lexicon = Lexicon(spanish: es ? yes : nil, english: en ? yes : nil)
      let limited = Engine(lexicon: lexicon)
      precondition(limited.status == .missing(spanish: !es, english: !en))
      for same in ["Haz un comit.", "El Inter ganó.", "Lanza git merch main."] {
        check(text(same, words: LanguageBench.tuningTerms, engine: limited), same)
      }
      check(
        text("Haz un comit.", "Haz un commit.", words: ["commit"], engine: limited), "Haz un comit."
      )
      // Two transcripts and a known action are enough even without lists.
      check(
        text("Lanza git merch main.", "Lanza git merge main.", engine: limited),
        "Lanza git merge main.")
    }
    precondition(Lexicon.load().status == Lexicon.system.status)
    finish("missing word lists")
  }

  static func tools() {
    let w = LanguageBench.tuningTerms
    // Repaired: the action of a known tool, with or without the second transcript.
    for (said, biased, want) in [
      ("Ejecuta git merch main.", nil, "Ejecuta git merge main."),
      ("Git merch main.", nil, "Git merge main."),
      ("Ejecuta git merch main.", "Ejecuta git merge main.", "Ejecuta git merge main."),
      ("Haz git comit y git puch.", nil, "Haz git commit y git push."),
      ("No hagas git merch todavía.", "Haz git merge todavía.", "No hagas git merge todavía."),
      ("Lanza git ribeis main.", nil, "Lanza git rebase main."),
      ("Lanza npm tesst y luego swift bild.", nil, "Lanza npm test y luego swift build."),
      (
        "Run git merch feature and docker bild.", "Run git merge feature and docker build.",
        "Run git merge feature and docker build."
      ),
      ("Lanza brew updeit ya.", nil, "Lanza brew update ya."),
      ("Lanza git comet ahora.", "Lanza git commit ahora.", "Lanza git commit ahora."),
      ("Lanza git merch merch.", nil, "Lanza git merge merch."),
    ] as [(String, String?, String)] { check(text(said, biased, words: w), want) }
    // A tool without a list needs a listed word and both transcripts.
    check(
      text("Usa kubectl aplai ya.", "Usa kubectl apply ya.", words: ["apply"]),
      "Usa kubectl apply ya.")
    check(text("Usa kubectl aplai ya.", words: ["apply"]), "Usa kubectl aplai ya.")
    check(text("Usa kubectl aplai ya.", "Usa kubectl apply ya."), "Usa kubectl aplai ya.")
    // Left alone, whatever the second transcript says.
    for (said, biased) in [
      ("Lanza git checkout merch.", "Lanza git checkout merge."),
      ("Lanza git push origin comit.", "Lanza git push origin commit."),
      ("Haz git merge de la rama merch.", "Haz git merge de la rama merge."),
      ("Lanza git add ridmi.", "Lanza git add README."),
      ("Lanza npm run bild.", "Lanza npm run build."),
      ("Lanza git --merch main.", "Lanza git --merge main."),
      ("Lanza git ./merch main.", "Lanza git merge main."),
      ("Lanza git merch2 main.", "Lanza git merge main."),
      ("Escribe \"git merch\" tal cual.", "Escribe \"git merge\" tal cual."),
      ("Lanza git comit --amend -m merch.", nil),
      ("Lanza git puch --force.", "Lanza git push --force."),
      ("Lanza git puch force main.", "Lanza git push force main."),
      ("Lanza git resét --hard main.", "Lanza git reset --hard main."),
      ("Lanza rm merch.", "Lanza rm merge."),
      ("Lanza rm -rf bild y git merch.", "Lanza rm -rf build y git merge."),
      ("Lanza docker sistem prune.", "Lanza docker system prune."),
      ("Lanza npm uninstal jq.", "Lanza npm uninstall jq."),
      // As close to the listed "merge" as to "search".
      ("Lanza brew serch jq.", nil),
      // It also sounds like "uninstall".
      ("Lanza npm instal jq.", "Lanza npm install jq."),
      ("Lanza npm publis ya.", "Lanza npm publish ya."),
      // Two actions sound close, or the second transcript heard another one.
      ("Lanza git puss main.", "Lanza git push main."),
      ("Lanza git merch main.", "Lanza git fetch main."),
      // Valid words, forms and prose about the tool, without a second opinion.
      ("Lanza git comet ahora.", nil), ("Lanza npm star ahora.", nil),
      ("Mira los git commits de ayer.", nil),
      ("Con git como base vamos bien.", "Con git commit base vamos bien."),
      ("Usamos git para todo.", "Usamos git pull todo."),
      ("I think git is great.", "I think git init great."),
      ("Swift es rápido.", "Swift test rápido."),
      ("Prefiero docker porque pesa poco.", "Prefiero docker push pesa poco."),
      ("Lanza git ridmi.", "Lanza git README."),
    ] as [(String, String?)] {
      let want =
        said == "Lanza git comit --amend -m merch." ? "Lanza git commit --amend -m merch." : said
      check(text(said, biased, words: w), want)
    }
    // Literal mode needs the second transcript.
    check(text("Lanza git merch main.", words: w) { $1.literal = true }, "Lanza git merch main.")
    check(
      text("Lanza git merch main.", "Lanza git merge main.", words: w) { $1.literal = true },
      "Lanza git merge main.")
    // Properties: after the action nothing changes; with a destructive word nothing changes at all.
    let tails = [
      "merch", "--comit", "src/comit.swift", "origin comit", "-m merch", "v2.0 merch", "30",
    ]
    let heard = ["merch", "comit", "puch", "ribeis", "staX", "pul", "clon", "fech"]
    for action in heard {
      for tail in tails {
        for biased in [nil, "Lanza git merge commit.", "Lanza git commit merge."] as [String?] {
          let got = text("Lanza git \(action) \(tail).", biased, words: w)
          precondition(got.hasPrefix("Lanza git ") && got.hasSuffix(" \(tail)."), got)
        }
      }
      for danger in ["--force", "--hard", "reset", "-D merch", "force", "delete", "drop", "rm"] {
        let said = "Lanza git \(action) \(danger)."
        check(text(said, "Lanza git merge \(danger).", words: w), said)
      }
    }
    finish("commands of known tools")
  }

  static func commands() {
    for (said, want) in [
      ("Borra eso.", Intent.deleteLast), ("Envíalo.", .send), ("Nueva línea.", .newline),
      ("Delete that.", .deleteLast), ("Send it!", .send), ("New line", .newline),
      ("Eh, borra eso.", .deleteLast), ("Cancela.", .discard), ("Cancela el dictado.", .discard), ("Cancel that.", .discard),
    ] { precondition(output(said).intent == want, said) }
    for said in ["Borra eso de ahí.", "¿Envíalo?", "Send it to me.", "Dijo «envíalo»."] {
      check(text(said), said)
    }
    func select(_ said: String) -> Intent {
      output(said) { context, _ in context.selection = "Hola" }.intent
    }
    for said in [
      "Hazlo más corto.", "Tradúcelo al inglés.", "Make this shorter.", "Corrige la ortografía.",
    ] {
      precondition(select(said) == .rewrite(said), said)
      check(text(said), said)
    }
    for said in ["Resume las novedades del día.", "Hazlo mañana.", "Hola a todos."] {
      precondition(select(said) == .text(said), said)
    }
    func snippets(_ context: inout Context, _ preferences: inout Preferences) {
      preferences.snippets = ["mi correo": "me@example.com"]
    }
    check(text("Mi correo.") { snippets(&$0, &$1) }, "me@example.com")
    check(text("Inserta mi correo.") { snippets(&$0, &$1) }, "me@example.com")
    check(text("Mira mi correo.") { snippets(&$0, &$1) }, "Mira mi correo.")
    finish("commands, rewrite and snippets")
  }

  static func selection() {
    var context = Context()
    precondition(engine.words(context, vocabulary: [], app: "notes").isEmpty)
    let twenty = (0..<20).map { "Term\(Character(UnicodeScalar(65 + $0)!))x" }
    precondition(
      engine.words(context, vocabulary: twenty, app: "notes") == Array(twenty.prefix(12)))
    precondition(engine.words(context, vocabulary: [], app: coding).count == 6)
    func many(_ tag: String) -> [String] {
      (0..<40).map { "\(tag)Name\(Character(UnicodeScalar(65 + $0 % 26)!))\($0 < 26 ? "a" : "b")" }
    }
    context.nearby = many("near").joined(separator: " ")
    context.window = many("window").joined(separator: " ")
    context.project = many("nearProject")
    let all = engine.words(context, vocabulary: twenty, app: coding)
    precondition(all.count == 30)
    precondition(
      all.count { $0.hasPrefix("nearName") } == 10 && all.count { $0.hasPrefix("Term") } == 12)
    precondition(all.count { $0.hasPrefix("window") } <= 6 && all.first == "nearNameNb")
    context = Context()
    context.nearby =
      "write to someone@example.com with key " + ["sk", "live", "NotARealKey000"].joined(separator: "_")
      + " at https://a.example/PathName"
    precondition(engine.words(context, vocabulary: [], app: "notes").isEmpty)
    context.nearby = "usa getUserById aquí"
    precondition(
      engine.words(context, vocabulary: ["getuserbyid"], app: "notes") == ["getUserById"])
    // Far more text than the budget allows.
    context.nearby = String(repeating: "alphaBeta gamma delta ", count: 20_000)
    context.window = context.nearby
    context.project = many("alpha") + (0..<5000).map { "projectName\($0)" }
    var times = [Double]()
    for _ in 0..<200 {
      times.append(measure { _ = engine.words(context, vocabulary: twenty, app: coding) })
    }
    times.sort()
    print(
      String(
        format: "     words on a huge window: median %.2f ms, p95 %.2f ms (budget 3)", times[100],
        times[190]))
    finish("word selection")
  }

  static func learning() {
    let (a, b) = (UUID(), UUID())
    func learned(_ items: [Correction]) -> Learned { Learned(items) }
    precondition(learned([Correction(a, "ritmi", "README")]).words.isEmpty)
    precondition(
      learned([Correction(a, "ritmi", "README"), Correction(a, "ritmi", "README")]).words.isEmpty)
    let two = [Correction(a, "ritmi", "README"), Correction(b, "redmi", "README")]
    precondition(learned(two).words == ["README"])
    let undone = learned(two + [Correction(a, "ritmi", "README", undo: true)])
    precondition(undone.words.isEmpty)
    let more = learned(
      two + [
        Correction(UUID(), "ridmy", "README"), Correction(UUID(), "ridme", "README"),
        Correction(a, "ritmi", "README", undo: true),
      ])
    precondition(more.words == ["README"])
    // The undone pair stays blocked even though the word is still known.
    check(
      text("Abre el ritmi.", "Abre el README.", words: more.words, engine: Engine(learned: more)),
      "Abre el ritmi.")
    check(
      text("Abre el redmi.", "Abre el README.", words: more.words, engine: Engine(learned: more)),
      "Abre el README.")
    for (before, after) in [
      ("commit", "commits"), ("mergea", "mergear"), ("revisa", "revisar"), ("camion", "camión"),
      ("casa", "caza"), ("perro", "Supabase"), ("no", "merge"), ("30", "40"), ("hola", "Hola"),
    ] {
      precondition(
        learned([Correction(a, before, after), Correction(b, before, after)]).words.isEmpty, before)
    }
    let phrase = learned([
      Correction(a, "Luego pásale el Inter.", "Luego pásale el linter."),
      Correction(b, "Y pásale el Inter ya.", "Y pásale el linter ya."),
    ])
    precondition(phrase.words == ["linter"] && phrase.rules.count == 1)
    let taught = Engine(learned: phrase)
    check(text("Haz merge y pásale el Inter.", engine: taught), "Haz merge y pásale el linter.")
    check(
      text("El Inter ganó el partido.", words: ["linter"], engine: taught),
      "El Inter ganó el partido.")
    finish("learning")
  }

  // MARK: Bench

  struct Score {
    var good = 0, total = 0
    var misses = [String]()
    mutating func add(_ got: String, _ want: String, _ said: String) {
      total += 1
      if got == want { good += 1 } else { misses.append("\(said)\n       -> \(got)") }
    }
    var description: String { "\(good)/\(total)" }
  }

  static func measure(_ body: () -> Void) -> Double {
    let time = ContinuousClock().measure(body)
    return Double(time.components.attoseconds) / 1e15 + Double(time.components.seconds) * 1000
  }

  static func bench(requireTerms: Bool = false) {
    typealias B = LanguageBench
    let words = B.tuningTerms + B.heldOutTerms
    let normal = B.lines(B.spanish) + B.lines(B.english)
    let traps = B.rows(B.termTraps)
    let rules = B.lines(B.ruleTraps)
    let terms = B.rows(B.terms)
    precondition(normal.count >= 300 && traps.count + rules.count >= 100 && terms.count >= 100)
    var times = [Double]()
    func say(_ plain: String, _ biased: String?) -> String {
      times.append(
        measure {
          _ = engine.interpret(
            Transcript(plain, biased: biased), context: Context(), words: words, app: coding,
            preferences: Preferences())
        })
      return text(plain, biased, words: words, app: coding)
    }
    var normals = [Score(), Score()]
    var trapped = [Score(), Score()]
    var hits = [Score(), Score()]
    for (i, line) in normal.enumerated() { normals[i % 2].add(say(line, line), line, line) }
    for (i, line) in rules.enumerated() { trapped[i % 2].add(say(line, line), line, line) }
    for row in traps {
      let set = B.tuningTerms.contains(row[0]) ? 0 : 1
      trapped[set].add(say(row[1], row[2]), row[1], row[1])
    }
    for row in terms {
      let set = B.tuningTerms.contains(row[0]) ? 0 : 1
      hits[set].add(say(row[1], row[2] == "-" ? nil : row[2]), row[3], row[1])
    }
    // Outside an explicit self-correction, negations and figures come out exactly as they went in.
    let negations: Set = [
      "no", "ni", "nunca", "nadie", "nada", "sin", "tampoco", "not", "never", "nothing", "don't",
      "can't", "without", "nobody",
    ]
    func locked(_ text: String) -> [String] {
      text.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
        .filter { negations.contains($0) || $0.contains(where: \.isNumber) }
    }
    var kept = Score()
    for (plain, biased) in normal.map({ ($0, $0) }) + rules.map({ ($0, $0) })
      + traps.map({ ($0[1], $0[2]) }) + terms.map({ ($0[1], $0[2]) })
    {
      let got = text(plain, biased, words: words, app: coding)
      kept.add(locked(got).joined(separator: " "), locked(plain).joined(separator: " "), plain)
    }
    // Five minutes of speech in a single pass, as the architecture allows.
    let long = B.lines(B.spanish).prefix(100).joined(separator: " ") + " Haz un comit."
    var longText = ""
    let longTime = measure { longText = text(long, words: words, app: coding) }
    check(longText, long.replacingOccurrences(of: "comit", with: "commit"))
    // Every word of every normal sentence swapped by its closest term in the second transcript.
    var hostile = Score()
    for (n, line) in normal.enumerated() {
      let parts = line.split(separator: " ").map(String.init)
      let i = n % parts.count
      for term in [words[n % words.count], words[(n * 7 + 3) % words.count]] {
        var other = parts
        other[i] = term
        hostile.add(text(line, other.joined(separator: " "), words: words), line, line)
      }
    }
    for (name, scores) in [
      ("normal unchanged", normals), ("traps unchanged", trapped), ("terms right", hits),
    ] {
      print("BENCH \(name): tuning \(scores[0].description), held-out \(scores[1].description)")
      // Held-out misses are only counted: reading them would turn them into tuning data.
      for miss in scores[0].misses { print("  tuning: \(miss)") }
    }
    if requireTerms && (engine.status != .ready || hits[1].total == 0 || hits[1].good * 100 < 95 * hits[1].total) {
      print("FAIL held-out terms must reach 95% with the system lexicon available")
      exit(1)
    }
    print("BENCH hostile second transcript, unchanged: \(hostile.description)")
    for miss in hostile.misses { print("  \(miss)") }
    print("BENCH negations and figures intact: \(kept.description)")
    for miss in kept.misses { print("  \(miss)") }
    precondition(kept.good == kept.total && hostile.good == hostile.total)
    precondition(normals.allSatisfy { $0.good == $0.total }, "a normal sentence changed")
    precondition(trapped.reduce(0) { $0 + $1.total - $1.good } <= 1, "too many traps changed")
    print(
      String(
        format: "BENCH %d words in one dictation: %.1f ms", long.split(separator: " ").count,
        longTime))
    times.sort()
    print(
      String(
        format: "BENCH time per sentence: median %.2f ms, p95 %.2f ms, max %.2f ms",
        times[times.count / 2], times[times.count * 95 / 100], times.last!))
  }
}
