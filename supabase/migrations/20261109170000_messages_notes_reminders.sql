-- Notes to Self + reminder message type for family_direct_messages.

ALTER TABLE public.family_direct_messages
  ADD COLUMN IF NOT EXISTS message_kind text NOT NULL DEFAULT 'text',
  ADD COLUMN IF NOT EXISTS reminder_status text NULL,
  ADD COLUMN IF NOT EXISTS reminder_due_at timestamptz NULL,
  ADD COLUMN IF NOT EXISTS reminder_completed_at timestamptz NULL;

ALTER TABLE public.family_direct_messages
  DROP CONSTRAINT IF EXISTS family_direct_messages_message_kind_check;

ALTER TABLE public.family_direct_messages
  ADD CONSTRAINT family_direct_messages_message_kind_check
  CHECK (message_kind IN ('text', 'reminder'));

ALTER TABLE public.family_direct_messages
  DROP CONSTRAINT IF EXISTS family_direct_messages_reminder_status_check;

ALTER TABLE public.family_direct_messages
  ADD CONSTRAINT family_direct_messages_reminder_status_check
  CHECK (
    reminder_status IS NULL
    OR reminder_status IN ('pending', 'done')
  );

ALTER TABLE public.family_direct_messages
  DROP CONSTRAINT IF EXISTS family_direct_messages_reminder_fields_check;

ALTER TABLE public.family_direct_messages
  ADD CONSTRAINT family_direct_messages_reminder_fields_check
  CHECK (
    (
      message_kind = 'text'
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

COMMENT ON COLUMN public.family_direct_messages.message_kind IS
  'text = ordinary message; reminder = scheduled nudge that stays in conversation history.';

COMMENT ON COLUMN public.family_direct_messages.reminder_status IS
  'pending or done. Overdue is derived when pending and reminder_due_at < now().';

CREATE INDEX IF NOT EXISTS family_direct_messages_reminder_due_idx
  ON public.family_direct_messages (family_id, reminder_due_at)
  WHERE message_kind = 'reminder' AND reminder_status = 'pending';

-- Notes to Self: messages where sender = recipient user are private to that account.
DROP POLICY IF EXISTS family_direct_messages_select ON public.family_direct_messages;
CREATE POLICY family_direct_messages_select ON public.family_direct_messages
  FOR SELECT
  USING (
    public.is_family_member(family_id)
    AND (
      -- Notes to Self: only the owner can see.
      (
        recipient_user_id IS NOT NULL
        AND sender_user_id = recipient_user_id
        AND sender_user_id = auth.uid()
      )
      OR (
        NOT (
          recipient_user_id IS NOT NULL
          AND sender_user_id = recipient_user_id
        )
        AND (
          sender_user_id = auth.uid()
          OR recipient_user_id = auth.uid()
          OR (
            recipient_child_id IS NOT NULL
            AND EXISTS (
              SELECT 1
              FROM public.family_members AS fm
              WHERE fm.family_id = family_direct_messages.family_id
                AND fm.user_id = auth.uid()
                AND (
                  fm.child_id = family_direct_messages.recipient_child_id
                  OR family_direct_messages.recipient_child_id = ANY (COALESCE(fm.child_scope, ARRAY[]::uuid[]))
                  OR lower(TRIM(COALESCE(fm.member_role, ''))) IN ('parent', 'owner', 'admin')
                )
            )
          )
          OR (
            thread_id IS NOT NULL
            AND EXISTS (
              SELECT 1
              FROM public.family_dm_threads AS t
              WHERE t.id = family_direct_messages.thread_id
                AND t.family_id = family_direct_messages.family_id
                AND (
                  auth.uid() = ANY (COALESCE(t.member_user_ids, ARRAY[]::uuid[]))
                  OR EXISTS (
                    SELECT 1
                    FROM public.family_members AS fm
                    WHERE fm.family_id = t.family_id
                      AND fm.user_id = auth.uid()
                      AND (
                        lower(TRIM(COALESCE(fm.member_role, ''))) IN ('parent', 'owner', 'admin')
                        OR fm.child_id = ANY (COALESCE(t.member_child_ids, ARRAY[]::uuid[]))
                        OR EXISTS (
                          SELECT 1
                          FROM unnest(COALESCE(t.member_child_ids, ARRAY[]::uuid[])) AS cid(id)
                          WHERE cid.id = ANY (COALESCE(fm.child_scope, ARRAY[]::uuid[]))
                        )
                      )
                  )
                )
            )
          )
        )
      )
    )
  );

CREATE OR REPLACE FUNCTION public.set_family_dm_reminder_status(
  p_message_id uuid,
  p_status text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.family_direct_messages%ROWTYPE;
BEGIN
  IF v_uid IS NULL OR p_message_id IS NULL THEN
    RETURN false;
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('pending', 'done') THEN
    RAISE EXCEPTION 'Invalid reminder status';
  END IF;

  SELECT * INTO v_row
  FROM public.family_direct_messages
  WHERE id = p_message_id;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF v_row.message_kind <> 'reminder' THEN
    RAISE EXCEPTION 'Message is not a reminder';
  END IF;

  IF NOT public.is_family_member(v_row.family_id) THEN
    RAISE EXCEPTION 'Not a family member';
  END IF;

  -- Sender, direct recipient, or notes-to-self owner can toggle.
  IF v_row.sender_user_id <> v_uid
     AND COALESCE(v_row.recipient_user_id, '00000000-0000-0000-0000-000000000000'::uuid) <> v_uid
     AND NOT (
       v_row.recipient_child_id IS NOT NULL
       AND EXISTS (
         SELECT 1
         FROM public.family_members AS fm
         WHERE fm.user_id = v_uid
           AND fm.family_id = v_row.family_id
           AND (
             fm.child_id = v_row.recipient_child_id
             OR v_row.recipient_child_id = ANY (COALESCE(fm.child_scope, ARRAY[]::uuid[]))
             OR lower(TRIM(COALESCE(fm.member_role, ''))) IN ('parent', 'owner', 'admin')
           )
       )
     )
  THEN
    RAISE EXCEPTION 'Not allowed to update this reminder';
  END IF;

  UPDATE public.family_direct_messages
  SET
    reminder_status = p_status,
    reminder_completed_at = CASE WHEN p_status = 'done' THEN now() ELSE NULL END
  WHERE id = p_message_id;

  RETURN true;
END;
$$;

COMMENT ON FUNCTION public.set_family_dm_reminder_status(uuid, text) IS
  'Mark a reminder message pending or done for an authorized family member.';

GRANT EXECUTE ON FUNCTION public.set_family_dm_reminder_status(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_family_dm_reminder_status(uuid, text) TO service_role;
