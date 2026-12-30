## Teste da mini IA do bot-kickminer-nim: empacotamento ternario,
## limite do ajuste e aprendizado mudando a saida.
import std/[os, strutils]
import std/unittest
import mini_ia

suite "mini IA bot-kickminer-nim":
  test "empacotamento ternario 5 por byte sem erro":
    var pesos: seq[int]
    for i in 0 ..< 20: pesos.add((i mod 3) - 1)
    let bytes = empacotarTernario(pesos)
    check bytes.len == 4
    check desempacotarTernario(bytes, 20) == pesos

  test "sem dados devolve a base e extremo respeita o limite":
    let ia = novaMiniIaKickMiner()
    check ia.intervaloChecagemCanaisSeg(MedidasKickMiner()) == AjusteBase
    var m = MedidasKickMiner()
    m.errosApi = 1000.0
    let ajuste = ia.intervaloChecagemCanaisSeg(m)
    check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo

  test "aprendizado muda a saida":
    var ia = novaMiniIaKickMiner()
    var m = MedidasKickMiner()
    m.errosApi = 5.0
    let antes = ia.intervaloChecagemCanaisSeg(m)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    let depois = ia.intervaloChecagemCanaisSeg(m)
    echo "  ajuste antes=", antes, " depois de aprender=", depois,
         " pesos=", ia.pesos, " empacotados=", ia.pesosEmpacotados().len, " byte(s)"
    check depois != antes

suite "log persistente mini IA bot-kickminer-nim":
  test "aprender grava log legivel e nova instancia retoma":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-kickminer-nim.log"
    removeFile(caminho)
    var m = MedidasKickMiner()
    m.latenciaApiMs = 1000.0
    var ia = novaMiniIaKickMiner(caminho)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    check fileExists(caminho)
    let conteudo = readFile(caminho)
    check "ts=" in conteudo
    check "entradas=" in conteudo
    check "ajuste=" in conteudo
    check "resultado=ruim" in conteudo
    check "pesos=" in conteudo
    var ia2 = novaMiniIaKickMiner(caminho)
    check ia2.pesos == ia.pesos
    check ia2.intervaloChecagemCanaisSeg(m) == ia.intervaloChecagemCanaisSeg(m)
    echo "  log: ", conteudo.splitLines()[^2]
    removeFile(caminho)

  test "log ausente ou corrompido nao quebra":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-kickminer-nim.log"
    removeFile(caminho)
    check novaMiniIaKickMiner(caminho).pesos == novaMiniIaKickMiner("").pesos
    writeFile(caminho, "lixo sem pesos\npesos=zz\npesos=\n")
    check novaMiniIaKickMiner(caminho).pesos == novaMiniIaKickMiner("").pesos
    removeFile(caminho)

suite "loop principal alimenta aprendizado bot-kickminer-nim":
  test "ciclos de checagem ok/erro gravam log e retomam pesos":
    # Replica o padrao do manager.nim: medidas do ciclo geram o intervalo
    # e ficam pendentes; o ciclo seguinte julga bom (sem erro) ou ruim.
    let caminho = getTempDir() / "mini_ia_loop_teste_bot-kickminer-nim.log"
    removeFile(caminho)
    var ia = novaMiniIaKickMiner(caminho)
    var pendente = MedidasKickMiner()
    var temPendente = false
    var registros = 0
    let ciclos = [(3, 0, 2, 400.0), (2, 1, 1, 900.0),
                  (0, 3, 0, 1800.0), (4, 0, 3, 300.0)]
    for _ in 1 .. 10:
      for (ok, erro, aoVivo, latencia) in ciclos:
        if temPendente:
          ia.registrarResultado(pendente,
            funcionou = erro == 0 and ok > 0)
          inc registros
        pendente = MedidasKickMiner(errosApi: erro.float,
          latenciaApiMs: latencia, canaisAoVivo: aoVivo.float,
          checagensOk: ok.float)
        temPendente = true
        let ajuste = ia.intervaloChecagemCanaisSeg(pendente, base = 45)
        check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo
    check registros == 39
    let conteudo = readFile(caminho)
    check conteudo.count("resultado=bom") == 19
    check conteudo.count("resultado=ruim") == 20
    check "entradas=0.000,0.000,0.000,0.000" notin conteudo
    var ia2 = novaMiniIaKickMiner(caminho)
    check ia2.pesos == ia.pesos
    check ia2.intervaloChecagemCanaisSeg(pendente, base = 45) ==
          ia.intervaloChecagemCanaisSeg(pendente, base = 45)
    echo "  loop: registros=", registros, " bom=19 ruim=20 pesos=", ia.pesos,
         " ajuste=", ia.intervaloChecagemCanaisSeg(pendente, base = 45)
    removeFile(caminho)

  test "falha de log nao derruba registrarResultado":
    var ia = novaMiniIaKickMiner(
      getTempDir() / "mini_ia_pasta_inexistente_xyz" / "mini_ia.log")
    var m = MedidasKickMiner()
    m.errosApi = 2.0
    ia.registrarResultado(m, funcionou = false)  # nao pode levantar
    let ajuste = ia.intervaloChecagemCanaisSeg(m)
    check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo
