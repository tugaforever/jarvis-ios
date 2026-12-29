import Foundation

/// O que o Jarvis percebe sem precisar da inteligência artificial. É imediato e funciona sempre.
enum Pedido: Equatable {
    case lembrar(texto: String, data: Date)
    case lembrarSemHora(texto: String)
    case tarefa(String)
    case feita(String)
    case gasto(valor: Double, em: String)
    case nota(String)
    case dia
    case quantoGastei(mes: Bool)
    case conversa(String)

    static func ler(_ bruto: String, agora: Date = Date(), calendario: Calendar = .current) -> Pedido {
        var f = bruto.trimmingCharacters(in: .whitespacesAndNewlines)
        if let m = Quando.achar("^(?:olá |ei |ok |hey )?jarvis[,.!]?\\s+", f) { f.removeSubrange(m.onde) }
        if let m = Quando.achar("[,.]?\\s*(?:por favor|se faz favor)[.!]?$", f) { f.removeSubrange(m.onde) }

        if Quando.achar("^(?:o que|que)\\s+(?:é que\\s+)?tenho\\s+(?:para\\s+)?(?:hoje|fazer|marcado)|^como (?:está|é) o meu dia|^resumo do dia", f) != nil { return .dia }
        if let m = Quando.achar("^quanto\\s+(?:é que\\s+)?(?:já\\s+)?gastei(.*)$", f) {
            return .quantoGastei(mes: !(m.grupos[1] ?? "").lowercased().contains("hoje"))
        }
        // "quanto custa..." e outras perguntas não são registos
        let pergunta = f.hasSuffix("?")

        if !pergunta, let g = gasto(f) { return g }

        if let m = Quando.achar("^(?:lembra-me|lembra me|relembra-me|avisa-me|avisa me|põe um lembrete|cria um lembrete|marca)\\s*", f) {
            let resto = String(f[m.onde.upperBound...])
            if let q = Quando.ler(resto, agora: agora, calendario: calendario) { return .lembrar(texto: assunto(q.resto), data: q.data) }
            return .lembrarSemHora(texto: assunto(resto))
        }
        if let m = Quando.achar("^(?:acorda-me|desperta-me)\\s*", f), let q = Quando.ler(String(f[m.onde.upperBound...]), agora: agora, calendario: calendario) {
            return .lembrar(texto: "Acordar", data: q.data)
        }
        if !pergunta, let m = Quando.achar("^(?:tenho de|tenho que|preciso de|adiciona|acrescenta|nova tarefa|tarefa)\\s*:?\\s+(.+)$", f), let x = m.grupos[1] {
            if let q = Quando.ler(x, agora: agora, calendario: calendario), q.temHora { return .lembrar(texto: assunto(q.resto), data: q.data) }
            return .tarefa(assunto(tirarFim(x, "(?:à|a|na) (?:minha )?lista(?: de tarefas)?")))
        }
        if let m = Quando.achar("^(?:já fiz|já tratei de|já comprei|acabei de|risca|conclui|marca como feito)\\s*:?\\s+(.+)$", f), let x = m.grupos[1] { return .feita(assunto(x)) }
        if let m = Quando.achar("^(?:toma nota|anota|aponta|escreve|guarda|nota)(?:\\s+(?:que|isto|de que))?\\s*:?\\s+(.+)$", f), let x = m.grupos[1] { return .nota(maiuscula(x)) }
        return .conversa(f)
    }

    private static func gasto(_ f: String) -> Pedido? {
        let v = "(\\d+(?:[.,]\\d{1,2})?)\\s*(?:€|euros?|eur|paus)(?:\\s+e\\s+(\\d{1,2})(?:\\s*c[eê]ntimos)?)?"
        guard Quando.achar("^(?:gastei|paguei|comprei|custou-me|foram)\\b", f) != nil, let m = Quando.achar(v, f), let n = m.grupos[1] else { return nil }
        var valor = Double(n.replacingOccurrences(of: ",", with: ".")) ?? 0
        if let c = m.grupos[2].flatMap({ Double($0) }) { valor += c / 100 }
        guard valor > 0 else { return nil }
        var r = f
        r.removeSubrange(m.onde)
        if let x = Quando.achar("^(?:gastei|paguei|comprei|custou-me|foram)\\s*", r) { r.removeSubrange(x.onde) }
        r = r.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .,!"))
        if let x = Quando.achar("^(?:n[oa]s?|em|pel[oa]s?|de|d[oa]s?|por|para)\\s+(?:um |uma |o |a )?", r) { r.removeSubrange(x.onde) }
        r = tirarFim(r, "(?:por|em|de)")
        return .gasto(valor: valor, em: r.isEmpty ? "Sem descrição" : maiuscula(r))
    }

    private static func tirarFim(_ s: String, _ p: String) -> String {
        guard let m = Quando.achar("\\s+" + p + "[.!]?$", s) else { return s }
        var r = s; r.removeSubrange(m.onde); return r
    }
    private static func assunto(_ s: String) -> String {
        var r = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!"))
        if let m = Quando.achar("^(?:de que|que|de|para|uma?)\\s+", r) { r.removeSubrange(m.onde) }
        return r.isEmpty ? "Lembrete" : maiuscula(r)
    }
    static func maiuscula(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
