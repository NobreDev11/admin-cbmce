-- ADMIN CBMCE — Ônibus: horas ajustadas na DIRSO (histórico de cada condutor).
-- Rodar UMA vez no Supabase do Checklist: SQL Editor → colar → Run. Pode rodar de novo sem problema.
-- Guarda, por solicitação, as horas corrigidas de cada data: {"2026-12-03": 420} (minutos).
ALTER TABLE public.onibus_solicitacoes ADD COLUMN IF NOT EXISTS horas_dirso jsonb NOT NULL DEFAULT '{}'::jsonb;

-- Lançamento de DIRSO: por solicitação, as datas já lançadas/confirmadas: {"2026-12-03": {"q": "quando", "u": "quem"}}.
-- Sem a data no mapa = LANÇAMENTO DE DIRSO PENDENTE.
ALTER TABLE public.onibus_solicitacoes ADD COLUMN IF NOT EXISTS dirso_lanc jsonb NOT NULL DEFAULT '{}'::jsonb;
