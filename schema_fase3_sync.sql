-- =============================================================================
-- DUIKU’ — Plan Better. Live Better.
-- Supabase PostgreSQL Migration (Fase 3: Auth & Lossless Cloud Sync)
-- Jalankan file ini di Supabase Dashboard -> SQL Editor setelah schema.sql
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.user_app_state (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  state_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  schema_version INTEGER NOT NULL DEFAULT 4,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Pastikan fungsi trigger updated_at tersedia
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_user_app_state_updated_at ON public.user_app_state;
CREATE TRIGGER trg_user_app_state_updated_at
  BEFORE UPDATE ON public.user_app_state
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Strict Row Level Security (RLS): setiap user hanya bisa membaca & mengubah datanya sendiri
ALTER TABLE public.user_app_state ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_app_state_own" ON public.user_app_state;
CREATE POLICY "user_app_state_own"
  ON public.user_app_state
  FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
