import AVFoundation
import SwiftUI

enum Cor {
    static let fundo = Color(red: 0.043, green: 0.063, blue: 0.125), cartao = Color(red: 0.09, green: 0.12, blue: 0.21)
    static let brasa = Color(red: 1, green: 0.54, blue: 0.24), luz = Color(red: 1, green: 0.85, blue: 0.66)
}

struct Janela: View {
    @State private var aba = 0
    var body: some View {
        TabView(selection: $aba) {
            Tab("Falar", systemImage: "waveform", value: 0) { Conversa() }
            Tab("Dia", systemImage: "checklist", value: 1) { Dia() }
            Tab("Gastos", systemImage: "eurosign.circle", value: 2) { Gastos() }
            Tab("Notas", systemImage: "note.text", value: 3) { Notas() }
        }
        .tint(Cor.brasa)
        .preferredColorScheme(.dark)
        .onChange(of: Chamada.unica.ouvir) { _, v in if v { aba = 0 } }
        #if DEBUG
        .task {   // só no simulador: abre um separador e faz pedidos escritos no arranque
            let u = UserDefaults.standard
            aba = u.integer(forKey: "aba")
            for f in (u.string(forKey: "frases") ?? "").split(separator: "|") { _ = await Cerebro.unico.responder(String(f)) }
        }
        #endif
    }
}

// MARK: falar

struct Conversa: View {
    @State private var texto = ""
    @State private var definicoes = false
    @FocusState private var aEscrever: Bool
    private let voz = Voz.unica, cerebro = Cerebro.unico, memoria = Memoria.unica

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Button(action: tocar) { Esfera(estado: voz.estado, aPensar: cerebro.aPensar, nivel: voz.nivel) }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity).frame(height: aEscrever ? 110 : 270)
                    .accessibilityLabel(voz.estado == .aOuvir ? "Parar de ouvir" : "Falar com o Jarvis")
                Text(legenda).font(.headline).foregroundStyle(voz.erro == nil ? Cor.luz : .red)
                    .multilineTextAlignment(.center).padding(.horizontal, 24).frame(minHeight: 48)
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(memoria.dados.falas.suffix(60)) { Balao(fala: $0) }
                    }.padding(16)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                HStack(spacing: 10) {
                    TextField("Escreve ao Jarvis", text: $texto, axis: .vertical).lineLimit(1...4).focused($aEscrever)
                        .submitLabel(.send).padding(.horizontal, 16).padding(.vertical, 11)
                        .background(Cor.cartao, in: .rect(cornerRadius: 22))
                        .onChange(of: texto) { _, v in if v.hasSuffix("\n") { enviar() } }
                    Button("Enviar", systemImage: "arrow.up.circle.fill", action: enviar).labelStyle(.iconOnly).font(.system(size: 34))
                        .disabled(texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || cerebro.aPensar)
                }.padding(.horizontal, 16).padding(.bottom, 10)
            }
            .background(Cor.fundo.ignoresSafeArea())
            .animation(.snappy, value: aEscrever)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(voz.calado ? "Ligar a voz" : "Desligar a voz", systemImage: voz.calado ? "speaker.slash" : "speaker.wave.2") { voz.calado.toggle() }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Definições", systemImage: "gearshape") { definicoes = true } }
            }
            .sheet(isPresented: $definicoes) { Definicoes() }
            .onAppear(perform: chamado)
            .onChange(of: Chamada.unica.ouvir) { _, _ in chamado() }
        }
    }

    private var legenda: String {
        if let e = voz.erro { return e }
        if voz.estado == .aOuvir { return voz.ouvido.isEmpty ? "Estou a ouvir, senhor" : voz.ouvido }
        if cerebro.aPensar { return "A pensar" }
        if memoria.dados.falas.isEmpty { return "Toque e diga: \"lembra-me às seis de ligar à Ana\"" }
        return voz.estado == .aFalar ? "Toque para me calar" : "Toque para falar"
    }
    private func chamado() { if Chamada.unica.ouvir { Chamada.unica.ouvir = false; if voz.estado != .aOuvir { Task { await voz.ouvir(perguntar) } } } }
    private func tocar() {
        aEscrever = false
        switch voz.estado {
        case .aOuvir: voz.parar()
        case .aFalar: voz.calar()
        case .parado: if !cerebro.aPensar { Task { await voz.ouvir(perguntar) } }
        }
    }
    private func enviar() {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        texto = ""
        guard !t.isEmpty, !cerebro.aPensar else { return }
        voz.calar()
        Task { _ = await cerebro.responder(t) }   // quem escreve não quer ouvir a resposta em voz alta
    }
    private func perguntar(_ t: String) { Task { voz.dizer(await cerebro.responder(t)) } }
}

