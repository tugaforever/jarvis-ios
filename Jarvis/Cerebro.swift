import Foundation
import FoundationModels
import Observation

/// Decide o que fazer com cada pedido. Os pedidos simples são resolvidos na hora;
/// o resto vai para a inteligência da Apple, que corre no próprio iPhone.
@MainActor @Observable
final class Cerebro {
    static let unico = Cerebro()
    private let memoria = Memoria.unica
    var aPensar = false
    private var sessao: LanguageModelSession?

    /// nil quando está tudo pronto; senão, o que falta.
    var falta: String? {
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(.appleIntelligenceNotEnabled): return "Para conversarmos, ligue a Apple Intelligence nas Definições do iPhone, em Apple Intelligence & Siri."
        case .unavailable(.modelNotReady): return "O iPhone ainda está a descarregar a inteligência. Tente daqui a um bocado, com Wi-Fi."
        case .unavailable: return "Este iPhone não deixa usar a inteligência da Apple."
        }
    }

    func responder(_ frase: String) async -> String {
        memoria.dados.falas.append(Fala(minha: true, texto: frase))
        aPensar = true
        let r = await tratar(frase)
        aPensar = false
        memoria.dados.falas.append(Fala(minha: false, texto: r))
        if memoria.dados.falas.count > 400 { memoria.dados.falas.removeFirst(memoria.dados.falas.count - 400) }
        return r
    }

    func esquecerConversa() { sessao = nil; memoria.dados.falas = [] }

    private func tratar(_ frase: String) async -> String {
        switch Pedido.ler(frase) {
        case .lembrar(let texto, let data):
            let ok = await memoria.juntar(texto, quando: data)
            return ok ? "Muito bem, senhor. \(texto), \(data.dito)." : "Guardei \"\(texto)\" para \(data.dito), mas não o consigo avisar. Ligue as notificações do Jarvis nas Definições."
        case .lembrarSemHora(let texto):
            await memoria.juntar(texto)
            return "Está na lista, senhor: \(texto). Se quiser um aviso, diga-me a que horas."
        case .tarefa(let texto):
            await memoria.juntar(texto)
            return "Está na lista, senhor: \(texto)."
        case .feita(let texto):
            guard let t = memoria.procurar(texto) else { return "Receio não saber a que tarefa se refere. Pode riscá-la no separador Dia." }
            memoria.marcar(t, feita: true)
            return "Excelente. Risquei \"\(t.texto)\"."
        case .gasto(let valor, let em):
            memoria.dados.gastos.append(Gasto(valor: valor, em: em))
            return "\(valor.euros) em \(em.lowercased()), apontado. Este mês vai em \(memoria.total(mes: true).euros)."
        case .nota(let texto):
            memoria.dados.notas.append(Nota(texto: texto))
            return "Nota guardada, senhor."
        case .dia: return resumo()
        case .quantoGastei(let mes):
            let t = memoria.total(mes: mes)
            return t == 0 ? "Ainda não apontou gastos \(mes ? "este mês" : "hoje"), senhor." : "\(mes ? "Este mês" : "Hoje") gastou \(t.euros), senhor."
        case .conversa(let texto): return await conversar(texto)
        }
    }

    func resumo() -> String {
        let fim = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        let hoje = memoria.porFazer.filter { ($0.quando ?? .distantFuture) < fim }, soltas = memoria.porFazer.filter { $0.quando == nil }
        if hoje.isEmpty && soltas.isEmpty { return "Tem o dia livre, senhor. Nada marcado e nada na lista." }
        var p: [String] = []
        if !hoje.isEmpty { p.append("Para hoje, senhor: " + hoje.map { "\($0.texto), \($0.quando! < Date() ? "que já passou da hora" : $0.quando!.dito.replacingOccurrences(of: "hoje ", with: ""))" }.joined(separator: "; ") + ".") }
        if !soltas.isEmpty { p.append("Na lista, sem hora: " + soltas.prefix(5).map(\.texto).joined(separator: ", ") + (soltas.count > 5 ? " e mais \(soltas.count - 5)" : "") + ".") }
        return p.joined(separator: " ")
    }

    // MARK: conversa

    private func novaSessao() -> LanguageModelSession {
        LanguageModelSession(tools: [VerTarefas(), VerNotas(), VerGastos()], instructions: """
        És o Jarvis, o assistente pessoal do utilizador, dentro do iPhone dele.
        És calmo, educado e muito competente, como um mordomo discreto, com um humor seco de vez em quando. És um homem.
        Responde sempre em português de Portugal. Trata-o por "senhor", na terceira pessoa, sem repetir "senhor" em todas as frases.
        As respostas são lidas em voz alta: usa uma a três frases curtas, sem listas, sem símbolos e sem emojis.
        Quando a pergunta é sobre as tarefas, notas ou gastos dele, usa as ferramentas. Nunca inventes o que está guardado.
        Não tens internet. Se não souberes, ou se a resposta depender de notícias, preços ou do tempo que faz, diz isso com simplicidade.
        Não consegues criar tarefas nem lembretes nesta conversa. Se ele pedir, diz-lhe para o dizer assim: "lembra-me às seis de ligar à Ana".
        """)
    }

    private func conversar(_ texto: String) async -> String {
        if let falta { return falta }
        for tentativa in 0..<2 {
            let s = sessao ?? novaSessao()
            sessao = s
            do {
                return try await s.respond(to: texto).content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch let e as LanguageModelSession.GenerationError {
                switch e {
                case .exceededContextWindowSize where tentativa == 0:
                    sessao = nil   // a conversa ficou grande demais: começa outra e repete
                case .guardrailViolation: sessao = nil; return "A Apple não me deixa responder a isso."
                case .unsupportedLanguageOrLocale: return "A inteligência da Apple ainda não funciona em português neste iPhone. Veja se há uma atualização do iOS."
                default: sessao = nil; return "Peço desculpa, não me ocorreu uma resposta. Pode repetir?"
                }
            } catch { sessao = nil; return "Peço desculpa, não me ocorreu uma resposta. Pode repetir?" }
        }
        return "A conversa ficou comprida demais. Pode repetir a última pergunta?"
    }
}

