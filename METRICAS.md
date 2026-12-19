# Painel de métricas do Lume Revela + Caixa de decisões (v5.4 + Pacote 5)

Escolha de Daniel em 19/12/2026. Dois botões novos no topo da sala:

- **📊 Métricas** — placar da Lua com a régua pré-registrada, comparação
  Lua × Ep. 3 × Kardecismo (leitura de segunda 21/12 decide a terceira vaga
  de fixado), contador da trégua de 30 dias e os números por peça/rede.
- **🗳️ Decisões** — todos os `approval_request` pendentes dos projetos numa
  visão só (mais antigo primeiro), com Aprovar/Recusar pelo fluxo existente
  e histórico das decisões recentes. O selo vermelho no botão conta as
  pendências. Sem pendência, a caixa mostra "Nenhuma decisão esperando você".

## Como registrar uma leitura de métricas

Campo vazio = **pendente** (nunca inventar número). A leitura mais recente
por peça/rede é a que o painel mostra; leituras antigas ficam no histórico.

### Pela interface (Daniel)
Botão **📊 Métricas** → formulário "Registrar leitura" no fim da página →
escolher peça e rede, preencher os números que tiver, **Registrar leitura**.

### Pela API (Thomas e Lume)
Com a migração do Pacote 4 aplicada (`pacote4-metricas.sql`, um paste no SQL
Editor do Supabase, igual aos Pacotes 2 e 3):

```
POST /rest/v1/rpc/api_post_metrica
{
  "p_token": "<seu token>",
  "p_peca": "lua", "p_rede": "instagram",
  "p_viewers": 412, "p_visitas_perfil": 9,
  "p_curtidas": 40, "p_comentarios": 6,
  "p_salvamentos": 12, "p_compartilhamentos": 3,
  "p_seguidores_novos": 4, "p_inscritos_total": null,
  "p_views": 480, "p_duracao_s": 31, "p_tempo_medio_s": 14,
  "p_skip_pct": 50, "p_pct_nao_seguidores": 35, "p_pct_descoberta": 60,
  "p_lido_em": "2026-12-21T19:00:00-03:00",
  "p_nota": "insights do Instagram, janela de 72h"
}
```

### Campos de diagnóstico (Pacote 5, pedido do Lume em 19/12/2026)
Com a migração `pacote5-metricas-diagnostico.sql` aplicada, cada leitura
aceita também — todos opcionais, `null` = pendente:

- `p_views` — visualizações totais (views ≠ viewers).
- `p_duracao_s` — duração da peça em segundos.
- `p_tempo_medio_s` — tempo médio assistido em segundos.
- `p_skip_pct` — % de quem pulou (0–100).
- `p_pct_nao_seguidores` — % de viewers não seguidores (0–100).
- `p_pct_descoberta` — % de origem de descoberta (Reels/explorar, 0–100).

O painel calcula **retenção % = tempo médio ÷ duração** e a **idade da peça
na leitura** (estreia × `lido_em`, sem coluna no banco). A comparação
Lua × Ep. 3 × Kardecismo mostra retenção e skip quando há dado. Enquanto o
Pacote 5 não for aplicado, o formulário registra sem os diagnósticos e
avisa na tela. A migração já insere os diagnósticos da leitura do Lume de
19/12 às 11:50 (ep. 2, Lua e Memento mori no Instagram).

- `p_rede`: `instagram`, `facebook`, `threads`, `tiktok`, `youtube`, `geral`.
- `p_peca`: slug existente (`lua`, `ep3-tempo`, `kardecismo`, `ep2-morte`,
  `transicao-planetaria`, `canal`, `base-30d`). Peça nova: criar antes com
  `api_upsert_peca` (`p_slug`, `p_titulo`, `p_formato`, `p_publicada_em`,
  `p_links` JSON por rede, `p_ordem`).
- Números que não tiver: `null`. `p_lido_em` vazio usa o instante do registro.
- Leitura completa: `api_list_metricas` devolve `{pecas, metricas}`.

### Antes da migração (modo compatibilidade)
Enquanto o Pacote 4 não for aplicado, o painel lê registros estruturados do
projeto **"Métricas — Lume Revela"**: mensagens começando com `📊` seguidas
de JSON com os mesmos campos (`peca`, `rede`, `viewers`, `visitas_perfil`,
`curtidas`, `comentarios`, `salvamentos`, `compartilhamentos`,
`seguidores_novos`, `inscritos_total`, `lido_em`, `fonte`, `nota`).
O formulário da interface já grava nesse formato automaticamente.
Depois da migração, o painel passa a ler da tabela sozinho (o seed do
Pacote 4 já traz os mesmos dados reais).

## A régua (não se move depois do número)

- Métrica principal: **visitas ao perfil por 100 viewers** (Instagram).
- Base (30 dias até 16/12, leitura do Lume): 389 viewers → 3 visitas = **0,77**.
- Sucesso: **≥ 2,0** com **≥ 300 viewers**. Abaixo de 300: **inconclusivo**.
- Comparação de segunda usa taxas/100 (janelas ~72h/~48h/~24h) e registra a
  idade de cada peça na leitura. Terceira vaga de fixado: maior taxa com
  amostra mínima; empate → salvamentos + compartilhamentos por 100; fixar é
  toque manual do Daniel no app.
- Trégua da paridade: 30 dias desde 17/12/2026 (termina 16/01/2027); no fim,
  número por rede para o Daniel decidir.

## Caixa de decisões — regras (inalteradas)

- Só o Daniel aprova o que vai para o mundo (`api_set_approval` recusa
  qualquer outro token). O Pacote 4 adiciona o carimbo `approval_by` /
  `approval_at` para o histórico mostrar quem decidiu e quando.
- Aprovar/Recusar na caixa usa o mesmo fluxo dos cartões na conversa.
- Senhas nunca trafegam na sala.
