import Foundation
import Observation
import UserNotifications

struct Tarefa: Codable, Identifiable, Equatable { var id = UUID(); var texto: String; var quando: Date?; var feita = false; var criada = Date() }
struct Gasto: Codable, Identifiable, Equatable { var id = UUID(); var valor: Double; var em: String; var data = Date() }
struct Nota: Codable, Identifiable, Equatable { var id = UUID(); var texto: String; var data = Date() }
struct Fala: Codable, Identifiable, Equatable { var id = UUID(); var minha: Bool; var texto: String; var data = Date() }

/// Tudo o que o Jarvis sabe. Fica num ficheiro cifrado pelo iPhone e não sai do telemóvel.
@MainActor @Observable
final class Memoria {
    static let unica = Memoria()
    struct Dados: Codable { var tarefas: [Tarefa] = []; var gastos: [Gasto] = []; var notas: [Nota] = []; var falas: [Fala] = [] }
    var dados: Dados { didSet { guardar() } }
    private let ficheiro = URL.documentsDirectory.appending(path: "jarvis.json")

    private init() {
        if let d = try? Data(contentsOf: ficheiro) {
            if let x = try? JSONDecoder().decode(Dados.self, from: d) { dados = x; return }
            // não deita fora o que não conseguiu ler
            try? FileManager.default.copyItem(at: ficheiro, to: URL.documentsDirectory.appending(path: "jarvis-estragado-\(Int(Date().timeIntervalSince1970)).json"))
        }
        dados = Dados()
    }
    private func guardar() {
        guard let d = try? JSONEncoder().encode(dados) else { return }
        try? d.write(to: ficheiro, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // tarefas
    var porFazer: [Tarefa] { dados.tarefas.filter { !$0.feita }.sorted { ($0.quando ?? .distantFuture, $0.criada) < ($1.quando ?? .distantFuture, $1.criada) } }
    var feitas: [Tarefa] { dados.tarefas.filter(\.feita) }

    /// Devolve false se havia data mas os avisos estão desligados.
    @discardableResult
    func juntar(_ texto: String, quando: Date? = nil) async -> Bool {
        let t = Tarefa(texto: texto, quando: quando)
        dados.tarefas.append(t)
        return quando == nil ? true : await Avisos.marcar(t)
    }
    func marcar(_ t: Tarefa, feita: Bool) {
        guard let i = dados.tarefas.firstIndex(where: { $0.id == t.id }) else { return }
        dados.tarefas[i].feita = feita
        let nova = dados.tarefas[i]
        if feita { Avisos.tirar(t.id) } else if let q = nova.quando, q > Date() { Task { await Avisos.marcar(nova) } }
    }
    func apagar(_ t: Tarefa) { dados.tarefas.removeAll { $0.id == t.id }; Avisos.tirar(t.id) }

    /// A tarefa por fazer que mais se parece com o que foi dito.
    func procurar(_ texto: String) -> Tarefa? {
        func palavras(_ s: String) -> Set<String> {
            Set(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 })
        }
        let p = palavras(texto)
        let l = porFazer.map { ($0, palavras($0.texto).intersection(p).count) }.filter { $0.1 > 0 }
        guard let melhor = l.max(by: { $0.1 < $1.1 }), l.filter({ $0.1 == melhor.1 }).count == 1 else { return nil }
        return melhor.0
    }

    // gastos
    func total(mes: Bool, agora: Date = Date()) -> Double { gastos(mes: mes, agora: agora).reduce(0) { $0 + $1.valor } }
    func gastos(mes: Bool, agora: Date = Date()) -> [Gasto] {
        dados.gastos.filter { Calendar.current.isDate($0.data, equalTo: agora, toGranularity: mes ? .month : .day) }.sorted { $0.data > $1.data }
    }
}

enum Avisos {
    static func marcar(_ t: Tarefa) async -> Bool {
        guard let q = t.quando, q > Date() else { return true }
        let c = UNUserNotificationCenter.current()
        guard (try? await c.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return false }
        let n = UNMutableNotificationContent()
        n.title = t.texto
        n.body = "Pediste-me para te lembrar disto."
        n.sound = .default
        n.interruptionLevel = .active
        let partes = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: q)
        do {
            try await c.add(UNNotificationRequest(identifier: t.id.uuidString, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: partes, repeats: false)))
            return true
        } catch { return false }
    }
    static func tirar(_ id: UUID) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        c.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }
}

extension Double {
    var euros: String { formatted(.currency(code: "EUR").locale(Locale(identifier: "pt_PT"))) }
}
extension Date {
    /// "hoje às 18:00", "amanhã às 09:30", "sexta-feira, 1 de janeiro, às 15:45"
    var dito: String {
        let pt = Locale(identifier: "pt_PT"), h = formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(pt))
        if Calendar.current.isDateInToday(self) { return "hoje às \(h)" }
        if Calendar.current.isDateInTomorrow(self) { return "amanhã às \(h)" }
        return "\(formatted(.dateTime.weekday(.wide).day().month(.wide).locale(pt))), às \(h)"
    }
}
