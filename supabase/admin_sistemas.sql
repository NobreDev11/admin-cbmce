-- ADMIN CBMCE — administrador por sistema.
-- Rodar UMA vez no Supabase do Checklist: Dashboard → SQL Editor → colar tudo → Run.
-- Pode rodar de novo sem problema (não apaga dados).
--
-- admin_users (is_admin())      → administrador GERAL: entra em tudo (como hoje).
-- admin_sistemas                → administrador de UM sistema: checklist, escala, mata-branca ou onibus.
-- is_admin_de('<sistema>')      → sim para o admin geral OU para o admin daquele sistema.
-- Quem cria/remove admins (gerais e de sistema): só o admin geral, pelo portal (api/admins.js).
-- Fica de fora (só admin geral): caderno_*, sisvtr_frota, admin_users, criação de contas.

BEGIN;

-- 1) Quem administra qual sistema.
CREATE TABLE IF NOT EXISTS public.admin_sistemas (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  sistema text NOT NULL CHECK (sistema IN ('checklist', 'escala', 'mata-branca', 'onibus')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, sistema)
);
ALTER TABLE public.admin_sistemas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.admin_sistemas FROM anon, authenticated;
GRANT SELECT ON public.admin_sistemas TO authenticated;
-- Só a função do servidor (chave secreta) grava aqui.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.admin_sistemas TO service_role;
DROP POLICY IF EXISTS "admin sistemas ve o seu" ON public.admin_sistemas;
CREATE POLICY "admin sistemas ve o seu" ON public.admin_sistemas
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()) OR public.is_admin());

-- 2) A regra usada em todo lugar.
CREATE OR REPLACE FUNCTION public.is_admin_de(p_sistema text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $$
  SELECT public.is_admin()
      OR EXISTS (SELECT 1 FROM public.admin_sistemas
                  WHERE user_id = (SELECT auth.uid()) AND sistema = p_sistema);
$$;
REVOKE ALL ON FUNCTION public.is_admin_de(text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_admin_de(text) TO authenticated;

-- 3) Checklist (tabelas e fotos do repo vistoria-whatsapp).
DROP POLICY IF EXISTS "admin update settings" ON public.app_settings;
CREATE POLICY "admin update settings" ON public.app_settings
  FOR UPDATE TO authenticated USING (public.is_admin_de('checklist')) WITH CHECK (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin manage blocks" ON public.blocks;
CREATE POLICY "admin manage blocks" ON public.blocks
  FOR ALL TO authenticated USING (public.is_admin_de('checklist')) WITH CHECK (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin manage items" ON public.items;
CREATE POLICY "admin manage items" ON public.items
  FOR ALL TO authenticated USING (public.is_admin_de('checklist')) WITH CHECK (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin manage questions" ON public.questions;
CREATE POLICY "admin manage questions" ON public.questions
  FOR ALL TO authenticated USING (public.is_admin_de('checklist')) WITH CHECK (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin read integration" ON public.integration_settings;
CREATE POLICY "admin read integration" ON public.integration_settings
  FOR SELECT TO authenticated USING (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin update integration" ON public.integration_settings;
CREATE POLICY "admin update integration" ON public.integration_settings
  FOR UPDATE TO authenticated USING (public.is_admin_de('checklist')) WITH CHECK (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin read submissions" ON public.submissions;
CREATE POLICY "admin read submissions" ON public.submissions
  FOR SELECT TO authenticated USING (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "admin delete submissions" ON public.submissions;
CREATE POLICY "admin delete submissions" ON public.submissions
  FOR DELETE TO authenticated USING (public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "media admin insert" ON storage.objects;
CREATE POLICY "media admin insert" ON storage.objects
  FOR INSERT TO authenticated WITH CHECK (bucket_id = 'media' AND public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "media admin update" ON storage.objects;
CREATE POLICY "media admin update" ON storage.objects
  FOR UPDATE TO authenticated USING (bucket_id = 'media' AND public.is_admin_de('checklist'))
  WITH CHECK (bucket_id = 'media' AND public.is_admin_de('checklist'));
DROP POLICY IF EXISTS "media admin delete" ON storage.objects;
CREATE POLICY "media admin delete" ON storage.objects
  FOR DELETE TO authenticated USING (bucket_id = 'media' AND public.is_admin_de('checklist'));

-- 4) Mata Branca.
DROP POLICY IF EXISTS "admin insert mb_config" ON public.mb_config;
CREATE POLICY "admin insert mb_config" ON public.mb_config
  FOR INSERT TO authenticated WITH CHECK (public.is_admin_de('mata-branca'));
DROP POLICY IF EXISTS "admin update mb_config" ON public.mb_config;
CREATE POLICY "admin update mb_config" ON public.mb_config
  FOR UPDATE TO authenticated USING (public.is_admin_de('mata-branca')) WITH CHECK (public.is_admin_de('mata-branca'));
DROP POLICY IF EXISTS "admin select mb_vistorias" ON public.mb_vistorias;
CREATE POLICY "admin select mb_vistorias" ON public.mb_vistorias
  FOR SELECT TO authenticated USING (public.is_admin_de('mata-branca'));
DROP POLICY IF EXISTS "admin delete mb_vistorias" ON public.mb_vistorias;
CREATE POLICY "admin delete mb_vistorias" ON public.mb_vistorias
  FOR DELETE TO authenticated USING (public.is_admin_de('mata-branca'));

-- 5) Ônibus: quem usa = admin do Ônibus (ou geral) OU operador.
CREATE OR REPLACE FUNCTION public.is_onibus()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT public.is_admin_de('onibus')
      OR EXISTS (SELECT 1 FROM public.onibus_operadores WHERE user_id = auth.uid());
$$;
-- Excluir de vez: só admin do Ônibus (operador usa "Cancelada").
DROP POLICY IF EXISTS "onibus sol delete" ON public.onibus_solicitacoes;
CREATE POLICY "onibus sol delete" ON public.onibus_solicitacoes
  FOR DELETE TO authenticated USING (public.is_admin_de('onibus'));
DROP POLICY IF EXISTS "onibus operador ve a si mesmo" ON public.onibus_operadores;
CREATE POLICY "onibus operador ve a si mesmo" ON public.onibus_operadores
  FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_admin_de('onibus'));

-- 6) Página dos Usuários: cada admin liga/desliga (e, na Escala, troca o link) só do seu sistema.
--    A linha de portal_pages tem o mesmo nome do sistema (checklist, escala, mata-branca, onibus).
-- O portal grava com upsert (INSERT ... ON CONFLICT UPDATE): a regra de INSERT também precisa aceitar.
DROP POLICY IF EXISTS "admin insert portal pages" ON public.portal_pages;
CREATE POLICY "admin insert portal pages" ON public.portal_pages
  FOR INSERT TO authenticated WITH CHECK (public.is_admin_de(id));
DROP POLICY IF EXISTS "admin update portal pages" ON public.portal_pages;
CREATE POLICY "admin update portal pages" ON public.portal_pages
  FOR UPDATE TO authenticated USING (public.is_admin_de(id)) WITH CHECK (public.is_admin_de(id));

COMMIT;

-- Conferência: deve mostrar 19 regras usando is_admin_de.
SELECT count(*) AS regras_com_is_admin_de
  FROM pg_policies
 WHERE schemaname IN ('public', 'storage')
   AND (coalesce(qual, '') LIKE '%is_admin_de%' OR coalesce(with_check, '') LIKE '%is_admin_de%');
