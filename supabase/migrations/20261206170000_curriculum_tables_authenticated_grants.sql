-- Parents schedule Unit Studies from the phone app, which inserts curriculum_units
-- and curriculum_lessons as the signed-in user. RLS already limits those rows to
-- family members, but only service_role had table privileges. PostgREST then
-- returns "permission denied for table curriculum_units" before RLS runs.

DO $$
BEGIN
  IF to_regclass('public.curriculum_units') IS NOT NULL THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.curriculum_units TO authenticated;
  END IF;

  IF to_regclass('public.curriculum_lessons') IS NOT NULL THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.curriculum_lessons TO authenticated;
  END IF;

  IF to_regclass('public.curriculum_pacing') IS NOT NULL THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.curriculum_pacing TO authenticated;
  END IF;
END $$;
