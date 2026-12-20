-- Backfill subject.schedule_settings from academic_year_plan blocks for subjects
-- that still have empty schedule_settings after the column was added.
-- Safe to re-run: only updates rows where schedule_settings is {} / null-ish empty.

WITH plan_blocks AS (
  SELECT
    (block ->> 'subject_id')::uuid AS subject_id,
    block,
    ayp.updated_at,
    ROW_NUMBER() OVER (
      PARTITION BY (block ->> 'subject_id')
      ORDER BY ayp.updated_at DESC NULLS LAST
    ) AS rn
  FROM public.academic_year_plan ayp
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE
      WHEN jsonb_typeof(ayp.blocks) = 'array' THEN ayp.blocks
      ELSE '[]'::jsonb
    END
  ) AS block
  WHERE block ? 'subject_id'
    AND NULLIF(block ->> 'subject_id', '') IS NOT NULL
),
canonical AS (
  SELECT
    subject_id,
    jsonb_strip_nulls(
      jsonb_build_object(
        'weekdays', COALESCE(block -> 'weekdays', '[]'::jsonb),
        'startTime', NULLIF(block ->> 'start_time', ''),
        'durationMinutes',
          CASE
            WHEN (block ->> 'start_time') ~ '^\d{1,2}:\d{2}'
              AND (block ->> 'end_time') ~ '^\d{1,2}:\d{2}'
            THEN to_jsonb(
              GREATEST(
                1,
                (
                  (split_part(block ->> 'end_time', ':', 1)::int * 60
                    + split_part(block ->> 'end_time', ':', 2)::int)
                  - (split_part(block ->> 'start_time', ':', 1)::int * 60
                    + split_part(block ->> 'start_time', ':', 2)::int)
                )
              )::text
            )
            ELSE NULL
          END,
        'startDate', NULLIF(COALESCE(block ->> 'schedule_start_date', block ->> 'start_date'), ''),
        'endDate', NULLIF(COALESCE(block ->> 'schedule_end_date', block ->> 'end_date'), '')
      )
    ) AS schedule_settings
  FROM plan_blocks
  WHERE rn = 1
)
UPDATE public.subject s
SET schedule_settings = c.schedule_settings
FROM canonical c
WHERE s.id = c.subject_id
  AND (
    s.schedule_settings IS NULL
    OR s.schedule_settings = '{}'::jsonb
    OR (
      jsonb_typeof(s.schedule_settings) = 'object'
      AND s.schedule_settings = '{}'::jsonb
    )
  )
  AND c.schedule_settings IS NOT NULL
  AND c.schedule_settings <> '{}'::jsonb;
