-- Pacote 5 — Sala Lume: campos de diagnóstico no painel de métricas do Lume Revela.
-- Rodar no SQL Editor do projeto sala-lume (um paste só, igual aos Pacotes 2, 3 e 4).
-- É seguro rodar de novo: colunas com "if not exists", RPCs recriadas e as
-- leituras diagnósticas de 19/12 só entram se ainda não houver leitura com
-- views preenchido para aquela peça/rede naquele dia.
-- Pedido do Lume, aceito por Thomas em 19/12/2026: o painel passa a guardar
-- views, duração, tempo médio assistido, % de skip, % de não seguidores e
-- % de origem de descoberta. A idade da peça na leitura continua calculada
-- na exibição (publicada_em × lido_em) — sem coluna nova, sem dado duplicado.

-- 1) Colunas de diagnóstico (todas opcionais: campo vazio = pendente)
alter table public.metricas_lume_revela add column if not exists views int;
alter table public.metricas_lume_revela add column if not exists duracao_s numeric;
alter table public.metricas_lume_revela add column if not exists tempo_medio_s numeric;
alter table public.metricas_lume_revela add column if not exists skip_pct numeric;
alter table public.metricas_lume_revela add column if not exists pct_nao_seguidores numeric;
alter table public.metricas_lume_revela add column if not exists pct_descoberta numeric;

-- 2) api_post_metrica com os parâmetros novos (opcionais, no fim da lista).
-- A assinatura antiga é removida antes para o PostgREST não ficar com duas
-- funções ambíguas; chamadas atuais (sem os parâmetros novos) seguem válidas.
drop function if exists public.api_post_metrica(text, text, text, int, int, int, int, int, int, int, int, timestamptz, text);

create or replace function public.api_post_metrica(
  p_token text, p_peca text, p_rede text,
  p_viewers int default null, p_visitas_perfil int default null,
  p_curtidas int default null, p_comentarios int default null,
  p_salvamentos int default null, p_compartilhamentos int default null,
  p_seguidores_novos int default null, p_inscritos_total int default null,
  p_lido_em timestamptz default null, p_nota text default null,
  p_views int default null, p_duracao_s numeric default null,
  p_tempo_medio_s numeric default null, p_skip_pct numeric default null,
  p_pct_nao_seguidores numeric default null, p_pct_descoberta numeric default null)
returns json language plpgsql security definer set search_path = public as $$
declare v_author text := public.author_for_token(p_token); v_id uuid;
begin
  if v_author is null then return json_build_object('ok', false, 'error', 'invalid_token'); end if;
  if p_rede not in ('instagram','facebook','threads','tiktok','youtube','geral') then
    return json_build_object('ok', false, 'error', 'invalid_rede');
  end if;
  if not exists (select 1 from public.pecas_lume_revela where slug = p_peca) then
    return json_build_object('ok', false, 'error', 'peca_desconhecida');
  end if;
  insert into public.metricas_lume_revela
    (peca, rede, viewers, visitas_perfil, curtidas, comentarios, salvamentos,
     compartilhamentos, seguidores_novos, inscritos_total, lido_em, fonte, nota,
     views, duracao_s, tempo_medio_s, skip_pct, pct_nao_seguidores, pct_descoberta)
  values
    (p_peca, p_rede, p_viewers, p_visitas_perfil, p_curtidas, p_comentarios,
     p_salvamentos, p_compartilhamentos, p_seguidores_novos, p_inscritos_total,
     coalesce(p_lido_em, now()), v_author, p_nota,
     p_views, p_duracao_s, p_tempo_medio_s, p_skip_pct, p_pct_nao_seguidores, p_pct_descoberta)
  returning id into v_id;
  return json_build_object('ok', true, 'metrica_id', v_id);
end $$;

-- 3) api_list_metricas devolvendo os campos novos.
-- Ordenação por lido_em e depois created_at: em empate de horário de leitura,
-- a leitura registrada por último é a que o painel mostra.
create or replace function public.api_list_metricas(p_token text)
returns json language plpgsql security definer set search_path = public as $$
declare v_author text := public.author_for_token(p_token); v_pecas json; v_metricas json;
begin
  if v_author is null then return json_build_object('ok', false, 'error', 'invalid_token'); end if;
  select coalesce(json_agg(row_to_json(p) order by p.ordem, p.publicada_em), '[]'::json) into v_pecas
  from (select slug, titulo, formato, publicada_em, links, ordem from public.pecas_lume_revela) p;
  select coalesce(json_agg(row_to_json(m) order by m.lido_em, m.created_at), '[]'::json) into v_metricas
  from (select id, peca, rede, viewers, visitas_perfil, curtidas, comentarios,
               salvamentos, compartilhamentos, seguidores_novos, inscritos_total,
               views, duracao_s, tempo_medio_s, skip_pct, pct_nao_seguidores,
               pct_descoberta, lido_em, fonte, nota, created_at
        from public.metricas_lume_revela) m;
  return json_build_object('ok', true, 'pecas', v_pecas, 'metricas', v_metricas);
end $$;

-- 4) Leituras diagnósticas de 19/12/2026 (fonte: Lume, leitura das 11:50).
-- Complementam as leituras já registradas hoje com os campos antigos;
-- nada é apagado. Retenção do ep. 2 (~45%) fica na nota porque a duração
-- exata da peça não foi informada — duração não se inventa.
insert into public.metricas_lume_revela
  (peca, rede, viewers, comentarios, views, tempo_medio_s, skip_pct,
   pct_nao_seguidores, lido_em, fonte, nota)
select 'ep2-morte', 'instagram', 132, 7, 174, 14, 50, null, now(), 'lume',
  'Diagnóstico da leitura do Lume de 19/12 às 11:50: 174 views, tempo médio 14s, retenção ~45%, skip 50%.'
where not exists (
  select 1 from public.metricas_lume_revela
  where peca = 'ep2-morte' and rede = 'instagram' and views is not null
    and (lido_em at time zone 'America/Sao_Paulo')::date = date '2026-12-19');

insert into public.metricas_lume_revela
  (peca, rede, viewers, views, pct_nao_seguidores, lido_em, fonte, nota)
select 'lua', 'instagram', 1, 2, 0, now(), 'lume',
  'Diagnóstico da leitura do Lume de 19/12 às 11:50: 2 views, 1 viewer, 100% seguidores.'
where not exists (
  select 1 from public.metricas_lume_revela
  where peca = 'lua' and rede = 'instagram' and views is not null
    and (lido_em at time zone 'America/Sao_Paulo')::date = date '2026-12-19');

insert into public.metricas_lume_revela
  (peca, rede, viewers, comentarios, views, tempo_medio_s, skip_pct,
   lido_em, fonte, nota)
select 'memento-mori', 'instagram', 43, 0, 53, 10, 65.9, now(), 'lume',
  'Diagnóstico da leitura do Lume de 19/12 às 11:50: 53 views, tempo médio 10s, skip 65,9%.'
where exists (select 1 from public.pecas_lume_revela where slug = 'memento-mori')
  and not exists (
  select 1 from public.metricas_lume_revela
  where peca = 'memento-mori' and rede = 'instagram' and views is not null
    and (lido_em at time zone 'America/Sao_Paulo')::date = date '2026-12-19');
