-- Ônibus: começar do zero a partir de hoje, guardando os dados antigos em arquivo.
-- Nada é apagado de vez: tudo é copiado para tabelas de arquivo antes de sair do painel.
-- A numeração continua (ex.: se a última foi 2026/0058, a próxima será 2026/0059),
-- para não existir dois pedidos com o mesmo número. Cadastros, links e acessos ficam como estão.
BEGIN;

-- 1) Tabelas de arquivo (só acessíveis pelo SQL Editor; o painel e os links não as enxergam).
CREATE TABLE IF NOT EXISTS public.onibus_arquivo_solicitacoes
  AS SELECT s.*, now() AS arquivado_em FROM public.onibus_solicitacoes s WITH NO DATA;
CREATE TABLE IF NOT EXISTS public.onibus_arquivo_candidaturas
  AS SELECT c.*, now() AS arquivado_em FROM public.onibus_candidaturas c WITH NO DATA;
ALTER TABLE public.onibus_arquivo_solicitacoes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.onibus_arquivo_candidaturas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.onibus_arquivo_solicitacoes FROM anon, authenticated;
REVOKE ALL ON public.onibus_arquivo_candidaturas FROM anon, authenticated;

-- 2) Copiar tudo o que existe hoje para o arquivo.
INSERT INTO public.onibus_arquivo_solicitacoes SELECT s.*, now() FROM public.onibus_solicitacoes s;
INSERT INTO public.onibus_arquivo_candidaturas SELECT c.*, now() FROM public.onibus_candidaturas c;

-- 3) A numeração passa a olhar também o arquivo, para continuar de onde parou.
CREATE OR REPLACE FUNCTION public.onibus_numero()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  y integer := extract(year FROM (now() AT TIME ZONE 'America/Fortaleza'))::integer;
  n integer;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('onibus_numero'), y);
  SELECT greatest(
           coalesce((SELECT max(seq) FROM public.onibus_solicitacoes WHERE ano = y), 0),
           coalesce((SELECT max(seq) FROM public.onibus_arquivo_solicitacoes WHERE ano = y), 0)) + 1
    INTO n;
  NEW.ano := y;
  NEW.seq := n;
  NEW.numero := y::text || '/' || lpad(n::text, 4, '0');
  NEW.created_by := auth.uid();
  RETURN NEW;
END;
$$;

-- 4) Tirar do painel o que já foi arquivado (candidaturas saem junto).
DELETE FROM public.onibus_candidaturas c
 WHERE EXISTS (SELECT 1 FROM public.onibus_arquivo_candidaturas a WHERE a.id = c.id);
DELETE FROM public.onibus_solicitacoes s
 WHERE EXISTS (SELECT 1 FROM public.onibus_arquivo_solicitacoes a WHERE a.id = s.id);

COMMIT;

-- Conferência: painel deve mostrar 0; arquivo mostra quantos foram guardados.
SELECT (SELECT count(*) FROM public.onibus_solicitacoes) AS no_painel,
       (SELECT count(*) FROM public.onibus_arquivo_solicitacoes) AS arquivadas;

-- Para desfazer (devolver tudo ao painel), use o arquivo onibus-desfazer-arquivo.sql.
