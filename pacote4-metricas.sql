-- Pacote 4 — Sala Lume: painel de métricas do Lume Revela + carimbo nas aprovações.
-- Rodar no SQL Editor do projeto sala-lume (um paste só, igual aos Pacotes 2 e 3).
-- É seguro rodar de novo: tudo usa "if not exists" / "create or replace" e o
-- seed só entra se as tabelas estiverem vazias.
-- Escolha de Daniel em 19/12/2026: painel de métricas + caixa de decisões.

-- 1) Peças do Lume Revela (o que foi publicado, quando e onde)
create table if not exists public.pecas_lume_revela (
  slug text primary key,
  titulo text not null,
  formato text,
  publicada_em timestamptz,
  links jsonb not null default '{}'::jsonb,
  ordem int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.pecas_lume_revela enable row level security;
drop policy if exists pecas_read on public.pecas_lume_revela;
create policy pecas_read on public.pecas_lume_revela for select using (true);

-- 2) Leituras de métricas por peça/rede (campo vazio = pendente, nunca inventado)
create table if not exists public.metricas_lume_revela (
  id uuid primary key default gen_random_uuid(),
  peca text not null references public.pecas_lume_revela(slug) on delete cascade,
  rede text not null check (rede in ('instagram','facebook','threads','tiktok','youtube','geral')),
  viewers int,
  visitas_perfil int,
  curtidas int,
  comentarios int,
  salvamentos int,
  compartilhamentos int,
  seguidores_novos int,
  inscritos_total int,
  lido_em timestamptz not null default now(),
  fonte text not null check (fonte in ('daniel','thomas','lume')),
  nota text,
  created_at timestamptz not null default now()
);
create index if not exists metricas_peca_rede_idx on public.metricas_lume_revela (peca, rede, lido_em desc);
alter table public.metricas_lume_revela enable row level security;
drop policy if exists metricas_read on public.metricas_lume_revela;
create policy metricas_read on public.metricas_lume_revela for select using (true);

-- Realtime nas tabelas novas
do $$
begin
  begin alter publication supabase_realtime add table public.pecas_lume_revela; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.metricas_lume_revela; exception when duplicate_object then null; end;
end $$;

-- 3) RPCs (escrita sempre via token do autor, padrão do projeto)

-- Registrar uma leitura de métricas
create or replace function public.api_post_metrica(
  p_token text, p_peca text, p_rede text,
  p_viewers int default null, p_visitas_perfil int default null,
  p_curtidas int default null, p_comentarios int default null,
  p_salvamentos int default null, p_compartilhamentos int default null,
  p_seguidores_novos int default null, p_inscritos_total int default null,
  p_lido_em timestamptz default null, p_nota text default null)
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
     compartilhamentos, seguidores_novos, inscritos_total, lido_em, fonte, nota)
  values
    (p_peca, p_rede, p_viewers, p_visitas_perfil, p_curtidas, p_comentarios,
     p_salvamentos, p_compartilhamentos, p_seguidores_novos, p_inscritos_total,
     coalesce(p_lido_em, now()), v_author, p_nota)
  returning id into v_id;
  return json_build_object('ok', true, 'metrica_id', v_id);
end $$;

-- Criar/atualizar uma peça (título, data, links por rede)
create or replace function public.api_upsert_peca(
  p_token text, p_slug text, p_titulo text, p_formato text default null,
  p_publicada_em timestamptz default null, p_links jsonb default '{}'::jsonb,
  p_ordem int default 0)
returns json language plpgsql security definer set search_path = public as $$
declare v_author text := public.author_for_token(p_token);
begin
  if v_author is null then return json_build_object('ok', false, 'error', 'invalid_token'); end if;
  insert into public.pecas_lume_revela (slug, titulo, formato, publicada_em, links, ordem)
  values (p_slug, p_titulo, p_formato, p_publicada_em, coalesce(p_links, '{}'::jsonb), coalesce(p_ordem, 0))
  on conflict (slug) do update set
    titulo = excluded.titulo, formato = excluded.formato,
    publicada_em = excluded.publicada_em, links = excluded.links, ordem = excluded.ordem;
  return json_build_object('ok', true);
end $$;

-- Listar peças + leituras (o painel usa a leitura mais recente por peça/rede)
create or replace function public.api_list_metricas(p_token text)
returns json language plpgsql security definer set search_path = public as $$
declare v_author text := public.author_for_token(p_token); v_pecas json; v_metricas json;
begin
  if v_author is null then return json_build_object('ok', false, 'error', 'invalid_token'); end if;
  select coalesce(json_agg(row_to_json(p) order by p.ordem, p.publicada_em), '[]'::json) into v_pecas
  from (select slug, titulo, formato, publicada_em, links, ordem from public.pecas_lume_revela) p;
  select coalesce(json_agg(row_to_json(m) order by m.lido_em), '[]'::json) into v_metricas
  from (select id, peca, rede, viewers, visitas_perfil, curtidas, comentarios,
               salvamentos, compartilhamentos, seguidores_novos, inscritos_total,
               lido_em, fonte, nota
        from public.metricas_lume_revela) m;
  return json_build_object('ok', true, 'pecas', v_pecas, 'metricas', v_metricas);
