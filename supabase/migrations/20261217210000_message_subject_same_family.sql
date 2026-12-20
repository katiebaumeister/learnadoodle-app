-- A subject tag must belong to the same family as the message.
-- subject.id is the subject primary key. family_direct_messages.subject_id stores it.
-- Subject membership does not grant conversation access; SELECT policies are unchanged.

ALTER TABLE public.family_direct_messages
  ADD COLUMN IF NOT EXISTS subject_id uuid NULL REFERENCES public.subject (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS pinned_to_home boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS pinned_to_subject boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS expires_at timestamptz NULL;

CREATE INDEX IF NOT EXISTS family_direct_messages_subject_created_idx
  ON public.family_direct_messages (family_id, subject_id, created_at DESC)
  WHERE subject_id IS NOT NULL;

DROP POLICY IF EXISTS family_direct_messages_insert ON public.family_direct_messages;
CREATE POLICY family_direct_messages_insert ON public.family_direct_messages
  FOR INSERT
  WITH CHECK (
    public.is_family_member(family_id)
    AND sender_user_id = auth.uid()
    AND (
      subject_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.subject AS s
        WHERE s.id = family_direct_messages.subject_id
          AND s.family_id = family_direct_messages.family_id
      )
    )
  );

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
    AND (
      subject_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.subject AS s
        WHERE s.id = family_direct_messages.subject_id
          AND s.family_id = family_direct_messages.family_id
      )
    )
  );
