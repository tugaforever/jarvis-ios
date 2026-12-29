import Foundation

/// Percebe datas ditas em português: "amanhã às 6", "daqui a 20 minutos", "sexta às 15 e meia".
enum Quando {
    struct Resultado: Equatable {
        var data: Date
        /// O que sobra da frase depois de tirar a data.
        var resto: String
        var temHora: Bool
    }

    static let numeros: [String: Int] = [
        "um": 1, "uma": 1, "dois": 2, "duas": 2, "três": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7,
        "oito": 8, "nove": 9, "dez": 10, "onze": 11, "doze": 12, "quinze": 15, "vinte": 20, "trinta": 30, "quarenta": 40,
    ]
    private static let numero = "(\\d+|" + numeros.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")"

    static func valor(_ s: String) -> Int? { Int(s) ?? numeros[s.lowercased()] }

    /// Procura e devolve os grupos e o sítio da frase inteira.
    static func achar(_ padrao: String, _ texto: String) -> (grupos: [String?], onde: Range<String.Index>)? {
        guard let re = try? NSRegularExpression(pattern: padrao, options: [.caseInsensitive]),
              let m = re.firstMatch(in: texto, range: NSRange(texto.startIndex..., in: texto)),
              let todo = Range(m.range, in: texto) else { return nil }
        let g = (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: texto).map { String(texto[$0]) } }
        return (g, todo)
    }

    static func ler(_ frase: String, agora: Date = Date(), calendario: Calendar = .current) -> Resultado? {
        var t = frase
        let cal = calendario
        func tirar(_ r: Range<String.Index>) { t.replaceSubrange(r, with: " ") }
        func limpo() -> String {
            t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?"))
        }

        // daqui a meia hora / daqui a 20 minutos
        if let m = achar("\\b(daqui a|dentro de)\\s+meia hora\\b", t) {
            tirar(m.onde)
            return Resultado(data: agora.addingTimeInterval(1800), resto: limpo(), temHora: true)
        }
        if let m = achar("\\b(daqui a|dentro de)\\s+" + numero + "\\s+(minutos?|min|horas?|dias?|semanas?)(\\s+e meia)?\\b", t),
           let n = m.grupos[2].flatMap(valor), let u = m.grupos[3]?.lowercased() {
            tirar(m.onde)
            var d = agora
            if u.hasPrefix("min") { d = agora.addingTimeInterval(Double(n) * 60) }
            else if u.hasPrefix("hora") { d = agora.addingTimeInterval(Double(n) * 3600 + (m.grupos[4] != nil ? 1800 : 0)) }
            else {
                d = cal.date(byAdding: .day, value: u.hasPrefix("dia") ? n : n * 7, to: agora)!
                if let h = hora(&t) {
                    d = por(h, em: d, cal)
                    return Resultado(data: d, resto: limpo(), temHora: true)
                }
                return Resultado(data: por((9, 0, true), em: d, cal), resto: limpo(), temHora: false)
            }
            return Resultado(data: d, resto: limpo(), temHora: true)
        }

        var dia: Date?
        if let m = achar("\\bdepois de amanhã\\b", t) { dia = cal.date(byAdding: .day, value: 2, to: agora); tirar(m.onde) }
        else if let m = achar("\\bamanhã\\b", t) { dia = cal.date(byAdding: .day, value: 1, to: agora); tirar(m.onde) }
        else if let m = achar("\\bhoje\\b", t) { dia = agora; tirar(m.onde) }
        else if let m = achar("\\b(?:n[ao]\\s+|à\\s+|ao\\s+)?(?:próxim[ao]\\s+)?(domingo|segunda|terça|quarta|quinta|sexta|sábado)(?:-feira| feira)?\\b(?:\\s+que vem)?", t),
                let nome = m.grupos[1]?.lowercased(),
                let alvo = ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"].firstIndex(of: nome) {
            let atual = cal.component(.weekday, from: agora) - 1
            let faltam = (alvo - atual + 7) % 7
            dia = cal.date(byAdding: .day, value: faltam == 0 ? 7 : faltam, to: agora)
            tirar(m.onde)
        } else if let m = achar("\\b(?:n?o\\s+)?dia\\s+(\\d{1,2})(?:\\s+de\\s+(janeiro|fevereiro|março|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro))?\\b", t),
                  let n = m.grupos[1].flatMap({ Int($0) }), (1...31).contains(n) {
            let meses = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
            var c = DateComponents(); c.day = n; c.hour = 9
            if let mes = m.grupos[2]?.lowercased(), let i = meses.firstIndex(of: mes) { c.month = i + 1 }
            dia = cal.nextDate(after: agora, matching: c, matchingPolicy: .nextTime)
            tirar(m.onde)
        }

        let dita = hora(&t)
        if dia == nil && dita == nil { return nil }
        guard let base = dia else {
            // só a hora: a próxima vez que o relógio lá chegar
            let (hh, mm, certa) = dita!
            var d = por((hh, mm, true), em: agora, cal)
            if d <= agora, !certa, hh < 12 { d = por((hh + 12, mm, true), em: agora, cal) }
            if d <= agora { d = cal.date(byAdding: .day, value: 1, to: por((hh, mm, true), em: agora, cal))! }
            return Resultado(data: d, resto: limpo(), temHora: true)
        }
        guard let h = dita else { return Resultado(data: por((9, 0, true), em: base, cal), resto: limpo(), temHora: false) }
        var d = por(h, em: base, cal)
        if d <= agora, cal.isDate(base, inSameDayAs: agora), !h.2, h.0 < 12 { d = por((h.0 + 12, h.1, true), em: base, cal) }
        return Resultado(data: d, resto: limpo(), temHora: true)
    }

    private static func por(_ h: (Int, Int, Bool), em dia: Date, _ cal: Calendar) -> Date {
        cal.date(bySettingHour: h.0, minute: h.1, second: 0, of: dia) ?? dia
    }

    /// Devolve hora, minuto e se foi dito de manhã, de tarde ou em 24 horas.
    private static func hora(_ t: inout String) -> (Int, Int, Bool)? {
        if let m = achar("\\b(?:ao|à)\\s+(meio-dia|meio dia|meia-noite|meia noite)(\\s+e meia)?\\b", t), let q = m.grupos[1]?.lowercased() {
            t.replaceSubrange(m.onde, with: " ")
            let min = m.grupos[2] != nil ? 30 : 0
            return q.hasPrefix("meio") ? (12, min, true) : (0, min, true)
        }
        let p = "(?:\\b(?:às?|pelas|para as)\\s+)" + numero + "(?:\\s*(?::|h)\\s*(\\d{2})|\\s+e\\s+(meia|um quarto|" + String(numero.dropFirst()) + ")?\\s*(?:horas|h)?(?:\\s+(da manhã|da tarde|da noite|da madrugada))?(?![\\p{L}\\d])"
        guard let m = achar(p, t), var h = m.grupos[1].flatMap(valor), h < 24 else { return nil }
        var min = 0
        if let x = m.grupos[2], let v = Int(x) { min = v }
        if let x = m.grupos[3]?.lowercased() { min = x == "meia" ? 30 : x == "um quarto" ? 15 : valor(x) ?? 0 }
        guard min < 60 else { return nil }
        var certa = h > 12 || h == 0
        if let parte = m.grupos.last.flatMap({ $0 })?.lowercased() {
            certa = true
            if parte != "da manhã", parte != "da madrugada", h < 12 { h += 12 }
        }
        t.replaceSubrange(m.onde, with: " ")
        return (h, min, certa)
    }
}
