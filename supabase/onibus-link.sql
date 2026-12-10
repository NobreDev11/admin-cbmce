-- ADMIN CBMCE — Ônibus: link público só para NOVA SOLICITAÇÃO (/onibus-solicitar?t=...).
-- Rodar UMA vez no Supabase do Checklist: Dashboard → SQL Editor → colar tudo → Run.
-- Pode rodar de novo sem problema (não duplica nem apaga dados). Requer o supabase/onibus.sql já aplicado.
--
-- Quem tem o link pode só: (1) registrar uma solicitação como "Pendente" e (2) ver a situação
-- das solicitações que registrou por esse mesmo link. Não lê histórico, cadastros nem nada mais.
-- O administrador/operador gera, troca ou desativa o link no /onibus (Nova solicitação → Link para solicitantes).

-- 1) Links (um token secreto por link; só um ativo é o normal, mas pode haver mais).
CREATE TABLE IF NOT EXISTS public.onibus_links (
  token text PRIMARY KEY DEFAULT replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  ativo boolean NOT NULL DEFAULT true,
  created_by uuid DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.onibus_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.onibus_links FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.onibus_links TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.onibus_links TO service_role;
DROP POLICY IF EXISTS "onibus links select" ON public.onibus_links;
CREATE POLICY "onibus links select" ON public.onibus_links FOR SELECT TO authenticated USING (public.is_onibus());
DROP POLICY IF EXISTS "onibus links insert" ON public.onibus_links;
CREATE POLICY "onibus links insert" ON public.onibus_links FOR INSERT TO authenticated WITH CHECK (public.is_onibus());
DROP POLICY IF EXISTS "onibus links update" ON public.onibus_links;
CREATE POLICY "onibus links update" ON public.onibus_links FOR UPDATE TO authenticated USING (public.is_onibus()) WITH CHECK (public.is_onibus());

-- 2) De qual link veio a solicitação (vazio = registrada no painel).
ALTER TABLE public.onibus_solicitacoes ADD COLUMN IF NOT EXISTS origem_link text;
CREATE INDEX IF NOT EXISTS onibus_solicitacoes_origem_idx ON public.onibus_solicitacoes (origem_link);

-- 3) Registrar pelo link. Sempre entra como "Pendente", sem viatura nem condutor.
CREATE OR REPLACE FUNCTION public.onibus_solicitar_link(p_token text, p_dados jsonb)
RETURNS TABLE (id uuid, numero text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  d jsonb := coalesce(p_dados, '{}'::jsonb);
  v_datas date[];
  v_pax jsonb;
  v_q text := to_char(now() AT TIME ZONE 'America/Fortaleza', 'DD/MM/YYYY, HH24:MI:SS');
  r record;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.onibus_links l WHERE l.token = p_token AND l.ativo) THEN
    RAISE EXCEPTION 'link_invalido';
  END IF;
  -- Freio contra abuso: no máximo 40 solicitações por link em 1 hora.
  IF (SELECT count(*) FROM public.onibus_solicitacoes s
       WHERE s.origem_link = p_token AND s.created_at > now() - interval '1 hour') >= 40 THEN
    RAISE EXCEPTION 'limite';
  END IF;
  SELECT coalesce(array_agg(DISTINCT x::date ORDER BY x::date), '{}') INTO v_datas
    FROM jsonb_array_elements_text(coalesce(d->'datas', '[]'::jsonb)) x;
  IF cardinality(v_datas) < 1 OR cardinality(v_datas) > 92 THEN RAISE EXCEPTION 'datas'; END IF;
  IF char_length(trim(coalesce(d->>'solicitante', ''))) < 2 OR char_length(trim(coalesce(d->>'local', ''))) < 2
     OR char_length(trim(coalesce(d->>'contato', ''))) < 8 OR coalesce(d->>'saida', '') = '' THEN
    RAISE EXCEPTION 'obrigatorios';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('nome', left(coalesce(p->>'nome', ''), 200), 'ident', left(coalesce(p->>'ident', ''), 100))), '[]'::jsonb)
    INTO v_pax
    FROM (SELECT p FROM jsonb_array_elements(CASE WHEN jsonb_typeof(d->'passageiros') = 'array' THEN d->'passageiros' ELSE '[]'::jsonb END) p LIMIT 999) t;

  INSERT INTO public.onibus_solicitacoes AS s
    (solicitante, setor, contato, local, saida_de, finalidade, datas, saida, chegada, hora_local, hora_local_fim,
     passageiros, qtd, status, obs, log, origem_link)
  VALUES (
    left(trim(d->>'solicitante'), 200), left(trim(coalesce(d->>'setor', '')), 200), left(trim(d->>'contato'), 100),
    left(trim(d->>'local'), 300), left(trim(coalesce(d->>'saida_de', '')), 300), left(trim(coalesce(d->>'finalidade', '')), 300),
    v_datas, (d->>'saida')::time, nullif(d->>'chegada', '')::time, nullif(d->>'hora_local', '')::time, nullif(d->>'hora_local_fim', '')::time,
    v_pax, least(999, greatest(coalesce(nullif(d->>'qtd', '')::int, 0), jsonb_array_length(v_pax))), 'Pendente',
    left(coalesce(d->>'obs', ''), 2000),
    jsonb_build_array(jsonb_build_object('q', v_q, 'a', 'Solicitada pelo link — situação: Pendente', 'u', 'link')),
    p_token)
  RETURNING s.id, s.numero INTO r;
  id := r.id; numero := r.numero;
  RETURN NEXT;
END;
$$;
REVOKE ALL ON FUNCTION public.onibus_solicitar_link(text, jsonb) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_solicitar_link(text, jsonb) TO anon, authenticated;

-- 4) Acompanhar: só as solicitações feitas por esse link e cujos ids o navegador guardou.
CREATE OR REPLACE FUNCTION public.onibus_consulta_link(p_token text, p_ids uuid[])
RETURNS TABLE (id uuid, numero text, status text, solicitante text, local text, datas date[], saida time, chegada time,
               viatura text, condutor text, created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT s.id, s.numero, s.status, s.solicitante, s.local, s.datas, s.saida, s.chegada, s.viatura, s.condutor, s.created_at
    FROM public.onibus_solicitacoes s
   WHERE s.origem_link = p_token
     AND s.id = ANY (p_ids[1:50])
     AND EXISTS (SELECT 1 FROM public.onibus_links l WHERE l.token = p_token AND l.ativo)
   ORDER BY s.created_at DESC;
$$;
REVOKE ALL ON FUNCTION public.onibus_consulta_link(text, uuid[]) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_consulta_link(text, uuid[]) TO anon, authenticated;

-- 5) A página do link confere, ao abrir, se o link ainda vale.
CREATE OR REPLACE FUNCTION public.onibus_link_ok(p_token text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT EXISTS (SELECT 1 FROM public.onibus_links WHERE token = p_token AND ativo); $$;
REVOKE ALL ON FUNCTION public.onibus_link_ok(text) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_link_ok(text) TO anon, authenticated;
