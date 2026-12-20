-- Marking attendance only changes event status (and attendance rows).
-- Overlap checks must not reject that update when the schedule itself did not change,
-- and a failed attendance-row upsert must not roll back the status change.

CREATE OR REPLACE FUNCTION public.check_event_overlap()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  new_child_ids uuid[] := COALESCE(NEW.child_ids, ARRAY[]::uuid[]);
BEGIN
  IF NEW.deleted_at IS NOT NULL
     OR COALESCE(NEW.status, '') = 'canceled'
     OR COALESCE(NEW.is_backlog, false) = true
     OR COALESCE(NEW.is_flexible, false) = true THEN
    RETURN NEW;
  END IF;

  -- Status, title, and description edits are not schedule changes.
  IF TG_OP = 'UPDATE'
     AND NEW.start_ts IS NOT DISTINCT FROM OLD.start_ts
     AND NEW.end_ts IS NOT DISTINCT FROM OLD.end_ts
     AND NEW.child_id IS NOT DISTINCT FROM OLD.child_id
     AND NEW.child_ids IS NOT DISTINCT FROM OLD.child_ids
     AND NEW.is_flexible IS NOT DISTINCT FROM OLD.is_flexible
     AND NEW.is_backlog IS NOT DISTINCT FROM OLD.is_backlog
     AND NEW.deleted_at IS NOT DISTINCT FROM OLD.deleted_at THEN
    RETURN NEW;
  END IF;

  IF NEW.start_ts IS NULL OR NEW.end_ts IS NULL OR NEW.end_ts <= NEW.start_ts THEN
    RETURN NEW;
  END IF;

  IF NEW.child_id IS NOT NULL AND NOT (NEW.child_id = ANY(new_child_ids)) THEN
    new_child_ids := array_append(new_child_ids, NEW.child_id);
  END IF;

  IF array_length(new_child_ids, 1) IS NULL THEN
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.events existing
    WHERE existing.family_id = NEW.family_id
      AND existing.deleted_at IS NULL
      AND COALESCE(existing.status, '') <> 'canceled'
      AND COALESCE(existing.is_backlog, false) = false
      AND COALESCE(existing.is_flexible, false) = false
      AND existing.id <> NEW.id
      AND NEW.start_ts < existing.end_ts
      AND NEW.end_ts > existing.start_ts
      AND (
        (existing.child_id IS NOT NULL AND existing.child_id = ANY(new_child_ids))
        OR (NEW.child_id IS NOT NULL AND existing.child_ids IS NOT NULL AND NEW.child_id = ANY(existing.child_ids))
        OR (existing.child_ids IS NOT NULL AND existing.child_ids && new_child_ids)
        OR (existing.child_id IS NOT NULL AND NEW.child_id IS NOT NULL AND existing.child_id = NEW.child_id)
      )
  ) THEN
    RAISE EXCEPTION 'Event overlaps with existing event for child: %', COALESCE(NEW.child_id::text, 'unknown');
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public._attendance_upsert_from_event()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  _date DATE;
  _mins INT;
  _cap INT := 24 * 60;
  _has_day_date BOOLEAN;
  _child_id UUID;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'attendance_records' AND column_name = 'day_date'
  ) INTO _has_day_date;

  IF (TG_OP = 'UPDATE' AND NEW.status = 'done' AND (OLD.status IS DISTINCT FROM 'done')) OR
     (TG_OP = 'INSERT' AND NEW.status = 'done') THEN
    _date := (NEW.start_ts AT TIME ZONE 'UTC')::DATE;
    _mins := GREATEST(0, CAST(EXTRACT(EPOCH FROM (NEW.end_ts - NEW.start_ts)) / 60 AS INT));
    _child_id := NEW.child_id;
    IF _child_id IS NULL AND NEW.child_ids IS NOT NULL AND array_length(NEW.child_ids, 1) > 0 THEN
      _child_id := NEW.child_ids[1];
    END IF;

    IF _child_id IS NOT NULL THEN
      BEGIN
        IF _has_day_date THEN
          INSERT INTO public.attendance_records (family_id, child_id, event_id, day_date, minutes, status)
          VALUES (NEW.family_id, _child_id, NEW.id, _date, LEAST(_mins, _cap), 'present')
          ON CONFLICT (event_id, child_id) WHERE event_id IS NOT NULL DO UPDATE
            SET minutes = LEAST(COALESCE(public.attendance_records.minutes, 0) + EXCLUDED.minutes, _cap),
                status = CASE WHEN EXCLUDED.minutes > 0 THEN 'present' ELSE public.attendance_records.status END;
        ELSE
          INSERT INTO public.attendance_records (family_id, child_id, date, status, minutes_present, source)
          VALUES (NEW.family_id, _child_id, _date, 'present', LEAST(_mins, _cap), 'event')
          ON CONFLICT (child_id, date) DO UPDATE
            SET minutes_present = LEAST(COALESCE(public.attendance_records.minutes_present, 0) + EXCLUDED.minutes_present, _cap),
                status = CASE WHEN EXCLUDED.minutes_present > 0 THEN 'present' ELSE public.attendance_records.status END
            WHERE public.attendance_records.family_id = NEW.family_id;
        END IF;
      EXCEPTION WHEN OTHERS THEN
        -- Keep the event status change even if this schema's attendance upsert cannot run.
        NULL;
      END;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
