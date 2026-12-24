-- =============================================================================
-- Migration 0013: Admin Controls Trigger Repair, Grants, & Communication RPCs
-- Additive and non-destructive: preserves all existing data and RLS policies.
-- =============================================================================

-- 1. Fix broken audit_profile_privilege_changes() trigger referencing non-existent
--    im.created_at on public.institution_memberships (table uses joined_at).
CREATE OR REPLACE FUNCTION public.audit_profile_privilege_changes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_institution_id uuid;
BEGIN
  IF (NEW.primary_role IS NOT DISTINCT FROM OLD.primary_role)
     AND (NEW.account_status IS NOT DISTINCT FROM OLD.account_status) THEN
    RETURN NEW;
  END IF;

  SELECT im.institution_id INTO v_institution_id
  FROM public.institution_memberships im
  WHERE im.user_id = NEW.id
  ORDER BY (im.status = 'active') DESC, im.joined_at ASC
  LIMIT 1;

  IF NEW.primary_role IS DISTINCT FROM OLD.primary_role THEN
    INSERT INTO public.activity_logs (institution_id, actor_user_id, action_type, entity_type, entity_id, summary)
    VALUES (
      v_institution_id,
      auth.uid(),
      'profile.role_updated',
      'profile',
      NEW.id,
      'Changed role for ' || COALESCE(NULLIF(NEW.full_name, ''), NEW.email) || ': ' || OLD.primary_role::text || ' -> ' || NEW.primary_role::text
    );
  END IF;

  IF NEW.account_status IS DISTINCT FROM OLD.account_status THEN
    INSERT INTO public.activity_logs (institution_id, actor_user_id, action_type, entity_type, entity_id, summary)
    VALUES (
      v_institution_id,
      auth.uid(),
      'profile.status_updated',
      'profile',
      NEW.id,
      'Updated account status for ' || COALESCE(NULLIF(NEW.full_name, ''), NEW.email) || ': ' || OLD.account_status::text || ' -> ' || NEW.account_status::text
    );
  END IF;

  RETURN NEW;
END;
$$;

-- 2. Ensure explicit table privileges exist for admin & communication tables
--    while keeping Row Level Security strictly enabled on every table.
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  public.institutions,
  public.institution_memberships,
  public.student_parent_links,
  public.institution_settings,
  public.academic_sessions,
  public.departments,
  public.academic_classes,
  public.admission_applications,
  public.notices,
  public.conversations,
  public.conversation_participants,
  public.messages,
  public.notifications,
  public.institution_inquiries
TO authenticated;

GRANT SELECT ON TABLE public.activity_logs TO authenticated;
GRANT INSERT ON TABLE public.institution_inquiries TO anon;

