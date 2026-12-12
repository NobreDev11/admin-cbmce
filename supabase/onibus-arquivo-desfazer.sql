-- Ônibus: devolve ao painel tudo o que foi arquivado (desfaz o "zerar").
-- Mantém números, autores e datas originais. Só use se precisar voltar atrás.
BEGIN;
ALTER TABLE public.onibus_solicitacoes DISABLE TRIGGER onibus_numero_trg;
INSERT INTO public.onibus_solicitacoes
  SELECT (jsonb_populate_record(NULL::public.onibus_solicitacoes, to_jsonb(a) - 'arquivado_em')).*
    FROM public.onibus_arquivo_solicitacoes a
   WHERE NOT EXISTS (SELECT 1 FROM public.onibus_solicitacoes s WHERE s.id = a.id);
ALTER TABLE public.onibus_solicitacoes ENABLE TRIGGER onibus_numero_trg;
INSERT INTO public.onibus_candidaturas
  SELECT (jsonb_populate_record(NULL::public.onibus_candidaturas, to_jsonb(a) - 'arquivado_em')).*
    FROM public.onibus_arquivo_candidaturas a
   WHERE NOT EXISTS (SELECT 1 FROM public.onibus_candidaturas c WHERE c.id = a.id)
     AND EXISTS (SELECT 1 FROM public.onibus_solicitacoes s WHERE s.id = a.solicitacao_id)
     AND EXISTS (SELECT 1 FROM public.onibus_cadastros k WHERE k.id = a.condutor_id);
DELETE FROM public.onibus_arquivo_candidaturas a WHERE EXISTS (SELECT 1 FROM public.onibus_candidaturas c WHERE c.id = a.id);
DELETE FROM public.onibus_arquivo_solicitacoes a WHERE EXISTS (SELECT 1 FROM public.onibus_solicitacoes s WHERE s.id = a.id);
COMMIT;
SELECT (SELECT count(*) FROM public.onibus_solicitacoes) AS no_painel,
       (SELECT count(*) FROM public.onibus_arquivo_solicitacoes) AS ainda_no_arquivo;
