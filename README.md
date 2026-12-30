# ⚡ Kick Miner — Native Nim Engine (ARC/ORC)

Autonomous channel points miner and stream watcher for **Kick.com** rewritten in native **Nim 2.2** with zero-overhead memory management (`--mm:orc`), asynchronous streaming telemetry, and complete parity with Go and Rust implementations.

---

## 🚀 Características & Paridade 100%

- **Auto-Farm de Channel Points**: Monitoramento assíncrono de canais ao vivo, contagem de watch time e pontos via API Kick v2.
- **Humanized LLM Chatter**: Suporte a interação orgânica em chatrooms com intervalos configuráveis e mensagens geradas por IA.
- **Gamification Daily Claims**: Resgate periódico de missões e desafios diários no Kick.
- **Dashboard Web & Prometheus Metrics (Porta 3009)**: Telemetria em tempo real em `/api/status`, métricas Prometheus em `/metrics`, e interface HTML em `/`.
- **Baixo Consumo de Recursos**: < 10 MB de RAM utilizando o modelo determinístico ARC/ORC do Nim.

---

## 🛠️ Compilação Cruzada (Cross-Compilation via Zig)

```bash
nim c --os:linux --cpu:amd64 --gcc.exe:zigcc-linux-gnu.bat --gcc.linkerexe:zigcc-linux-gnu.bat -d:ssl -d:release -o:kick-miner-linux-nim main.nim
```

---

## ⚙️ Configuração

Copie o arquivo `config.example.json` para `config.json` e configure seu bearer token e streamers:

```bash
cp config.example.json config.json
```

## Mini IA especialista neste programa

Este programa tem uma mini IA dentro dele (`mini_ia.nim`), especialista somente nele: nao conversa, nao sabe do mundo e nao muda nenhuma regra do programa. Ela le medidas internas e ajusta o intervalo de checagem dos canais (a partir do valor configurado), dentro do limite 30..300 segundos (padrao 45 sem dados, comportamento atual preservado). Pesos ternarios -1/0/+1 (1,58 bit, empacotados 5 por byte), inferencia por soma/subtracao e aprendizado com o resultado do ajuste (`registrarResultado`). Teste: `nim c --mm:orc -d:release -r testar_mini_ia.nim`.

**Log da mini IA:** cada aprendizado anexa uma linha legível em
`mini_ia.log` (caminho parametrizável em `novaMiniIa*(caminhoLog)`):
`ts=<epoch> entradas=<csv> ajuste=<saida> resultado=bom|ruim pesos=<hex ternário>`.
Ao abrir, a mini IA relê o log e retoma os pesos da última linha
válida, sem perder o que coletou; apagar o arquivo zera o aprendizado.
**Aprendizado ligado no loop:** a cada ciclo de checagem de canais, o resultado real (bom = checagens ok sem erro, ruim = qualquer erro de API, 404 fora da conta) alimenta `registrarResultado` com as medidas do ciclo anterior (erros, latência média monotônica por checagem, canais ao vivo, checagens ok), gravando no `mini_ia.log` em produção.
