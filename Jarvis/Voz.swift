import AVFoundation
import Observation
import Speech

/// Ouvir e falar.
@MainActor @Observable
final class Voz: NSObject, AVSpeechSynthesizerDelegate {
    enum Estado { case parado, aOuvir, aFalar }
    static let unica = Voz()

    var estado = Estado.parado
    var ouvido = ""
    var nivel: Float = 0
    var erro: String?
    var calado = UserDefaults.standard.bool(forKey: "calado") { didSet { UserDefaults.standard.set(calado, forKey: "calado"); if calado { calar() } } }
    var escolhida = UserDefaults.standard.string(forKey: "voz") { didSet { UserDefaults.standard.set(escolhida, forKey: "voz") } }

    private let motor = AVAudioEngine()
    private let boca = AVSpeechSynthesizer()
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarefa: SFSpeechRecognitionTask?
    private var silencio: Task<Void, Never>?
    private var acabou: ((String) -> Void)?

    private override init() { super.init(); boca.delegate = self }

    // MARK: ouvir

    func ouvir(_ fim: @escaping (String) -> Void) async {
        guard estado != .aOuvir else { return }
        calar(); erro = nil; ouvido = ""
        let fala = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard fala == .authorized, await AVAudioApplication.requestRecordPermission() else {
            erro = "Preciso do microfone e do reconhecimento de voz. Liga-os em Definições, na página do Jarvis."
            return
        }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "pt-PT")), r.isAvailable else {
            erro = "O reconhecimento de voz em português não está disponível agora."
            return
        }
        let p = SFSpeechAudioBufferRecognitionRequest()
        p.shouldReportPartialResults = true
        p.addsPunctuation = true
        // no próprio iPhone sempre que ele deixa: mais privado e funciona sem internet
        p.requiresOnDeviceRecognition = r.supportsOnDeviceRecognition
        p.contextualStrings = ["Jarvis", "lembra-me", "gastei", "toma nota", "Roblox"]
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
            try s.setActive(true, options: .notifyOthersOnDeactivation)
            let entrada = motor.inputNode, formato = entrada.outputFormat(forBus: 0)
            guard formato.sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
            entrada.removeTap(onBus: 0)
            entrada.installTap(onBus: 0, bufferSize: 1024, format: formato, block: Self.torneira(p) { [weak self] n in
                Task { @MainActor in guard let self else { return }; self.nivel += (n - self.nivel) * 0.4 }
            })
            motor.prepare(); try motor.start()
        } catch { limpar(); erro = "Não consegui ligar o microfone. Fecha outras apps que o estejam a usar."; return }

        pedido = p; acabou = fim; estado = .aOuvir
        tarefa = r.recognitionTask(with: p) { [weak self] res, e in
            let texto = res?.bestTranscription.formattedString, final = res?.isFinal ?? false, falhou = e != nil
            Task { @MainActor in
                guard let self, self.estado == .aOuvir, self.pedido === p else { return }
                if let texto, !texto.isEmpty { self.ouvido = texto; self.esperar(1.5) }
                if final || falhou { self.parar() }
            }
        }
        esperar(7)
    }

    // fora do MainActor, porque o som chega noutra linha de execução
    nonisolated private static func torneira(_ p: SFSpeechAudioBufferRecognitionRequest, _ nivel: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { b, _ in
            p.append(b)
            guard let c = b.floatChannelData?[0], b.frameLength > 0 else { return }
            var s: Float = 0
            for i in 0..<Int(b.frameLength) { s += c[i] * c[i] }
            nivel(min(1, (s / Float(b.frameLength)).squareRoot() * 9))
        }
    }

    /// Acaba sozinho quando te calas.
    private func esperar(_ s: Double) {
        silencio?.cancel()
        silencio = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { parar() } }
    }

    func parar() {
        guard estado == .aOuvir else { return }
        let texto = ouvido.trimmingCharacters(in: .whitespacesAndNewlines), f = acabou
        limpar(); estado = .parado
        if !texto.isEmpty { f?(texto) }
    }
    func cancelar() { guard estado == .aOuvir else { return }; limpar(); ouvido = ""; estado = .parado }

    private func limpar() {
        silencio?.cancel(); silencio = nil
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        pedido?.endAudio(); tarefa?.cancel(); pedido = nil; tarefa = nil; acabou = nil; nivel = 0
    }

    // MARK: falar

    /// As vozes portuguesas instaladas, da melhor para a pior.
    static var vozes: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("pt") }
            .sorted { pontos($0) > pontos($1) }
    }
    /// Primeiro as naturais, depois as masculinas, depois as de Portugal.
    private static func pontos(_ v: AVSpeechSynthesisVoice) -> Int {
        (v.quality == .default ? 0 : 100) + (v.gender == .male ? 50 : 0) + (v.language == "pt-PT" ? 20 : 0) + v.quality.rawValue
    }
    static var temVozBoa: Bool { vozes.contains { $0.quality != .default && $0.gender == .male } }

    func dizer(_ texto: String) {
        guard !calado, !texto.isEmpty else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? s.setActive(true)
        let u = AVSpeechUtterance(string: texto)
        u.voice = escolhida.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? Self.vozes.first
        // um pouco mais grave e pausado: calmo, sem pressa
        u.pitchMultiplier = 0.9
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.97
        estado = .aFalar
        boca.speak(u)
    }
    func calar() { if boca.isSpeaking { boca.stopSpeaking(at: .immediate) }; if estado == .aFalar { estado = .parado } }

    private func fim() {
        guard estado == .aFalar, !boca.isSpeaking else { return }
        estado = .parado
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.fim() } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { Task { @MainActor in self.fim() } }
}