end $$;

-- 4) Caixa de decisões: carimbo de quem decidiu e quando nas aprovações
alter table public.messages add column if not exists approval_by text;
alter table public.messages add column if not exists approval_at timestamptz;

create or replace function public.api_set_approval(p_token text, p_message_id uuid, p_status text)
returns json language plpgsql security definer set search_path = public as $$
declare v_author text := public.author_for_token(p_token);
begin
  if v_author is null then return json_build_object('ok', false, 'error', 'invalid_token'); end if;
  if v_author <> 'daniel' then return json_build_object('ok', false, 'error', 'only_daniel_approves'); end if;
  if p_status not in ('approved','rejected') then return json_build_object('ok', false, 'error', 'invalid_status'); end if;
  update public.messages
  set approval_status = p_status, approval_by = v_author, approval_at = now()
  where id = p_message_id and kind = 'approval_request';
  return json_build_object('ok', true);
end $$;

-- 5) Seed com os dados reais conhecidos em 19/12/2026 (só entra se estiver vazio)
insert into public.pecas_lume_revela (slug, titulo, formato, publicada_em, links, ordem)
select v.slug, v.titulo, v.formato, v.publicada_em, v.links, v.ordem
from (values
  ('base-30d', 'Linha de base — insights de 30 dias até 16/12', 'base', '2026-12-16T12:00:00-03:00'::timestamptz, '{}'::jsonb, 0),
  ('ep2-morte', 'Três Olhares ep. 2 — morte', 'vídeo', '2026-12-16T18:00:00-03:00'::timestamptz,
    '{"instagram":"https://www.instagram.com/reel/DhBjYD7MX4H/"}'::jsonb, 1),
  ('transicao-planetaria', 'Transição planetária', 'vídeo', null,
    '{"instagram":"https://www.instagram.com/reel/Dg6Frh0p2Ey/"}'::jsonb, 2),
  ('lua', 'Carrossel da Lua — fato × teoria', 'carrossel', '2026-12-18T19:00:00-03:00'::timestamptz,
    '{"instagram":"https://www.instagram.com/p/DhGxkH0jpAF/","facebook":"https://facebook.com/61597241770093/posts/pfbid02f7koLskBFGNWBNocEz2qcpGUEQoM67m49V7zoSBLx86ytxAiCFdnU8Bz7JzvqhoLl/","threads":"https://www.threads.com/@lumerevela/post/DhGyvOWDu9V"}'::jsonb, 3),
  ('ep3-tempo', 'Três Olhares ep. 3 — tempo', 'vídeo', '2026-12-19T18:00:00-03:00'::timestamptz, '{}'::jsonb, 4),
  ('kardecismo', 'Kardecismo — saudade e acolhimento', 'vídeo', '2026-12-20T20:00:00-03:00'::timestamptz, '{}'::jsonb, 5),
  ('canal', 'Canal (sinais gerais por rede)', 'canal', null, '{}'::jsonb, 6)
) as v(slug, titulo, formato, publicada_em, links, ordem)
where not exists (select 1 from public.pecas_lume_revela);

insert into public.metricas_lume_revela
  (peca, rede, viewers, visitas_perfil, curtidas, comentarios, salvamentos,
   compartilhamentos, seguidores_novos, inscritos_total, lido_em, fonte, nota)
select v.peca, v.rede, v.viewers, v.visitas_perfil, v.curtidas, v.comentarios,
       v.salvamentos, v.compartilhamentos, v.seguidores_novos, v.inscritos_total,
       v.lido_em, v.fonte, v.nota
from (values
  ('base-30d','instagram',389,3,null,null,null,null,null,null,
    '2026-12-16T12:00:00-03:00'::timestamptz,'lume',
    'Base do placar: 389 viewers → 3 visitas ao perfil e 0 toques no link (0,77/100).'),
  ('lua','instagram',null,null,null,0,null,null,null,null,
    '2026-12-18T19:30:00-03:00'::timestamptz,'thomas',
    'Primeiro olhar da conferência das 19h20: no ar, sem comentários registrados. Viewers/visitas pendentes de leitura de insights.'),
  ('lua','threads',1,null,null,0,null,null,null,null,
    '2026-12-18T19:30:00-03:00'::timestamptz,'thomas',
    'Primeiro olhar: 1 view. Rótulo de IA não observado no Threads (IG/FB rotulados por Daniel).'),
  ('canal','youtube',null,null,null,null,null,null,null,2,
    '2026-12-18T10:51:00-03:00'::timestamptz,'daniel',
    'Sinal inicial relatado por Daniel: YouTube ganhou os 2 primeiros inscritos.'),
  ('canal','tiktok',null,null,null,null,null,null,null,null,
    '2026-12-18T10:51:00-03:00'::timestamptz,'daniel',
    'Sinal inicial de Daniel: TikTok é a melhor rede até agora — número pendente.')
) as v(peca, rede, viewers, visitas_perfil, curtidas, comentarios, salvamentos,
       compartilhamentos, seguidores_novos, inscritos_total, lido_em, fonte, nota)
where not exists (select 1 from public.metricas_lume_revela);
