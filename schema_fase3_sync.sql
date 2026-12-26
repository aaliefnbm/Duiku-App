-- =============================================================================
-- DUIKU’ — Plan Better. Live Better.
-- Supabase PostgreSQL setup v25: Auth state sync, RLS, Data API grants, Realtime
-- Jalankan file ini di Supabase Dashboard -> SQL Editor.
-- File ini mandiri; tidak memerlukan schema.sql lain untuk sinkronisasi DUIKU’.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.user_app_state (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  state_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  schema_version INTEGER NOT NULL DEFAULT 25,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  version BIGINT NOT NULL DEFAULT 1,
  last_writer TEXT,
  CONSTRAINT user_app_state_state_object CHECK (jsonb_typeof(state_json) = 'object'),
  CONSTRAINT user_app_state_schema_version_positive CHECK (schema_version > 0),
  CONSTRAINT user_app_state_state_size CHECK (pg_column_size(state_json) <= 10485760)
);

-- Tambahkan constraint yang sama bila tabel sudah dibuat oleh versi lama.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'user_app_state_state_object'
      AND conrelid = 'public.user_app_state'::regclass
  ) THEN
    ALTER TABLE public.user_app_state
      ADD CONSTRAINT user_app_state_state_object
      CHECK (jsonb_typeof(state_json) = 'object') NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'user_app_state_schema_version_positive'
      AND conrelid = 'public.user_app_state'::regclass
  ) THEN
    ALTER TABLE public.user_app_state
      ADD CONSTRAINT user_app_state_schema_version_positive
      CHECK (schema_version > 0) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'user_app_state_state_size'
      AND conrelid = 'public.user_app_state'::regclass
  ) THEN
    ALTER TABLE public.user_app_state
      ADD CONSTRAINT user_app_state_state_size
      CHECK (pg_column_size(state_json) <= 10485760) NOT VALID;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_user_app_state_updated_at ON public.user_app_state;
CREATE TRIGGER trg_user_app_state_updated_at
  BEFORE UPDATE ON public.user_app_state
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();


-- DUIKU' v25: optimistic concurrency. Aman dijalankan ulang.
ALTER TABLE public.user_app_state
  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS last_writer TEXT;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='user_app_state_version_positive' AND conrelid='public.user_app_state'::regclass) THEN
    ALTER TABLE public.user_app_state ADD CONSTRAINT user_app_state_version_positive CHECK (version > 0) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='user_app_state_last_writer_len' AND conrelid='public.user_app_state'::regclass) THEN
    ALTER TABLE public.user_app_state ADD CONSTRAINT user_app_state_last_writer_len CHECK (last_writer IS NULL OR char_length(last_writer) <= 128) NOT VALID;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.updated_at = NOW();
  -- Direct update client lama tidak mengubah version; naikkan di sini.
  -- RPC v25 sudah menaikkan version secara eksplisit (compare-and-swap).
  IF NEW.version IS NOT DISTINCT FROM OLD.version THEN
    NEW.version = OLD.version + 1;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.duiku_push_state(
  p_state_json JSONB,
  p_base_version BIGINT DEFAULT NULL,
  p_schema_version INTEGER DEFAULT 25,
  p_last_writer TEXT DEFAULT NULL
)
RETURNS TABLE(ok BOOLEAN, version BIGINT, updated_at TIMESTAMPTZ, state_json JSONB, schema_version INTEGER, last_writer TEXT)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_row public.user_app_state%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not authenticated' USING ERRCODE = '42501';
  END IF;
  IF p_state_json IS NULL OR jsonb_typeof(p_state_json) <> 'object' THEN
    RAISE EXCEPTION 'state_json must be an object' USING ERRCODE = '22023';
  END IF;
  IF COALESCE(p_schema_version, 0) <= 0 THEN
    RAISE EXCEPTION 'schema_version must be positive' USING ERRCODE = '22023';
  END IF;

  IF p_base_version IS NULL THEN
    INSERT INTO public.user_app_state(user_id, state_json, schema_version, version, last_writer)
    VALUES (v_uid, p_state_json, p_schema_version, 1, left(p_last_writer, 128))
    ON CONFLICT (user_id) DO NOTHING
    RETURNING * INTO v_row;
    IF FOUND THEN
      RETURN QUERY SELECT TRUE, v_row.version, v_row.updated_at, v_row.state_json, v_row.schema_version, v_row.last_writer;
      RETURN;
    END IF;
  ELSE
    UPDATE public.user_app_state AS s
       SET state_json = p_state_json,
           schema_version = p_schema_version,
           version = s.version + 1,
           last_writer = left(p_last_writer, 128)
     WHERE s.user_id = v_uid AND s.version = p_base_version
    RETURNING * INTO v_row;
    IF FOUND THEN
      RETURN QUERY SELECT TRUE, v_row.version, v_row.updated_at, v_row.state_json, v_row.schema_version, v_row.last_writer;
      RETURN;
    END IF;
  END IF;

  SELECT * INTO v_row FROM public.user_app_state WHERE user_id = v_uid;
  IF NOT FOUND THEN
    RETURN QUERY SELECT FALSE, NULL::BIGINT, NULL::TIMESTAMPTZ, NULL::JSONB, NULL::INTEGER, NULL::TEXT;
  ELSE
    RETURN QUERY SELECT FALSE, v_row.version, v_row.updated_at, v_row.state_json, v_row.schema_version, v_row.last_writer;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.duiku_push_state(JSONB, BIGINT, INTEGER, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.duiku_push_state(JSONB, BIGINT, INTEGER, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.duiku_push_state(JSONB, BIGINT, INTEGER, TEXT) TO authenticated;

-- Data API access: hanya user login yang boleh mengakses tabel.
-- RLS di bawah membatasi setiap user hanya pada baris miliknya sendiri.
REVOKE ALL ON TABLE public.user_app_state FROM anon;
GRANT SELECT, INSERT, UPDATE ON TABLE public.user_app_state TO authenticated;

ALTER TABLE public.user_app_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_app_state FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_app_state_own" ON public.user_app_state;
DROP POLICY IF EXISTS "user_app_state_select_own" ON public.user_app_state;
DROP POLICY IF EXISTS "user_app_state_insert_own" ON public.user_app_state;
DROP POLICY IF EXISTS "user_app_state_update_own" ON public.user_app_state;

CREATE POLICY "user_app_state_select_own"
  ON public.user_app_state
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY "user_app_state_insert_own"
  ON public.user_app_state
  FOR INSERT
  TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

CREATE POLICY "user_app_state_update_own"
  ON public.user_app_state
  FOR UPDATE
  TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);

-- Aktifkan Postgres Changes untuk sinkronisasi realtime antarperangkat.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'user_app_state'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.user_app_state;
  END IF;
END $$;

COMMENT ON TABLE public.user_app_state IS
  'Satu baris state JSON DUIKU’ per user; akses dibatasi grant authenticated dan RLS owner-only.';