struct Balao: View {
    let fala: Fala
    var body: some View {
        Text(fala.texto).textSelection(.enabled).padding(.horizontal, 15).padding(.vertical, 10)
            .foregroundStyle(fala.minha ? Color.black : .white)
            .background(fala.minha ? Cor.luz : Cor.cartao, in: .rect(cornerRadius: 19))
            .frame(maxWidth: .infinity, alignment: fala.minha ? .trailing : .leading)
            .padding(fala.minha ? .leading : .trailing, 44)
    }
}

/// Três anéis de brasa que respiram, ouvem e falam.
struct Esfera: View {
    let estado: Voz.Estado, aPensar: Bool, nivel: Float
    @Environment(\.accessibilityReduceMotion) private var quieto
    private struct Anel { let escala: Double, cor: Color, linha: Double }
    private let aneis = [Anel(escala: 1, cor: Cor.brasa, linha: 2.5), Anel(escala: 0.8, cor: Cor.luz, linha: 4), Anel(escala: 0.56, cor: .white, linha: 6)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: quieto)) { t in
            Canvas { c, tam in desenhar(&c, tam, t.date.timeIntervalSinceReferenceDate) }
        }.contentShape(.circle)
    }
    private func forca(_ s: Double) -> Double {
        if estado == .aOuvir { return 0.06 + Double(nivel) * 0.3 }
        if estado == .aFalar { return 0.12 + 0.09 * abs(sin(s * 5.3) * sin(s * 3.1)) }
        return aPensar ? 0.09 : 0.035
    }
    private func desenhar(_ c: inout GraphicsContext, _ tam: CGSize, _ s: Double) {
        let r: Double = min(tam.width, tam.height) * 0.36
        let meio = CGPoint(x: tam.width / 2, y: tam.height / 2)
        let f = forca(s), descansa = estado == .parado && !aPensar
        let passo: Double = aPensar ? 3.2 : (descansa ? 0.5 : 1.5)
        let halo: Double = r * (1.3 + f)
        let caixa = CGRect(x: meio.x - halo, y: meio.y - halo, width: halo * 2, height: halo * 2)
        let cores = Gradient(colors: [Cor.brasa.opacity(descansa ? 0.38 : 0.62), .clear])
        c.fill(Path(ellipseIn: caixa), with: .radialGradient(cores, center: meio, startRadius: 0, endRadius: halo))
        for (i, anel) in aneis.enumerated() {
            c.stroke(caminho(i, anel.escala * r, f, s * passo, meio), with: .color(anel.cor), style: StrokeStyle(lineWidth: anel.linha, lineJoin: .round))
        }
    }
    private func caminho(_ i: Int, _ raio: Double, _ f: Double, _ s: Double, _ meio: CGPoint) -> Path {
        var p = Path()
        let k = Double(i), sentido: Double = i == 1 ? -1 : 1
        for a in 0..<180 {
            let g = Double(a) / 180 * 2 * Double.pi
            let onda1 = sin(g * (3 + k) + s * sentido + k)
            let onda2 = sin(g * 5 - s * 1.4)
            let q = raio * (1 + f * onda1 + f * 0.5 * onda2)
            let ponto = CGPoint(x: meio.x + q * cos(g), y: meio.y + q * sin(g))
            if a == 0 { p.move(to: ponto) } else { p.addLine(to: ponto) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: dia, gastos e notas

struct Dia: View {
    private let m = Memoria.unica
    @State private var nova = ""
    var body: some View {
        NavigationStack {
            List {
                Section { TextField("Nova tarefa, ou \"ligar à Ana amanhã às 10\"", text: $nova).submitLabel(.done).onSubmit(juntar) }
                let a = m.porFazer
                if a.isEmpty { Text("Nada por fazer.").foregroundStyle(.secondary) }
                Section("Por fazer") { ForEach(a) { Linha(t: $0) }.onDelete { i in i.map { a[$0] }.forEach(m.apagar) } }
                let f = Array(m.feitas.suffix(20).reversed())
                if !f.isEmpty { Section("Feitas") { ForEach(f) { Linha(t: $0) }.onDelete { i in i.map { f[$0] }.forEach(m.apagar) } } }
            }.scrollContentBackground(.hidden).background(Cor.fundo).navigationTitle("Dia")
        }
    }
    private func juntar() {
        let t = nova.trimmingCharacters(in: .whitespaces); nova = ""
        guard !t.isEmpty else { return }
        Task { if let q = Quando.ler(t), !q.resto.isEmpty { await m.juntar(Pedido.maiuscula(q.resto), quando: q.data) } else { await m.juntar(Pedido.maiuscula(t)) } }
    }
    struct Linha: View {
        let t: Tarefa
        var body: some View {
            Button { Memoria.unica.marcar(t, feita: !t.feita) } label: {
                HStack(spacing: 12) {
                    Image(systemName: t.feita ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(Cor.brasa)
                    VStack(alignment: .leading) {
                        Text(t.texto).strikethrough(t.feita).foregroundStyle(t.feita ? .secondary : .primary)
                        if let q = t.quando { Text(q.dito).font(.subheadline).foregroundStyle(!t.feita && q < Date() ? Color.red : .secondary) }
                    }
                }
            }.buttonStyle(.plain)
        }
    }
}

struct Gastos: View {
    private let m = Memoria.unica
    @State private var frase = ""
    var body: some View {
        NavigationStack {
            let l = m.gastos(mes: true)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Este mês").foregroundStyle(.secondary)
                        Text(m.total(mes: true).euros).font(.system(size: 44, weight: .bold, design: .rounded)).contentTransition(.numericText())
                        Text("Hoje: \(m.total(mes: false).euros)").foregroundStyle(.secondary)
                    }.padding(.vertical, 6)
                    TextField("4,50 euros café", text: $frase).submitLabel(.done).onSubmit(juntar)
                }
                Section { ForEach(l) { g in
                    HStack { VStack(alignment: .leading) { Text(g.em); Text(g.data, format: .dateTime.day().month().locale(Locale(identifier: "pt_PT"))).font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Text(g.valor.euros).monospacedDigit() }
                }.onDelete { i in let ids = i.map { l[$0].id }; m.dados.gastos.removeAll { ids.contains($0.id) } } }
            }.scrollContentBackground(.hidden).background(Cor.fundo).navigationTitle("Gastos")
        }
    }
    private func juntar() {
        if case .gasto(let v, let em) = Pedido.ler("gastei " + frase) { m.dados.gastos.append(Gasto(valor: v, em: em)); frase = "" }
    }
}

struct Notas: View {
    private let m = Memoria.unica
    @State private var procura = ""
    @State private var nova = ""
    var body: some View {
        NavigationStack {
            let l = m.dados.notas.reversed().filter { procura.isEmpty || $0.texto.localizedStandardContains(procura) }
            List {
                Section { TextField("Nova nota", text: $nova, axis: .vertical); if !nova.isEmpty { Button("Guardar nota") { m.dados.notas.append(Nota(texto: nova)); nova = "" } } }
                Section { ForEach(l) { n in
                    VStack(alignment: .leading, spacing: 4) { Text(n.texto).textSelection(.enabled); Text(n.data.dito).font(.subheadline).foregroundStyle(.secondary) }
                }.onDelete { i in let ids = i.map { l[$0].id }; m.dados.notas.removeAll { ids.contains($0.id) } } }
            }.scrollContentBackground(.hidden).background(Cor.fundo).navigationTitle("Notas").searchable(text: $procura, prompt: "Procurar nas notas")
        }
    }
}

struct Definicoes: View {
    @Environment(\.dismiss) private var fechar
    @State private var apagar = false
    @State private var voz = Voz.unica
    var body: some View {
        NavigationStack {
            Form {
                Section("Inteligência") {
                    if let f = Cerebro.unico.falta { Label(f, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    else { Label("Pronta, a correr neste iPhone", systemImage: "checkmark.circle").foregroundStyle(.green) }
                }
                Section {
                    Picker("Voz", selection: $voz.escolhida) {
                        Text("A melhor que houver").tag(String?.none)
                        ForEach(Voz.vozes, id: \.identifier) { v in Text(nome(v)).tag(String?.some(v.identifier)) }
                    }
                    Button("Ouvir a voz") { voz.calado = false; voz.dizer("Às suas ordens, senhor. Está tudo a funcionar.") }
                } header: { Text("Voz") } footer: {
                    if !Voz.temVozBoa { Text("Falta a voz masculina natural. No iPhone, abra Settings, Accessibility, Read & Speak, Voices, Portuguese (Portugal), Joaquim, e descarregue a Enhanced ou a Premium.") }
                }
                Section { Button("Apagar a conversa", role: .destructive) { apagar = true } } footer: { Text("As tarefas, os gastos e as notas ficam.") }
            }
            .navigationTitle("Definições").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fechar") { fechar() } } }
            .confirmationDialog("Apagar a conversa toda?", isPresented: $apagar, titleVisibility: .visible) { Button("Apagar", role: .destructive) { Cerebro.unico.esquecerConversa() } }
        }
    }
    private func nome(_ v: AVSpeechSynthesisVoice) -> String { "\(v.name)\(v.language == "pt-PT" ? "" : " (Brasil)")\(v.quality == .default ? ", básica" : "")" }
}
