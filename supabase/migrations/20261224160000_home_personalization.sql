-- Home personalization: extend existing activity events and add preference,
-- behavior-summary, and recommendation persistence. Reuses family_id as the
-- workspace identifier already used by user_activity_events.

ALTER TABLE public.user_activity_events
  ADD COLUMN IF NOT EXISTS learner_id UUID,
  ADD COLUMN IF NOT EXISTS subject_id UUID,
  ADD COLUMN IF NOT EXISTS school_year_id UUID,
  ADD COLUMN IF NOT EXISTS entity_type TEXT,
  ADD COLUMN IF NOT EXISTS entity_id UUID,
  ADD COLUMN IF NOT EXISTS source TEXT,
  ADD COLUMN IF NOT EXISTS session_id UUID;

CREATE TABLE IF NOT EXISTS public.user_feature_preferences (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  workspace_id UUID NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  scope_type TEXT NOT NULL DEFAULT 'user'
    CHECK (scope_type IN ('user', 'workspace', 'learner', 'subject')),
  scope_id UUID,
  preference_key TEXT NOT NULL,
  preference_value JSONB NOT NULL DEFAULT 'null'::jsonb,
  source TEXT NOT NULL DEFAULT 'user',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, workspace_id, scope_type, scope_id, preference_key)
);

CREATE TABLE IF NOT EXISTS public.user_behavior_summary (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  workspace_id UUID NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  feature_key TEXT NOT NULL,
  scope_type TEXT NOT NULL DEFAULT 'user'
    CHECK (scope_type IN ('user', 'workspace', 'learner', 'subject')),
  scope_id UUID,
  first_used_at TIMESTAMPTZ,
  last_used_at TIMESTAMPTZ,
  active_days_7d INTEGER NOT NULL DEFAULT 0,
  active_days_30d INTEGER NOT NULL DEFAULT 0,
  active_days_90d INTEGER NOT NULL DEFAULT 0,
  successful_actions_30d INTEGER NOT NULL DEFAULT 0,
  median_action_interval_days NUMERIC,
  bulk_action_ratio NUMERIC,
  inferred_usage_pattern TEXT,
  calculated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, workspace_id, feature_key, scope_type, scope_id)
);

CREATE TABLE IF NOT EXISTS public.home_recommendations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id UUID NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  learner_id UUID,
  subject_id UUID,
  recommendation_type TEXT NOT NULL,
  section_key TEXT NOT NULL,
  headline TEXT NOT NULL,
  body TEXT,
  action_type TEXT,
  action_payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  evidence_refs JSONB NOT NULL DEFAULT '[]'::jsonb,
  context_hash TEXT,
  deduplication_key TEXT,
  priority_score NUMERIC,
  status TEXT NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'dismissed', 'snoozed', 'applied', 'expired')),
  impression_count INTEGER NOT NULL DEFAULT 0,
  generated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  valid_until TIMESTAMPTZ,
  last_shown_at TIMESTAMPTZ,
  snoozed_until TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_user_feature_preferences_user_workspace
  ON public.user_feature_preferences (user_id, workspace_id);

CREATE INDEX IF NOT EXISTS idx_user_behavior_summary_user_workspace
  ON public.user_behavior_summary (user_id, workspace_id);

CREATE INDEX IF NOT EXISTS idx_home_recommendations_user_status
  ON public.home_recommendations (user_id, workspace_id, status, generated_at DESC);

ALTER TABLE public.user_feature_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_behavior_summary ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.home_recommendations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS user_feature_preferences_own ON public.user_feature_preferences;
CREATE POLICY user_feature_preferences_own ON public.user_feature_preferences
  FOR ALL
  USING (
    user_id = auth.uid()
    AND workspace_id IN (SELECT p.family_id FROM public.profiles p WHERE p.id = auth.uid())
  )
  WITH CHECK (
    user_id = auth.uid()
    AND workspace_id IN (SELECT p.family_id FROM public.profiles p WHERE p.id = auth.uid())
  );

DROP POLICY IF EXISTS user_behavior_summary_own ON public.user_behavior_summary;
CREATE POLICY user_behavior_summary_own ON public.user_behavior_summary
  FOR SELECT
  USING (
    user_id = auth.uid()
    AND workspace_id IN (SELECT p.family_id FROM public.profiles p WHERE p.id = auth.uid())
  );

DROP POLICY IF EXISTS home_recommendations_own ON public.home_recommendations;
CREATE POLICY home_recommendations_own ON public.home_recommendations
  FOR ALL
  USING (
    user_id = auth.uid()
    AND workspace_id IN (SELECT p.family_id FROM public.profiles p WHERE p.id = auth.uid())
  )
  WITH CHECK (
    user_id = auth.uid()
    AND workspace_id IN (SELECT p.family_id FROM public.profiles p WHERE p.id = auth.uid())
  );

GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_feature_preferences TO authenticated;
GRANT SELECT ON public.user_behavior_summary TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.home_recommendations TO authenticated;
GRANT ALL ON public.user_feature_preferences TO service_role;
GRANT ALL ON public.user_behavior_summary TO service_role;
GRANT ALL ON public.home_recommendations TO service_role;