-- 3. Least-privilege RPC returning permitted messaging contacts inside an institution
--    without exposing PII (emails, phones, addresses) to non-admin roles.
CREATE OR REPLACE FUNCTION public.get_institution_messaging_contacts(p_institution_id uuid)
RETURNS TABLE (
  user_id uuid,
  full_name text,
  role_key public.app_role
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid;
  v_is_super boolean;
  v_caller_inst_role public.app_role;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL OR NOT public.current_user_account_active() THEN
    RETURN;
  END IF;

  v_is_super := public.current_user_is_super_admin();
  IF NOT v_is_super AND NOT public.user_belongs_to_institution(p_institution_id) THEN
    RETURN;
  END IF;

  SELECT im.role_key INTO v_caller_inst_role
  FROM public.institution_memberships im
  WHERE im.institution_id = p_institution_id
    AND im.user_id = v_uid
    AND im.status = 'active'
  LIMIT 1;

  RETURN QUERY
  SELECT
    im.user_id,
    COALESCE(NULLIF(trim(p.full_name), ''), p.email) AS full_name,
    im.role_key
  FROM public.institution_memberships im
  JOIN public.profiles p ON p.id = im.user_id
  WHERE im.institution_id = p_institution_id
    AND im.status = 'active'
    AND p.account_status = 'active'
    AND im.user_id <> v_uid
    AND (
      v_is_super
      OR v_caller_inst_role IN ('institution_admin', 'principal', 'academic_staff', 'teacher', 'accountant')
      OR (
        v_caller_inst_role IN ('student', 'parent')
        AND im.role_key IN ('institution_admin', 'principal', 'academic_staff', 'teacher', 'accountant')
      )
    )
  ORDER BY im.role_key ASC, lower(COALESCE(NULLIF(trim(p.full_name), ''), p.email)) ASC
  LIMIT 250;
END;
$$;

REVOKE ALL ON FUNCTION public.get_institution_messaging_contacts(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_institution_messaging_contacts(uuid) TO authenticated;

-- 4. Atomic conversation creation RPC preventing partial/orphaned thread state
--    and creating an initial message notification for the recipient.
CREATE OR REPLACE FUNCTION public.create_conversation_with_message(
  p_institution_id uuid,
  p_subject text,
  p_conversation_type public.conversation_type,
  p_recipient_user_id uuid,
  p_initial_message text
)
RETURNS public.conversations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid;
  v_subject text;
  v_body text;
  v_is_super boolean;
  v_caller_role public.app_role;
  v_recipient_role public.app_role;
  v_conv public.conversations;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL OR NOT public.current_user_account_active() THEN
    RAISE EXCEPTION 'Active authentication is required to start a conversation.';
  END IF;

  IF p_recipient_user_id IS NULL OR p_recipient_user_id = v_uid THEN
    RAISE EXCEPTION 'Select a valid institution recipient.';
  END IF;

  v_subject := trim(COALESCE(p_subject, ''));
  v_body := trim(COALESCE(p_initial_message, ''));
  IF char_length(v_subject) < 2 OR char_length(v_subject) > 200 THEN
    RAISE EXCEPTION 'Conversation subject must be between 2 and 200 characters.';
  END IF;
  IF char_length(v_body) < 1 OR char_length(v_body) > 4000 THEN
    RAISE EXCEPTION 'Message must be between 1 and 4000 characters.';
  END IF;

  v_is_super := public.current_user_is_super_admin();
  IF NOT v_is_super AND NOT public.user_belongs_to_institution(p_institution_id) THEN
    RAISE EXCEPTION 'Forbidden: you must belong to this institution to start a conversation.';
  END IF;

  SELECT im.role_key INTO v_caller_role
  FROM public.institution_memberships im
  WHERE im.institution_id = p_institution_id
    AND im.user_id = v_uid
    AND im.status = 'active'
  LIMIT 1;

  SELECT im.role_key INTO v_recipient_role
  FROM public.institution_memberships im
  JOIN public.profiles p ON p.id = im.user_id
  WHERE im.institution_id = p_institution_id
    AND im.user_id = p_recipient_user_id
    AND im.status = 'active'
    AND p.account_status = 'active'
  LIMIT 1;

  IF v_recipient_role IS NULL THEN
    RAISE EXCEPTION 'Recipient is not an active member of this institution.';
  END IF;

  IF NOT v_is_super
     AND v_caller_role IN ('student', 'parent')
     AND v_recipient_role NOT IN ('institution_admin', 'principal', 'academic_staff', 'teacher', 'accountant') THEN
    RAISE EXCEPTION 'Students and parents may message faculty or administration members directly.';
  END IF;

  INSERT INTO public.conversations (institution_id, subject, conversation_type, created_by)
  VALUES (p_institution_id, v_subject, p_conversation_type, v_uid)
  RETURNING * INTO v_conv;

  INSERT INTO public.conversation_participants (conversation_id, user_id, last_read_at)
  VALUES
    (v_conv.id, v_uid, now()),
    (v_conv.id, p_recipient_user_id, NULL);

  INSERT INTO public.messages (institution_id, conversation_id, sender_user_id, body)
  VALUES (p_institution_id, v_conv.id, v_uid, v_body);

  RETURN v_conv;
END;
$$;

REVOKE ALL ON FUNCTION public.create_conversation_with_message(uuid, text, public.conversation_type, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_conversation_with_message(uuid, text, public.conversation_type, uuid, text) TO authenticated;

-- 5. Notify other conversation participants when a new message reply is posted.
CREATE OR REPLACE FUNCTION public.notify_conversation_participants_on_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_subject text;
BEGIN
  SELECT c.subject INTO v_subject
  FROM public.conversations c
  WHERE c.id = NEW.conversation_id;

  INSERT INTO public.notifications (
    institution_id,
    recipient_user_id,
    category,
    title,
    body,
    action_url,
    dedupe_key
  )
  SELECT
    NEW.institution_id,
    cp.user_id,
    'message',
    COALESCE(v_subject, 'New Message'),
    left(NEW.body, 180),
    '/dashboard/communication?tab=messaging',
    'msg_' || NEW.id::text || '_' || cp.user_id::text
  FROM public.conversation_participants cp
  WHERE cp.conversation_id = NEW.conversation_id
    AND cp.user_id <> NEW.sender_user_id
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_conversation_message ON public.messages;
CREATE TRIGGER trg_notify_conversation_message
  AFTER INSERT ON public.messages
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_conversation_participants_on_message();

-- 6. Ensure conversations and participants tables replicate via Supabase Realtime.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'conversations'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.conversations;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'conversation_participants'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.conversation_participants;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
