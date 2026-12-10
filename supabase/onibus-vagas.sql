-- ADMIN CBMCE — Ônibus: link de VAGAS PARA CONDUTORES (/onibus-vagas?t=...).
-- Rodar UMA vez no Supabase do Checklist: Dashboard → SQL Editor → colar tudo → Run.
-- Pode rodar de novo sem problema (não duplica nem apaga dados). Requer o supabase/onibus.sql já aplicado.
--
-- Quem tem o link pode só: (1) ver as missões em aberto (sem condutor, de hoje em diante), sem contato nem
-- passageiros; (2) escolher o próprio nome na lista de condutores cadastrados e se candidatar a uma ou várias;
-- (3) ver as próprias candidaturas e desistir das que ainda aguardam. Quem escolhe o condutor é o gestor,
-- no /onibus → Confirmação de Condutores.

-- 1) Links dos condutores (separados do link de solicitantes).
CREATE TABLE IF NOT EXISTS public.onibus_links_condutores (
  token text PRIMARY KEY DEFAULT replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  ativo boolean NOT NULL DEFAULT true,
  created_by uuid DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.onibus_links_condutores ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.onibus_links_condutores FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.onibus_links_condutores TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.onibus_links_condutores TO service_role;
DROP POLICY IF EXISTS "onibus links cond select" ON public.onibus_links_condutores;
CREATE POLICY "onibus links cond select" ON public.onibus_links_condutores FOR SELECT TO authenticated USING (public.is_onibus());
DROP POLICY IF EXISTS "onibus links cond insert" ON public.onibus_links_condutores;
CREATE POLICY "onibus links cond insert" ON public.onibus_links_condutores FOR INSERT TO authenticated WITH CHECK (public.is_onibus());
DROP POLICY IF EXISTS "onibus links cond update" ON public.onibus_links_condutores;
CREATE POLICY "onibus links cond update" ON public.onibus_links_condutores FOR UPDATE TO authenticated USING (public.is_onibus()) WITH CHECK (public.is_onibus());

-- 2) Candidaturas: um condutor por missão, uma vez só.
CREATE TABLE IF NOT EXISTS public.onibus_candidaturas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  solicitacao_id uuid NOT NULL REFERENCES public.onibus_solicitacoes(id) ON DELETE CASCADE,
  condutor_id uuid NOT NULL REFERENCES public.onibus_cadastros(id) ON DELETE CASCADE,
  condutor text NOT NULL DEFAULT '',
  origem_link text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (solicitacao_id, condutor_id)
);
ALTER TABLE public.onibus_candidaturas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.onibus_candidaturas FROM anon;
GRANT SELECT, DELETE ON public.onibus_candidaturas TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.onibus_candidaturas TO service_role;
DROP POLICY IF EXISTS "onibus cand select" ON public.onibus_candidaturas;
CREATE POLICY "onibus cand select" ON public.onibus_candidaturas FOR SELECT TO authenticated USING (public.is_onibus());
DROP POLICY IF EXISTS "onibus cand delete" ON public.onibus_candidaturas;
CREATE POLICY "onibus cand delete" ON public.onibus_candidaturas FOR DELETE TO authenticated USING (public.is_onibus());

-- Missão "em aberto": não cancelada nem concluída, sem condutor e com alguma data de hoje em diante.
CREATE OR REPLACE FUNCTION public.onibus_vaga_aberta(s public.onibus_solicitacoes)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public
AS $$
  SELECT s.status IN ('Pendente', 'Aprovada', 'Em andamento')
     AND s.condutor_id IS NULL AND coalesce(trim(s.condutor), '') = ''
     AND EXISTS (SELECT 1 FROM unnest(s.datas) d WHERE d >= (now() AT TIME ZONE 'America/Fortaleza')::date);
$$;
REVOKE ALL ON FUNCTION public.onibus_vaga_aberta(public.onibus_solicitacoes) FROM public, anon;

-- 3) Abrir o painel: condutores cadastrados (só nome) e missões em aberto (sem contato nem passageiros).
CREATE OR REPLACE FUNCTION public.onibus_vagas(p_token text)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.onibus_links_condutores l WHERE l.token = p_token AND l.ativo) THEN
    RAISE EXCEPTION 'link_invalido';
  END IF;
  RETURN jsonb_build_object(
    'condutores', coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.dados->>'nome') ORDER BY c.dados->>'nome')
                              FROM public.onibus_cadastros c WHERE c.tipo = 'condutores' AND coalesce(c.dados->>'nome', '') <> ''), '[]'::jsonb),
    'vagas', coalesce((SELECT jsonb_agg(jsonb_build_object(
                'id', s.id, 'numero', s.numero, 'status', s.status, 'datas', s.datas, 'saida', s.saida, 'chegada', s.chegada,
                'hora_local', s.hora_local, 'hora_local_fim', s.hora_local_fim, 'local', s.local, 'saida_de', s.saida_de,
                'finalidade', s.finalidade, 'viatura', s.viatura, 'qtd', s.qtd,
                'candidatos', (SELECT count(*) FROM public.onibus_candidaturas k WHERE k.solicitacao_id = s.id))
              ORDER BY (SELECT min(d) FROM unnest(s.datas) d WHERE d >= (now() AT TIME ZONE 'America/Fortaleza')::date), s.saida)
              FROM public.onibus_solicitacoes s WHERE public.onibus_vaga_aberta(s)), '[]'::jsonb));
