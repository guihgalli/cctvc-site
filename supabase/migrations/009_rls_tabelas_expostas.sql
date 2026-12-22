-- Contenção do alerta de RLS (Security Advisor 0013_rls_disabled_in_public)
--
-- A migration 016 criou reserva_participantes e liberacoes_quadra_locacao
-- sem ENABLE ROW LEVEL SECURITY e sem REVOKE. Com a chave anon do frontend,
-- qualquer pessoa lia reserva_participantes via PostgREST.
--
-- Acesso do app a essas tabelas é só por RPC SECURITY DEFINER (bypass RLS).
-- Sem policy = sem leitura/escrita direta via API — comportamento desejado.
-- Catálogo público (quadras, fotos, horários) permanece com SELECT.

-- 1) Liga RLS em qualquer tabela public que ainda esteja sem proteção
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT c.relname AS tablename
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND NOT c.relrowsecurity
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', r.tablename);
  END LOOP;
END $$;

-- 2) Tabelas internas: sem acesso direto via anon/authenticated
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'reserva_participantes',
    'liberacoes_quadra_locacao',
    'sessoes',
    'tentativas_login',
    'upload_tickets',
    'usuarios',
    'reservas',
    'extrato_destinatarios',
    'extrato_envios_log',
    'configuracoes_site',
    'promocoes'
  ]
  LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated', t);
    END IF;
  END LOOP;
END $$;

-- 3) Catálogo público: só leitura das quadras ativas (mesmo modelo da 003)
DO $$
BEGIN
  IF to_regclass('public.quadras') IS NOT NULL THEN
    REVOKE ALL ON TABLE public.quadras FROM PUBLIC, anon, authenticated;
    GRANT SELECT ON TABLE public.quadras TO anon, authenticated;
  END IF;
  IF to_regclass('public.fotos_quadras') IS NOT NULL THEN
    REVOKE ALL ON TABLE public.fotos_quadras FROM PUBLIC, anon, authenticated;
    GRANT SELECT ON TABLE public.fotos_quadras TO anon, authenticated;
  END IF;
  IF to_regclass('public.horarios_quadra') IS NOT NULL THEN
    REVOKE ALL ON TABLE public.horarios_quadra FROM PUBLIC, anon, authenticated;
    GRANT SELECT ON TABLE public.horarios_quadra TO anon, authenticated;
  END IF;
END $$;

DROP POLICY IF EXISTS "Leitura quadras ativas" ON public.quadras;
CREATE POLICY "Leitura quadras ativas"
  ON public.quadras FOR SELECT
  TO anon, authenticated
  USING (ativo = true);

DROP POLICY IF EXISTS "Leitura fotos de quadras ativas" ON public.fotos_quadras;
CREATE POLICY "Leitura fotos de quadras ativas"
  ON public.fotos_quadras FOR SELECT
  TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.quadras q
      WHERE q.id = fotos_quadras.quadra_id AND q.ativo = true
    )
  );

DROP POLICY IF EXISTS "Leitura horarios de quadras ativas" ON public.horarios_quadra;
CREATE POLICY "Leitura horarios de quadras ativas"
  ON public.horarios_quadra FOR SELECT
  TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.quadras q
      WHERE q.id = horarios_quadra.quadra_id AND q.ativo = true
    )
  );
