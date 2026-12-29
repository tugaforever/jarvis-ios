import Foundation

// Terça, 29 de dezembro de 2026, 14:00 em Lisboa
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Lisbon")!
let agora = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14))!
func d(_ mes: Int, _ dia: Int, _ h: Int, _ m: Int = 0) -> Date {
    cal.date(from: DateComponents(year: mes == 12 ? 2026 : 2027, month: mes, day: dia, hour: h, minute: m))!
}
let casos: [(String, Pedido)] = [
    ("Jarvis, lembra-me às 6 de ligar à mãe", .lembrar(texto: "Ligar à mãe", data: d(12, 29, 18))),
    ("lembra-me de ligar ao banco amanhã às 9 e meia", .lembrar(texto: "Ligar ao banco", data: d(12, 30, 9, 30))),
    ("lembra-me daqui a 20 minutos de tirar o bolo", .lembrar(texto: "Tirar o bolo", data: d(12, 29, 14, 20))),
    ("avisa-me daqui a uma hora e meia para sair", .lembrar(texto: "Sair", data: d(12, 29, 15, 30))),
    ("lembra-me sexta às 15:45 do dentista", .lembrar(texto: "Do dentista", data: d(1, 1, 15, 45))),
    ("lembra-me às 9 da noite de publicar o vídeo", .lembrar(texto: "Publicar o vídeo", data: d(12, 29, 21))),
    ("lembra-me às 8 da manhã de tomar o pequeno-almoço", .lembrar(texto: "Tomar o pequeno-almoço", data: d(12, 30, 8))),
    ("acorda-me amanhã às 7", .lembrar(texto: "Acordar", data: d(12, 30, 7))),
    ("lembra-me de comprar pão", .lembrarSemHora(texto: "Comprar pão")),
    ("lembra-me no dia 3 de janeiro às 22h de ver as Quadrântidas", .lembrar(texto: "Ver as Quadrântidas", data: d(1, 3, 22))),
    ("gastei 12 euros no almoço", .gasto(valor: 12, em: "Almoço")),
    ("Paguei 4,50€ pelo café", .gasto(valor: 4.5, em: "Café")),
    ("comprei um rato por 25 euros", .gasto(valor: 25, em: "Um rato")),
    ("gastei 3 euros e 20 em pão", .gasto(valor: 3.2, em: "Pão")),
    ("tenho de acabar a miniatura", .tarefa("Acabar a miniatura")),
    ("adiciona leite à lista", .tarefa("Leite")),
    ("já fiz a miniatura", .feita("A miniatura")),
    ("toma nota: ideia para um vídeo sobre faróis", .nota("Ideia para um vídeo sobre faróis")),
    ("o que tenho hoje?", .dia),
    ("quanto gastei este mês?", .quantoGastei(mes: true)),
    ("quanto é que já gastei hoje?", .quantoGastei(mes: false)),
    ("quanto custa um bilhete para Lisboa?", .conversa("quanto custa um bilhete para Lisboa?")),
    ("explica-me o que é um buraco negro", .conversa("explica-me o que é um buraco negro")),
]
var falhas = 0
for (frase, certo) in casos {
    let r = Pedido.ler(frase, agora: agora, calendario: cal)
    if r != certo { falhas += 1; print("FALHOU: \(frase)\n   esperado \(certo)\n   veio     \(r)") }
}
print("\(casos.count - falhas) de \(casos.count) frases certas")
exit(falhas == 0 ? 0 : 1)