END;
$$;
REVOKE ALL ON FUNCTION public.onibus_vagas(text) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_vagas(text) TO anon, authenticated;

-- 4) Candidatar-se a uma ou várias missões em aberto. Devolve quantas candidaturas novas entraram.
CREATE OR REPLACE FUNCTION public.onibus_candidatar(p_token text, p_condutor uuid, p_ids uuid[])
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_nome text; v_n integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.onibus_links_condutores l WHERE l.token = p_token AND l.ativo) THEN
    RAISE EXCEPTION 'link_invalido';
  END IF;
  SELECT c.dados->>'nome' INTO v_nome FROM public.onibus_cadastros c WHERE c.id = p_condutor AND c.tipo = 'condutores';
  IF v_nome IS NULL THEN RAISE EXCEPTION 'condutor'; END IF;
  IF coalesce(cardinality(p_ids), 0) < 1 THEN RAISE EXCEPTION 'vagas'; END IF;
  INSERT INTO public.onibus_candidaturas (solicitacao_id, condutor_id, condutor, origem_link)
  SELECT s.id, p_condutor, v_nome, p_token
    FROM public.onibus_solicitacoes s
   WHERE s.id = ANY (p_ids[1:50]) AND public.onibus_vaga_aberta(s)
  ON CONFLICT (solicitacao_id, condutor_id) DO NOTHING;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END;
$$;
REVOKE ALL ON FUNCTION public.onibus_candidatar(text, uuid, uuid[]) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_candidatar(text, uuid, uuid[]) TO anon, authenticated;

-- 5) Minhas candidaturas, com o resultado: aguardando, escolhido, outro condutor ou cancelada.
CREATE OR REPLACE FUNCTION public.onibus_minhas_candidaturas(p_token text, p_condutor uuid)
RETURNS TABLE (solicitacao_id uuid, numero text, datas date[], saida time, chegada time, local text, viatura text,
               situacao text, created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT s.id, s.numero, s.datas, s.saida, s.chegada, s.local, s.viatura,
         CASE WHEN s.condutor_id = k.condutor_id THEN 'Escolhido'
              WHEN s.status = 'Cancelada' THEN 'Cancelada'
              WHEN s.condutor_id IS NOT NULL OR coalesce(trim(s.condutor), '') <> '' THEN 'Outro condutor'
              ELSE 'Aguardando' END,
         k.created_at
    FROM public.onibus_candidaturas k
    JOIN public.onibus_solicitacoes s ON s.id = k.solicitacao_id
   WHERE k.condutor_id = p_condutor
     AND EXISTS (SELECT 1 FROM public.onibus_links_condutores l WHERE l.token = p_token AND l.ativo)
   ORDER BY (SELECT max(d) FROM unnest(s.datas) d) DESC, k.created_at DESC
   LIMIT 60;
$$;
REVOKE ALL ON FUNCTION public.onibus_minhas_candidaturas(text, uuid) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_minhas_candidaturas(text, uuid) TO anon, authenticated;

-- 6) Desistir de uma candidatura que ainda aguarda escolha.
CREATE OR REPLACE FUNCTION public.onibus_desistir(p_token text, p_condutor uuid, p_solicitacao uuid)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.onibus_links_condutores l WHERE l.token = p_token AND l.ativo) THEN
    RAISE EXCEPTION 'link_invalido';
  END IF;
  DELETE FROM public.onibus_candidaturas k
   USING public.onibus_solicitacoes s
   WHERE k.solicitacao_id = p_solicitacao AND k.condutor_id = p_condutor AND s.id = k.solicitacao_id
     AND s.condutor_id IS NULL AND coalesce(trim(s.condutor), '') = '';
  RETURN FOUND;
END;
$$;
REVOKE ALL ON FUNCTION public.onibus_desistir(text, uuid, uuid) FROM public;
GRANT EXECUTE ON FUNCTION public.onibus_desistir(text, uuid, uuid) TO anon, authenticated;
