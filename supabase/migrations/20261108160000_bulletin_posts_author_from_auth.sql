-- Bulletin inserts were failing RLS when clients omitted author_user_id or
-- sent a stale id. Always stamp author from the JWT before WITH CHECK runs.

CREATE OR REPLACE FUNCTION public.family_bulletin_posts_set_author()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Authenticated clients: always stamp author from JWT (fixes omitted/stale author ids).
  IF auth.uid() IS NOT NULL THEN
    NEW.author_user_id := auth.uid();
  ELSIF NEW.author_user_id IS NULL THEN
    RAISE EXCEPTION 'author_user_id is required';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS family_bulletin_posts_set_author ON public.family_bulletin_posts;
CREATE TRIGGER family_bulletin_posts_set_author
  BEFORE INSERT ON public.family_bulletin_posts
  FOR EACH ROW
  EXECUTE FUNCTION public.family_bulletin_posts_set_author();

DROP POLICY IF EXISTS family_bulletin_posts_insert ON public.family_bulletin_posts;
CREATE POLICY family_bulletin_posts_insert ON public.family_bulletin_posts
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_family_member(family_id)
    AND author_user_id = auth.uid()
    AND (
      visibility <> 'selected'
      OR cardinality(COALESCE(audience_user_ids, '{}'::uuid[])) > 0
      OR cardinality(COALESCE(audience_child_ids, '{}'::uuid[])) > 0
    )
  );

GRANT INSERT ON public.family_bulletin_posts TO authenticated;
