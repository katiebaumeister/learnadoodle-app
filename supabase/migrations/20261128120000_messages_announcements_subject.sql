-- Merge Bulletin Board into Messages: announcements + subject context + pins.

ALTER TABLE public.family_direct_messages
  ADD COLUMN IF NOT EXISTS subject_id uuid NULL REFERENCES public.subject (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS pinned_to_home boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS pinned_to_subject boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS expires_at timestamptz NULL,
  ADD COLUMN IF NOT EXISTS legacy_bulletin_post_id uuid NULL;

ALTER TABLE public.family_direct_messages
  DROP CONSTRAINT IF EXISTS family_direct_messages_message_kind_check;

ALTER TABLE public.family_direct_messages
  ADD CONSTRAINT family_direct_messages_message_kind_check
  CHECK (message_kind IN ('text', 'reminder', 'announcement'));

ALTER TABLE public.family_direct_messages
  DROP CONSTRAINT IF EXISTS family_direct_messages_reminder_fields_check;

ALTER TABLE public.family_direct_messages
  ADD CONSTRAINT family_direct_messages_reminder_fields_check
  CHECK (
    (
      message_kind IN ('text', 'announcement')
      AND reminder_status IS NULL
      AND reminder_due_at IS NULL
      AND reminder_completed_at IS NULL
    )
    OR (
      message_kind = 'reminder'
      AND reminder_status IS NOT NULL
      AND reminder_due_at IS NOT NULL
    )
  );

CREATE UNIQUE INDEX IF NOT EXISTS family_direct_messages_legacy_bulletin_uidx
  ON public.family_direct_messages (legacy_bulletin_post_id)
  WHERE legacy_bulletin_post_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS family_direct_messages_subject_created_idx
  ON public.family_direct_messages (family_id, subject_id, created_at DESC)
  WHERE subject_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS family_direct_messages_pinned_home_idx
  ON public.family_direct_messages (family_id, created_at DESC)
  WHERE pinned_to_home = true;

CREATE INDEX IF NOT EXISTS family_direct_messages_pinned_subject_idx
  ON public.family_direct_messages (family_id, subject_id, created_at DESC)
  WHERE pinned_to_subject = true AND subject_id IS NOT NULL;

COMMENT ON COLUMN public.family_direct_messages.message_kind IS
  'text = ordinary message; reminder = actionable dated nudge; announcement = important info that can be surfaced outside the conversation.';

COMMENT ON COLUMN public.family_direct_messages.subject_id IS
  'Optional subject context. Does not grant conversation access by itself.';

COMMENT ON COLUMN public.family_direct_messages.pinned_to_home IS
  'When true, surface on Home while not expired.';

COMMENT ON COLUMN public.family_direct_messages.pinned_to_subject IS
  'When true and subject_id set, surface in that subject Overview.';

COMMENT ON COLUMN public.family_direct_messages.expires_at IS
  'Optional. Null means no expiration. Announcements do not require an expiration.';

COMMENT ON COLUMN public.family_direct_messages.legacy_bulletin_post_id IS
  'Source family_bulletin_posts.id when migrated; prevents double import.';

-- Authors can edit/delete their own messages (so edits propagate to every surface).
GRANT SELECT, INSERT, UPDATE, DELETE ON public.family_direct_messages TO authenticated;

DROP POLICY IF EXISTS family_direct_messages_update ON public.family_direct_messages;
CREATE POLICY family_direct_messages_update ON public.family_direct_messages
  FOR UPDATE
  USING (
    public.is_family_member(family_id)
    AND sender_user_id = auth.uid()
  )
  WITH CHECK (
    public.is_family_member(family_id)
    AND sender_user_id = auth.uid()
  );

DROP POLICY IF EXISTS family_direct_messages_delete ON public.family_direct_messages;
CREATE POLICY family_direct_messages_delete ON public.family_direct_messages
  FOR DELETE
  USING (
    public.is_family_member(family_id)
    AND (
      sender_user_id = auth.uid()
      OR EXISTS (
        SELECT 1
        FROM public.family_members AS fm
        WHERE fm.family_id = family_direct_messages.family_id
          AND fm.user_id = auth.uid()
          AND lower(TRIM(COALESCE(fm.member_role, ''))) IN ('parent', 'owner', 'admin')
      )
    )
  );

-- Migrate user bulletin posts into messages (skip system welcome seeds).
-- Insert threads directly (do not call upsert_family_dm_thread — it requires auth.uid()).
DO $$
DECLARE
  r record;
  v_thread_id uuid;
  v_material_id uuid;
  v_member_user_ids uuid[];
  v_member_child_ids uuid[];
  v_thread_key text;
  v_display_name text;
  v_member_count int;
BEGIN
  FOR r IN
    SELECT
      p.id,
      p.family_id,
      p.author_user_id,
      p.body,
      p.subject_id,
      p.visibility,
      p.audience_user_ids,
      p.audience_child_ids,
      p.created_at,
      p.updated_at,
      p.source,
      p.system_kind
    FROM public.family_bulletin_posts p
    WHERE COALESCE(p.system_kind, '') = ''
       OR p.system_kind NOT IN ('home_getting_started', 'subject_getting_started')
  LOOP
    IF EXISTS (
      SELECT 1
      FROM public.family_direct_messages m
      WHERE m.legacy_bulletin_post_id = r.id
    ) THEN
      CONTINUE;
    END IF;

    SELECT bpm.material_id
    INTO v_material_id
    FROM public.family_bulletin_post_materials bpm
    WHERE bpm.post_id = r.id
    ORDER BY bpm.sort_order ASC, bpm.created_at ASC
    LIMIT 1;

    -- Preserve private audience as Notes to Self.
    IF r.visibility = 'self'
       OR (
         r.visibility = 'selected'
         AND COALESCE(cardinality(r.audience_user_ids), 0) = 0
         AND COALESCE(cardinality(r.audience_child_ids), 0) = 0
       )
    THEN
      INSERT INTO public.family_direct_messages (
        family_id,
        sender_user_id,
        recipient_user_id,
        body,
        created_at,
        message_kind,
        subject_id,
        pinned_to_home,
        pinned_to_subject,
        material_id,
        legacy_bulletin_post_id
      ) VALUES (
        r.family_id,
        r.author_user_id,
        r.author_user_id,
        r.body,
        r.created_at,
        'announcement',
        r.subject_id,
        r.subject_id IS NULL,
        r.subject_id IS NOT NULL,
        v_material_id,
        r.id
      );
      CONTINUE;
    END IF;

    IF r.visibility = 'selected' THEN
      v_member_user_ids := ARRAY(
        SELECT DISTINCT x
        FROM unnest(COALESCE(r.audience_user_ids, '{}'::uuid[]) || ARRAY[r.author_user_id]) AS x
        WHERE x IS NOT NULL
      );
      v_member_child_ids := ARRAY(
        SELECT DISTINCT x
        FROM unnest(COALESCE(r.audience_child_ids, '{}'::uuid[])) AS x
        WHERE x IS NOT NULL
      );
      v_thread_key := 'bulletin:' || r.id::text;
      v_display_name := 'Announcement';
    ELSE
      -- visibility = all → family-wide thread (preserve audience = whole family)
      SELECT ARRAY_AGG(DISTINCT fm.user_id) FILTER (WHERE fm.user_id IS NOT NULL)
      INTO v_member_user_ids
      FROM public.family_members fm
      WHERE fm.family_id = r.family_id;

      SELECT ARRAY_AGG(DISTINCT c.id)
      INTO v_member_child_ids
      FROM public.children c
      WHERE c.family_id = r.family_id
        AND COALESCE(c.archived, false) = false;

      v_member_user_ids := COALESCE(v_member_user_ids, ARRAY[]::uuid[]);
      v_member_child_ids := COALESCE(v_member_child_ids, ARRAY[]::uuid[]);
      IF NOT (r.author_user_id = ANY (v_member_user_ids)) THEN
        v_member_user_ids := v_member_user_ids || ARRAY[r.author_user_id];
      END IF;
      v_thread_key := 'family:all';
      v_display_name := 'Family';
    END IF;

    v_member_count := COALESCE(cardinality(v_member_user_ids), 0)
      + COALESCE(cardinality(v_member_child_ids), 0);

    -- Group threads need ≥2 members; otherwise keep as Notes to Self for the author.
    IF v_member_count < 2 THEN
      INSERT INTO public.family_direct_messages (
        family_id,
        sender_user_id,
        recipient_user_id,
        body,
        created_at,
        message_kind,
        subject_id,
        pinned_to_home,
        pinned_to_subject,
        material_id,
        legacy_bulletin_post_id
      ) VALUES (
        r.family_id,
        r.author_user_id,
        r.author_user_id,
        r.body,
        r.created_at,
        'announcement',
        r.subject_id,
        r.subject_id IS NULL,
        r.subject_id IS NOT NULL,
        v_material_id,
        r.id
      );
      CONTINUE;
    END IF;

    INSERT INTO public.family_dm_threads (
      family_id,
      thread_key,
      display_name,
      member_child_ids,
      member_user_ids
    )
    VALUES (
      r.family_id,
      v_thread_key,
      v_display_name,
      v_member_child_ids,
      v_member_user_ids
    )
    ON CONFLICT (family_id, thread_key) DO UPDATE
    SET
      display_name = EXCLUDED.display_name,
      member_child_ids = EXCLUDED.member_child_ids,
      member_user_ids = EXCLUDED.member_user_ids
    RETURNING id INTO v_thread_id;

    INSERT INTO public.family_direct_messages (
      family_id,
      sender_user_id,
      thread_id,
      body,
      created_at,
      message_kind,
      subject_id,
      pinned_to_home,
      pinned_to_subject,
      material_id,
      legacy_bulletin_post_id
    ) VALUES (
      r.family_id,
      r.author_user_id,
      v_thread_id,
      r.body,
      r.created_at,
      'announcement',
      r.subject_id,
      r.subject_id IS NULL,
      r.subject_id IS NOT NULL,
      v_material_id,
      r.id
    );
  END LOOP;
END $$;
