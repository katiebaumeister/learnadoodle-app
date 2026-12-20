-- Per-student assessment results.
-- Adds columns and allows one outcome per student on a shared event.
-- Does not read or rewrite events.grade. Legacy values stay as they are,
-- because that column has been used for both points possible and a score.

ALTER TABLE public.event_outcomes
  ADD COLUMN IF NOT EXISTS points_earned numeric,
  ADD COLUMN IF NOT EXISTS points_possible numeric,
  ADD COLUMN IF NOT EXISTS status text,
  ADD COLUMN IF NOT EXISTS category_id text,
  ADD COLUMN IF NOT EXISTS assignment_id uuid;

COMMENT ON COLUMN public.event_outcomes.points_earned IS
  'Points awarded to this student. Null when the result is qualitative.';
COMMENT ON COLUMN public.event_outcomes.points_possible IS
  'Points possible for this student result. Does not replace assessment metadata on the event.';
COMMENT ON COLUMN public.event_outcomes.grade IS
  'Human-readable result for this student, such as A-, 92%, or Pass.';
COMMENT ON COLUMN public.event_outcomes.status IS
  'graded, awaiting_review, or ungraded.';
COMMENT ON COLUMN public.event_outcomes.category_id IS
  'grading_settings category id used for weighted subjects.';
COMMENT ON COLUMN public.event_outcomes.assignment_id IS
  'Matching assignments row for this student, when the result came from a submission.';

DROP INDEX IF EXISTS public.event_outcomes_event_unique;

CREATE UNIQUE INDEX IF NOT EXISTS event_outcomes_event_child_unique
  ON public.event_outcomes (event_id, child_id);
