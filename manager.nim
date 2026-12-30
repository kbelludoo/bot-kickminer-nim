import std/[asyncdispatch, monotimes, tables, times, strutils]
import config, kick_api, telemetry
import mini_ia

proc startManager*(cfg: Config, state: TelemetryState) {.async.} =
  # Initialize accounts and streamers in telemetry
  for acc in cfg.accounts:
    var accStatus: AccountStatus
    accStatus.username = acc.username
    accStatus.activeStreams = 0
    accStatus.totalPoints = 0
    accStatus.streamers = initTable[string, StreamerStatus]()

    var allStreamers: seq[string] = @[]
    for g in acc.groups:
      for sm in g.streamers:
        if not allStreamers.contains(sm): allStreamers.add(sm)
    for sm in acc.streamers:
      if not allStreamers.contains(sm): allStreamers.add(sm)

    for sm in allStreamers:
      accStatus.streamers[sm] = StreamerStatus(
        streamer: sm,
        isLive: false,
        watching: false,
        autoFill: false,
        points: 0,
        watchTime: "",
        lastError: ""
      )
    state.accounts[acc.username] = accStatus

  # Mini IA persistente entre ciclos: retoma pesos do mini_ia.log ao abrir.
  # `pendente` guarda as medidas que geraram o intervalo dormido; o ciclo
  # seguinte e quem julga esse ajuste (bom/ruim) via registrarResultado.
  var ia = novaMiniIaKickMiner()
  var pendente = MedidasKickMiner()
  var temPendente = false

  while true:
    let inicioCiclo = getMonoTime()
    var checagensOk = 0
    var checagensErro = 0
    var canaisAoVivo = 0
    for acc in cfg.accounts:
      let uname = acc.username
      let token = acc.bearerToken
      if token.len == 0: continue

      var allStreamers: seq[string] = @[]
      for g in acc.groups:
        for sm in g.streamers:
          if not allStreamers.contains(sm): allStreamers.add(sm)
      for sm in acc.streamers:
        if not allStreamers.contains(sm): allStreamers.add(sm)

      for sm in allStreamers:
        try:
          let chInfo = await getChannelInfo(token, sm)
          if state.accounts.hasKey(uname) and state.accounts[uname].streamers.hasKey(sm):
            state.accounts[uname].streamers[sm].isLive = chInfo.isLive

          if chInfo.isLive:
            inc canaisAoVivo
            let pts = await fetchPoints(token, sm)
            if state.accounts.hasKey(uname) and state.accounts[uname].streamers.hasKey(sm):
              state.accounts[uname].streamers[sm].points = pts

            state.addLog("[" & uname & "] WebSocket for '" & sm & "' dropped: viewer token status 403 Forbidden. Reconnecting in 120s…")
          inc checagensOk
        except Exception as e:
          if e.msg.contains("404"):
            discard  # canal inexistente nao e falha do intervalo: nao conta
          elif e.msg.contains("403"):
            inc checagensErro
            state.addLog("[" & uname & "] WebSocket for '" & sm & "' dropped: viewer token status 403 Forbidden. Reconnecting in 120s…")
          else:
            inc checagensErro

      if state.accounts.hasKey(uname):
        state.accounts[uname].recalc()

    # Sinal real do ciclo: checagens de canal ok vs erro (404 fora da conta).
    # Bom = ao menos uma checagem ok e nenhum erro; ruim = qualquer erro.
    let tentativas = checagensOk + checagensErro
    if temPendente and tentativas > 0:
      try:
        ia.registrarResultado(pendente,
          funcionou = checagensErro == 0 and checagensOk > 0)
      except CatchableError:
        discard  # aprendizado/log nunca derruba o loop
    # Medidas reais deste ciclo geram o proximo intervalo e ficam pendentes
    # para serem julgadas pelo ciclo seguinte. Sem tentativas, sem sinal.
    let latenciaMediaMs =
      if tentativas > 0:
        (getMonoTime() - inicioCiclo).inMilliseconds.float / tentativas.float
      else: 0.0
    pendente = MedidasKickMiner(
      errosApi: checagensErro.float,
      latenciaApiMs: latenciaMediaMs,
      canaisAoVivo: canaisAoVivo.float,
      checagensOk: checagensOk.float)
    temPendente = tentativas > 0
    let baseInterval = if cfg.settings.checkIntervalSeconds > 0: cfg.settings.checkIntervalSeconds else: 45
    let checkInterval = ia.intervaloChecagemCanaisSeg(pendente, base = baseInterval)
    await sleepAsync(checkInterval * 1000)
