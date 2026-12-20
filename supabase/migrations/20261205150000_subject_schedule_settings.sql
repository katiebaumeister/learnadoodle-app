-- Per-subject learning schedule (term window + optional recurring days/times).
-- App code has written schedule_settings for a while; this column was never migrated,
-- so saves silently fell back and the Subject settings modal re-hydrated school-year defaults.

ALTER TABLE public.subject
  ADD COLUMN IF NOT EXISTS schedule_settings jsonb NOT NULL DEFAULT '{}'::jsonb;

COMMENT ON COLUMN public.subject.schedule_settings IS
  'Subject schedule: weekdays[], startTime, durationMinutes, startDate, endDate. Empty object means unset; do not treat planner defaults as persisted.';
