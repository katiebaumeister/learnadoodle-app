-- Additive persistence for approved interactive lessons, revisions,
-- learner participation, educational evidence, and recoverable writes.
--
-- Existing Classwork lessons remain in subject.grading_settings.classwork_units.
-- This migration does not rewrite subjects, events, grades, attendance, or curriculum tables.
-- It does not backfill historical participation or evidence.
-- Apply in Supabase only after review. Do not enable application persistence flags
-- until staging verification is complete.

-- ---------------------------------------------------------------------------
-- Access helpers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.interactive_is_family_parent(_family uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_family_parent(_family);
$$;

CREATE OR REPLACE FUNCTION public.interactive_can_access_learner(_family uuid, _learner uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    _family IS NOT NULL
    AND _learner IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.children c
      WHERE c.id = _learner
        AND c.family_id = _family
        AND COALESCE(c.archived, false) = false
    )
    AND (
      public.interactive_is_family_parent(_family)
      OR EXISTS (
        SELECT 1
        FROM public.family_members fm
        WHERE fm.family_id = _family
          AND fm.user_id = auth.uid()
          AND LOWER(TRIM(COALESCE(fm.member_role, ''))) IN ('child', 'student', 'tutor')
          AND _learner = ANY (COALESCE(fm.child_scope, ARRAY[]::uuid[]))
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.interactive_subject_in_family(_family uuid, _subject uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    _subject IS NULL
    OR EXISTS (
      SELECT 1
      FROM public.subject s
      WHERE s.id = _subject
        AND s.family_id = _family
    );
$$;

REVOKE ALL ON FUNCTION public.interactive_is_family_parent(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.interactive_can_access_learner(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.interactive_subject_in_family(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.interactive_is_family_parent(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.interactive_can_access_learner(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.interactive_subject_in_family(uuid, uuid) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Approved compositions
-- lesson_id is the Classwork lesson id inside classwork_units, which is text.
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.interactive_lesson_compositions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  family_id uuid NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  subject_id uuid NOT NULL REFERENCES public.subject(id) ON DELETE CASCADE,
  lesson_id text NOT NULL,
  composition_kind text NOT NULL
    CHECK (composition_kind IN ('interactive_lesson_sequence', 'differentiated_lesson_sequence')),
  client_composition_id text NOT NULL,
  schema_version integer NOT NULL CHECK (schema_version > 0),
  current_revision_id uuid,
  status text NOT NULL DEFAULT 'approved'
    CHECK (status IN ('approved', 'archived', 'superseded')),
  learner_ids uuid[] NOT NULL DEFAULT '{}',
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (family_id, subject_id, lesson_id, composition_kind)
);

CREATE INDEX IF NOT EXISTS interactive_lesson_compositions_family_subject_idx
  ON public.interactive_lesson_compositions (family_id, subject_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS interactive_lesson_compositions_lesson_idx
  ON public.interactive_lesson_compositions (family_id, lesson_id);

COMMENT ON TABLE public.interactive_lesson_compositions IS
  'Approved interactive or differentiated lesson identity. The Classwork lesson remains authoritative in classwork_units.';
COMMENT ON COLUMN public.interactive_lesson_compositions.lesson_id IS
  'Classwork lesson id stored in subject.grading_settings.classwork_units. Not a curriculum_lessons UUID.';

-- ---------------------------------------------------------------------------
-- Immutable approved revisions
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.interactive_composition_revisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  composition_id uuid NOT NULL REFERENCES public.interactive_lesson_compositions(id) ON DELETE CASCADE,
  family_id uuid NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  revision_number integer NOT NULL CHECK (revision_number > 0),
  schema_version integer NOT NULL CHECK (schema_version > 0),
  fingerprint text NOT NULL,
  composition jsonb NOT NULL,
  approved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  approved_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (composition_id, revision_number),
  UNIQUE (composition_id, fingerprint),
  CHECK (pg_column_size(composition) <= 262144)
);

CREATE INDEX IF NOT EXISTS interactive_composition_revisions_family_idx
  ON public.interactive_composition_revisions (family_id, approved_at DESC);

COMMENT ON TABLE public.interactive_composition_revisions IS
  'Immutable approved composition snapshots. Learner participation stays bound to the revision that was taught.';

ALTER TABLE public.interactive_lesson_compositions
  DROP CONSTRAINT IF EXISTS interactive_lesson_compositions_current_revision_fk;

ALTER TABLE public.interactive_lesson_compositions
  ADD CONSTRAINT interactive_lesson_compositions_current_revision_fk
  FOREIGN KEY (current_revision_id)
  REFERENCES public.interactive_composition_revisions(id)
  ON DELETE SET NULL;

-- ---------------------------------------------------------------------------
-- Learner participation checkpoints
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.learner_participation_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  family_id uuid NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  learner_id uuid NOT NULL REFERENCES public.children(id) ON DELETE RESTRICT,
  composition_id uuid NOT NULL REFERENCES public.interactive_lesson_compositions(id) ON DELETE CASCADE,
  revision_id uuid NOT NULL REFERENCES public.interactive_composition_revisions(id) ON DELETE RESTRICT,
  lesson_id text NOT NULL,
  mode text NOT NULL CHECK (mode IN ('teaching', 'learner')),
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'paused', 'completed', 'abandoned', 'incompatible')),
  current_block_id text,
  session_state jsonb NOT NULL DEFAULT '{}'::jsonb,
  last_checkpoint_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (learner_id, revision_id, mode),
  CHECK (pg_column_size(session_state) <= 65536)
);

CREATE INDEX IF NOT EXISTS learner_participation_sessions_family_learner_idx
  ON public.learner_participation_sessions (family_id, learner_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS learner_participation_sessions_revision_idx
  ON public.learner_participation_sessions (revision_id, learner_id);

COMMENT ON TABLE public.learner_participation_sessions IS
  'Per-learner checkpoints for one approved composition revision. Preview sessions are not stored.';

-- ---------------------------------------------------------------------------
-- Educational evidence
-- Corrections insert a new row and keep the original.
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.educational_evidence (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id text NOT NULL,
  family_id uuid NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  learner_id uuid NOT NULL REFERENCES public.children(id) ON DELETE RESTRICT,
  subject_id uuid REFERENCES public.subject(id) ON DELETE SET NULL,
  school_year_label text,
  lesson_id text,
  composition_id uuid REFERENCES public.interactive_lesson_compositions(id) ON DELETE SET NULL,
  revision_id uuid REFERENCES public.interactive_composition_revisions(id) ON DELETE SET NULL,
  composition_fingerprint text,
  activity_id text NOT NULL,
  capability text NOT NULL,
  evidence_type text NOT NULL,
  objective_refs text[] NOT NULL DEFAULT '{}',
  objective_scope text NOT NULL DEFAULT 'lesson_local'
    CHECK (objective_scope IN ('lesson_local', 'curriculum', 'unit', 'unresolved')),
  response text,
  evaluation jsonb NOT NULL DEFAULT '{}'::jsonb,
  provenance jsonb NOT NULL DEFAULT '{}'::jsonb,
  review_status text NOT NULL DEFAULT 'unreviewed'
    CHECK (review_status IN ('unreviewed', 'parent_reviewed', 'excluded', 'corrected')),
  original_evidence_id uuid REFERENCES public.educational_evidence(id) ON DELETE SET NULL,
  schema_version integer NOT NULL CHECK (schema_version > 0),
  shared boolean NOT NULL DEFAULT false,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (family_id, learner_id, client_id),
  CHECK (char_length(COALESCE(response, '')) <= 800),
  CHECK (pg_column_size(evaluation) <= 8192),
  CHECK (pg_column_size(provenance) <= 4096)
);

CREATE INDEX IF NOT EXISTS educational_evidence_learner_recorded_idx
  ON public.educational_evidence (family_id, learner_id, recorded_at DESC);

CREATE INDEX IF NOT EXISTS educational_evidence_lesson_idx
  ON public.educational_evidence (family_id, lesson_id, learner_id);

CREATE INDEX IF NOT EXISTS educational_evidence_revision_idx
  ON public.educational_evidence (revision_id, learner_id);

COMMENT ON TABLE public.educational_evidence IS
  'Objective-specific practice evidence. This table does not store grades, attendance, or mastery claims.';

-- ---------------------------------------------------------------------------
-- Recoverable multi-step educational writes
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.educational_write_operations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  family_id uuid NOT NULL REFERENCES public.family(id) ON DELETE CASCADE,
  operation_key text NOT NULL,
  operation_kind text NOT NULL,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'partial', 'succeeded', 'failed', 'uncertain')),
  subject_id uuid REFERENCES public.subject(id) ON DELETE SET NULL,
  lesson_id text,
  steps jsonb NOT NULL DEFAULT '[]'::jsonb,
  last_error text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (family_id, operation_key),
  CHECK (pg_column_size(steps) <= 32768)
);

CREATE INDEX IF NOT EXISTS educational_write_operations_family_status_idx
  ON public.educational_write_operations (family_id, status, updated_at DESC);

COMMENT ON TABLE public.educational_write_operations IS
  'Durable identity and step outcomes for multi-step educational writes. Retries reuse operation_key.';

-- ---------------------------------------------------------------------------
-- Integrity triggers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.interactive_touch_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.interactive_guard_composition_write()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT public.interactive_subject_in_family(NEW.family_id, NEW.subject_id) THEN
    RAISE EXCEPTION 'Subject does not belong to this family';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM unnest(NEW.learner_ids) AS learner_id
    WHERE NOT EXISTS (
      SELECT 1 FROM public.children c
      WHERE c.id = learner_id AND c.family_id = NEW.family_id
    )
  ) THEN
    RAISE EXCEPTION 'Learner does not belong to this family';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.interactive_guard_revision_immutability()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'Approved composition revisions are immutable';
END;
$$;

CREATE OR REPLACE FUNCTION public.interactive_guard_revision_family()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  parent_family uuid;
BEGIN
  SELECT family_id INTO parent_family
  FROM public.interactive_lesson_compositions
  WHERE id = NEW.composition_id;
  IF parent_family IS NULL OR parent_family <> NEW.family_id THEN
    RAISE EXCEPTION 'Revision family must match the composition family';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.interactive_guard_participation_write()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  revision_family uuid;
  revision_composition uuid;
BEGIN
  IF NOT public.interactive_can_access_learner(NEW.family_id, NEW.learner_id) THEN
    RAISE EXCEPTION 'Learner is not available to this account';
  END IF;
  SELECT family_id, composition_id
    INTO revision_family, revision_composition
  FROM public.interactive_composition_revisions
  WHERE id = NEW.revision_id;
  IF revision_family IS NULL
     OR revision_family <> NEW.family_id
     OR revision_composition <> NEW.composition_id THEN
    RAISE EXCEPTION 'Participation must stay bound to the experienced composition revision';
  END IF;
  IF TG_OP = 'UPDATE' AND (
    NEW.learner_id <> OLD.learner_id
    OR NEW.revision_id <> OLD.revision_id
    OR NEW.composition_id <> OLD.composition_id
    OR NEW.family_id <> OLD.family_id
  ) THEN
    RAISE EXCEPTION 'Participation identity cannot be reassigned';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.interactive_guard_evidence_write()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT public.interactive_subject_in_family(NEW.family_id, NEW.subject_id) THEN
    RAISE EXCEPTION 'Subject does not belong to this family';
  END IF;
  IF TG_OP = 'INSERT' AND NOT public.interactive_can_access_learner(NEW.family_id, NEW.learner_id) THEN
    RAISE EXCEPTION 'Learner is not available to this account';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF NEW.family_id <> OLD.family_id
       OR NEW.learner_id <> OLD.learner_id
       OR NEW.client_id <> OLD.client_id
       OR NEW.response IS DISTINCT FROM OLD.response
       OR NEW.evaluation IS DISTINCT FROM OLD.evaluation
       OR NEW.provenance IS DISTINCT FROM OLD.provenance
       OR NEW.activity_id <> OLD.activity_id
       OR NEW.capability <> OLD.capability
       OR NEW.evidence_type <> OLD.evidence_type
       OR NEW.recorded_at <> OLD.recorded_at THEN
      RAISE EXCEPTION 'Original evidence cannot be rewritten';
    END IF;
    IF NOT public.interactive_is_family_parent(NEW.family_id) THEN
      RAISE EXCEPTION 'Only a parent can review educational evidence';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS interactive_lesson_compositions_touch ON public.interactive_lesson_compositions;
CREATE TRIGGER interactive_lesson_compositions_touch
  BEFORE UPDATE ON public.interactive_lesson_compositions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_touch_updated_at();

DROP TRIGGER IF EXISTS interactive_lesson_compositions_guard ON public.interactive_lesson_compositions;
CREATE TRIGGER interactive_lesson_compositions_guard
  BEFORE INSERT OR UPDATE ON public.interactive_lesson_compositions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_guard_composition_write();

DROP TRIGGER IF EXISTS interactive_composition_revisions_family ON public.interactive_composition_revisions;
CREATE TRIGGER interactive_composition_revisions_family
  BEFORE INSERT ON public.interactive_composition_revisions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_guard_revision_family();

DROP TRIGGER IF EXISTS interactive_composition_revisions_immutable ON public.interactive_composition_revisions;
CREATE TRIGGER interactive_composition_revisions_immutable
  BEFORE UPDATE ON public.interactive_composition_revisions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_guard_revision_immutability();

DROP TRIGGER IF EXISTS learner_participation_sessions_touch ON public.learner_participation_sessions;
CREATE TRIGGER learner_participation_sessions_touch
  BEFORE UPDATE ON public.learner_participation_sessions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_touch_updated_at();

DROP TRIGGER IF EXISTS learner_participation_sessions_guard ON public.learner_participation_sessions;
CREATE TRIGGER learner_participation_sessions_guard
  BEFORE INSERT OR UPDATE ON public.learner_participation_sessions
  FOR EACH ROW EXECUTE FUNCTION public.interactive_guard_participation_write();

DROP TRIGGER IF EXISTS educational_evidence_guard ON public.educational_evidence;
CREATE TRIGGER educational_evidence_guard
  BEFORE INSERT OR UPDATE ON public.educational_evidence
  FOR EACH ROW EXECUTE FUNCTION public.interactive_guard_evidence_write();

DROP TRIGGER IF EXISTS educational_write_operations_touch ON public.educational_write_operations;
CREATE TRIGGER educational_write_operations_touch
  BEFORE UPDATE ON public.educational_write_operations
  FOR EACH ROW EXECUTE FUNCTION public.interactive_touch_updated_at();

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

ALTER TABLE public.interactive_lesson_compositions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.interactive_composition_revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.learner_participation_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.educational_evidence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.educational_write_operations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS interactive_lesson_compositions_select ON public.interactive_lesson_compositions;
CREATE POLICY interactive_lesson_compositions_select
  ON public.interactive_lesson_compositions
  FOR SELECT TO authenticated
  USING (public.is_family_member(family_id));

DROP POLICY IF EXISTS interactive_lesson_compositions_insert ON public.interactive_lesson_compositions;
CREATE POLICY interactive_lesson_compositions_insert
  ON public.interactive_lesson_compositions
  FOR INSERT TO authenticated
  WITH CHECK (
    public.interactive_is_family_parent(family_id)
    AND public.interactive_subject_in_family(family_id, subject_id)
  );

DROP POLICY IF EXISTS interactive_lesson_compositions_update ON public.interactive_lesson_compositions;
CREATE POLICY interactive_lesson_compositions_update
  ON public.interactive_lesson_compositions
  FOR UPDATE TO authenticated
  USING (public.interactive_is_family_parent(family_id))
  WITH CHECK (
    public.interactive_is_family_parent(family_id)
    AND public.interactive_subject_in_family(family_id, subject_id)
  );

DROP POLICY IF EXISTS interactive_composition_revisions_select ON public.interactive_composition_revisions;
CREATE POLICY interactive_composition_revisions_select
  ON public.interactive_composition_revisions
  FOR SELECT TO authenticated
  USING (public.is_family_member(family_id));

DROP POLICY IF EXISTS interactive_composition_revisions_insert ON public.interactive_composition_revisions;
CREATE POLICY interactive_composition_revisions_insert
  ON public.interactive_composition_revisions
  FOR INSERT TO authenticated
  WITH CHECK (public.interactive_is_family_parent(family_id));

DROP POLICY IF EXISTS learner_participation_sessions_select ON public.learner_participation_sessions;
CREATE POLICY learner_participation_sessions_select
  ON public.learner_participation_sessions
  FOR SELECT TO authenticated
  USING (public.interactive_can_access_learner(family_id, learner_id));

DROP POLICY IF EXISTS learner_participation_sessions_insert ON public.learner_participation_sessions;
CREATE POLICY learner_participation_sessions_insert
  ON public.learner_participation_sessions
  FOR INSERT TO authenticated
  WITH CHECK (public.interactive_can_access_learner(family_id, learner_id));

DROP POLICY IF EXISTS learner_participation_sessions_update ON public.learner_participation_sessions;
CREATE POLICY learner_participation_sessions_update
  ON public.learner_participation_sessions
  FOR UPDATE TO authenticated
  USING (public.interactive_can_access_learner(family_id, learner_id))
  WITH CHECK (public.interactive_can_access_learner(family_id, learner_id));

DROP POLICY IF EXISTS educational_evidence_select ON public.educational_evidence;
CREATE POLICY educational_evidence_select
  ON public.educational_evidence
  FOR SELECT TO authenticated
  USING (public.interactive_can_access_learner(family_id, learner_id));

DROP POLICY IF EXISTS educational_evidence_insert ON public.educational_evidence;
CREATE POLICY educational_evidence_insert
  ON public.educational_evidence
  FOR INSERT TO authenticated
  WITH CHECK (public.interactive_can_access_learner(family_id, learner_id));

DROP POLICY IF EXISTS educational_evidence_update ON public.educational_evidence;
CREATE POLICY educational_evidence_update
  ON public.educational_evidence
  FOR UPDATE TO authenticated
  USING (public.interactive_is_family_parent(family_id))
  WITH CHECK (public.interactive_is_family_parent(family_id));

DROP POLICY IF EXISTS educational_write_operations_select ON public.educational_write_operations;
CREATE POLICY educational_write_operations_select
  ON public.educational_write_operations
  FOR SELECT TO authenticated
  USING (public.interactive_is_family_parent(family_id));

DROP POLICY IF EXISTS educational_write_operations_insert ON public.educational_write_operations;
CREATE POLICY educational_write_operations_insert
  ON public.educational_write_operations
  FOR INSERT TO authenticated
  WITH CHECK (public.interactive_is_family_parent(family_id));

DROP POLICY IF EXISTS educational_write_operations_update ON public.educational_write_operations;
CREATE POLICY educational_write_operations_update
  ON public.educational_write_operations
  FOR UPDATE TO authenticated
  USING (public.interactive_is_family_parent(family_id))
  WITH CHECK (public.interactive_is_family_parent(family_id));

GRANT SELECT, INSERT, UPDATE ON public.interactive_lesson_compositions TO authenticated;
GRANT SELECT, INSERT ON public.interactive_composition_revisions TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.learner_participation_sessions TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.educational_evidence TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.educational_write_operations TO authenticated;

GRANT ALL ON public.interactive_lesson_compositions TO service_role;
GRANT ALL ON public.interactive_composition_revisions TO service_role;
GRANT ALL ON public.learner_participation_sessions TO service_role;
GRANT ALL ON public.educational_evidence TO service_role;
GRANT ALL ON public.educational_write_operations TO service_role;