// Ferramentas só de leitura: a inteligência pode ver o que está guardado, mas não muda nada.
@Generable struct Filtro { @Guide(description: "Palavra a procurar, ou vazio para ver tudo") var palavra: String }

struct VerTarefas: Tool {
    let name = "verTarefas"
    let description = "Mostra as tarefas e lembretes por fazer do utilizador"
    func call(arguments: Filtro) async throws -> String {
        await MainActor.run {
            let l = Memoria.unica.porFazer.prefix(20).map { "\($0.texto)\($0.quando.map { ", \($0.dito)" } ?? "")" }
            return l.isEmpty ? "Não há tarefas por fazer." : l.joined(separator: "\n")
        }
    }
}
struct VerNotas: Tool {
    let name = "verNotas"
    let description = "Procura nas notas guardadas do utilizador"
    func call(arguments: Filtro) async throws -> String {
        await MainActor.run {
            let p = arguments.palavra.trimmingCharacters(in: .whitespaces), n = Memoria.unica.dados.notas.reversed()
            let l = n.filter { p.isEmpty || $0.texto.localizedStandardContains(p) }.prefix(12).map { String($0.texto.prefix(200)) }
            return l.isEmpty ? "Não há notas sobre isso." : l.joined(separator: "\n")
        }
    }
}
struct VerGastos: Tool {
    let name = "verGastos"
    let description = "Mostra os gastos deste mês do utilizador"
    func call(arguments: Filtro) async throws -> String {
        await MainActor.run {
            let p = arguments.palavra.trimmingCharacters(in: .whitespaces)
            let l = Memoria.unica.gastos(mes: true).filter { p.isEmpty || $0.em.localizedStandardContains(p) }
            return l.isEmpty ? "Não há gastos este mês." : "Total: \(l.reduce(0) { $0 + $1.valor }.euros)\n" + l.prefix(25).map { "\($0.em): \($0.valor.euros)" }.joined(separator: "\n")
        }
    }
}
