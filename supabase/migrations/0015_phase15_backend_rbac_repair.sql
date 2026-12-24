-- =============================================================================
-- Migration 0015: Phase 15 Backend RBAC, Grants, LMS, Institution & Comm Repair
-- Additive, idempotent, and non-destructive. Keeps Row Level Security enabled on
-- every table and preserves payment_gateway_configs permanent lockdown (0011).
-- Does NOT modify any user accounts, roles, or existing application data.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Explicit least-privilege table GRANTs for Phase 04, 05, 06 & safe Phase 07
--    tables (RLS remains enabled and enforces row-level authorization).
--    NOTE: public.payment_gateway_configs remains intentionally REVOKED.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_table text;
  v_tables text[] := ARRAY[
    -- Phase 04: Academic Management
    'class_sections',
    'subjects',
    'class_subjects',
    'admission_applications',
    'student_enrollments',
    'attendance_records',
    'timetable_periods',
    'timetable_entries',
    -- Phase 05: Learning Management System (LMS)
    'lms_courses',
    'lms_course_enrollments',
    'lms_modules',
    'lms_chapters',
    'lms_lessons',
    'lms_resources',
    'lms_lesson_progress',
    'lms_assignments',
    'lms_assignment_submissions',
    'lms_discussions',
    -- Phase 06: Examinations & Grading
    'grading_configs',
    'grade_boundaries',
    'examinations',
    'exam_classes',
    'exam_schedules',
    'exam_assessment_components',
    'student_exam_marks',
    'exam_results',
    'result_publications',
    'exam_audit_logs',
    -- Phase 07: Safe Manual Finance Ledger (payment_gateway_configs excluded)
    'fee_structures',
    'fee_discounts',
    'scholarships',
    'student_scholarships',
    'student_fee_accounts',
    'fee_installments',
    'fee_payments',
    'payment_receipts',
    'fee_refunds',
    'finance_audit_logs'
  ];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    IF to_regclass('public.' || v_table) IS NOT NULL THEN
      EXECUTE format(
        'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.%I TO authenticated',
        v_table
      );
    END IF;
  END LOOP;

  -- Explicitly reaffirm permanent lockdown on external payment gateway configs.
  IF to_regclass('public.payment_gateway_configs') IS NOT NULL THEN
    REVOKE ALL ON TABLE public.payment_gateway_configs FROM PUBLIC, anon, authenticated;
  END IF;
END
$$;

-- -----------------------------------------------------------------------------
-- 2. Explicit GRANT EXECUTE on helper & transactional RPC functions.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_sig text;
  v_funcs text[] := ARRAY[
    -- Core Auth / RBAC helpers
    'public.current_user_is_super_admin()',
    'public.current_user_account_active()',
    'public.user_belongs_to_institution(uuid)',
    'public.user_has_institution_role(uuid, public.app_role[])',
    'public.parent_linked_to_student(uuid)',
    'public.admin_shares_institution_with_user(uuid)',
    'public.is_super_admin()',
    -- Phase 04: Academics helpers & RPCs
    'public.teacher_assigned_to_class_or_subject(uuid, uuid, uuid)',
    'public.promote_student_enrollment(uuid, uuid, uuid, uuid, text)',
    'public.transfer_student_section(uuid, uuid, text)',
    'public.get_attendance_summary(uuid, uuid, uuid, date, date)',
    -- Phase 05: LMS helpers & RPCs
    'public.can_manage_lms_course(uuid)',
    'public.can_access_lms_course(uuid)',
    'public.get_lms_course_progress(uuid, uuid)',
    -- Phase 06: Examination helpers & RPCs
    'public.can_manage_exams(uuid)',
    'public.can_approve_exam_results(uuid)',
    'public.process_exam_results(uuid)',
    'public.approve_exam_results(uuid)',
    'public.publish_exam_results(uuid, text)',
    -- Phase 07: Communication & Finance helpers / manual RPCs
    'public.can_manage_finance(uuid)',
    'public.can_view_institution_finance(uuid)',
    'public.get_institution_finance_summary(uuid)',
    'public.assign_fee_structure_to_class(uuid, uuid)',
    'public.verify_manual_payment(uuid, boolean, text)',
    'public.process_fee_refund(uuid, numeric, text, text)',
    'public.can_publish_notices(uuid)',
    'public.is_conversation_member(uuid)',
    -- Phase 13: Communication RPCs
    'public.get_institution_messaging_contacts(uuid)',
    'public.create_conversation_with_message(uuid, text, uuid[], text)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_funcs LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', v_sig);
    END IF;
  END LOOP;
END
$$;

-- -----------------------------------------------------------------------------
-- 3. Fix can_manage_lms_course() so the creating teacher retains management
--    access even when instructor_id is unassigned or reassigned.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.can_manage_lms_course(target_course_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.lms_courses c
    WHERE c.id = target_course_id
      AND public.current_user_account_active()
      AND (
        public.current_user_is_super_admin()
        OR public.user_has_institution_role(
          c.institution_id,
          ARRAY['institution_admin', 'principal', 'academic_staff']::public.app_role[]
        )
        OR c.instructor_id = auth.uid()
        OR (
          c.created_by = auth.uid()
          AND public.user_has_institution_role(
            c.institution_id,
            ARRAY['teacher']::public.app_role[]
          )
        )
      )
  );
$$;

REVOKE ALL ON FUNCTION public.can_manage_lms_course(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_manage_lms_course(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 4. Student LMS course discovery & guarded self-enrollment RPCs.
--    Exposes only published course headers to authorized institution members
--    and prevents self-enrollment into draft/archived/foreign courses.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.list_discoverable_lms_courses(p_institution_id uuid)
RETURNS TABLE (
  id uuid,
  institution_id uuid,
  class_id uuid,
  section_id uuid,
  subject_id uuid,
  title text,
  code text,
  description text,
  thumbnail_url text,
  available_from date,
  available_until date,
  is_enrolled boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.current_user_account_active() THEN
    RAISE EXCEPTION 'Forbidden: active account required.';
  END IF;

  IF NOT public.current_user_is_super_admin()
     AND NOT public.user_belongs_to_institution(p_institution_id) THEN
    RAISE EXCEPTION 'Forbidden: institution access denied.';
  END IF;

  RETURN QUERY
  SELECT
    c.id,
    c.institution_id,
    c.class_id,
    c.section_id,
    c.subject_id,
    c.title,
    c.code,
    c.description,
    c.thumbnail_url,
    c.available_from,
    c.available_until,
    (
      EXISTS (
        SELECT 1 FROM public.lms_course_enrollments ce
        WHERE ce.course_id = c.id AND ce.student_user_id = auth.uid()
      )
      OR EXISTS (
        SELECT 1 FROM public.student_enrollments se
        WHERE se.institution_id = c.institution_id
          AND se.class_id = c.class_id
          AND (c.section_id IS NULL OR se.section_id = c.section_id)
          AND se.student_user_id = auth.uid()
          AND se.status = 'active'
      )
    ) AS is_enrolled
  FROM public.lms_courses c
  WHERE c.institution_id = p_institution_id
    AND c.status = 'published'
    AND (c.available_from IS NULL OR c.available_from <= CURRENT_DATE)
    AND (c.available_until IS NULL OR c.available_until >= CURRENT_DATE)
  ORDER BY c.title ASC
  LIMIT 200;
END;
$$;

REVOKE ALL ON FUNCTION public.list_discoverable_lms_courses(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_discoverable_lms_courses(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.enroll_in_lms_course(p_course_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_course public.lms_courses%ROWTYPE;
  v_allow_self boolean := false;
  v_is_member boolean := false;
  v_enrollment_id uuid;
BEGIN
  IF v_uid IS NULL OR NOT public.current_user_account_active() THEN
    RAISE EXCEPTION 'Forbidden: active account required.';
  END IF;

  SELECT * INTO v_course
  FROM public.lms_courses
  WHERE id = p_course_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Course not found.';
  END IF;

  IF v_course.status <> 'published'
     OR (v_course.available_from IS NOT NULL AND v_course.available_from > CURRENT_DATE)
     OR (v_course.available_until IS NOT NULL AND v_course.available_until < CURRENT_DATE) THEN
    RAISE EXCEPTION 'Course is not open for enrollment.';
  END IF;

  v_is_member := public.user_belongs_to_institution(v_course.institution_id)
    OR public.current_user_is_super_admin();

  SELECT COALESCE(s.allow_self_registration, false) INTO v_allow_self
  FROM public.institution_settings s
  WHERE s.institution_id = v_course.institution_id;

  IF NOT v_is_member AND NOT v_allow_self THEN
    RAISE EXCEPTION 'Forbidden: you must belong to this institution to enroll.';
  END IF;

  INSERT INTO public.lms_course_enrollments (institution_id, course_id, student_user_id)
  VALUES (v_course.institution_id, v_course.id, v_uid)
  ON CONFLICT (course_id, student_user_id) DO UPDATE
    SET enrolled_at = public.lms_course_enrollments.enrolled_at
  RETURNING id INTO v_enrollment_id;

  RETURN v_enrollment_id;
END;
$$;

REVOKE ALL ON FUNCTION public.enroll_in_lms_course(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.enroll_in_lms_course(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. Safe public active institution directory RPC for unassociated students.
--    Returns ONLY non-sensitive directory fields (no email, phone, or address).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.list_public_active_institutions()
RETURNS TABLE (
  id uuid,
  name text,
  code text,
  institution_type public.institution_type,
  province text,
  district text,
  municipality text,
  logo_url text,
  description text,
  website text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    i.id,
    i.name,
    i.code,
    i.institution_type,
    i.province,
    i.district,
    i.municipality,
    i.logo_url,
    i.description,
    i.website
  FROM public.institutions i
  WHERE i.is_active = true
  ORDER BY i.name ASC
  LIMIT 200;
$$;

REVOKE ALL ON FUNCTION public.list_public_active_institutions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_public_active_institutions() TO authenticated;

-- -----------------------------------------------------------------------------
-- 6. Student self-service admission / verification request RLS policies.
--    Students can read their own requests and submit strictly as 'submitted'.
--    Only authorized staff (admissions_manage_staff) may approve or reject.
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS admissions_select_own ON public.admission_applications;
CREATE POLICY admissions_select_own
  ON public.admission_applications
  FOR SELECT TO authenticated
  USING (student_user_id = auth.uid());

DROP POLICY IF EXISTS admissions_insert_own ON public.admission_applications;
CREATE POLICY admissions_insert_own
  ON public.admission_applications
  FOR INSERT TO authenticated
  WITH CHECK (
    student_user_id = auth.uid()
    AND status = 'submitted'
    AND EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid()
        AND p.account_status IN ('active', 'pending')
    )
    AND EXISTS (
      SELECT 1 FROM public.institutions i
      WHERE i.id = admission_applications.institution_id
        AND i.is_active = true
    )
  );

-- -----------------------------------------------------------------------------
-- 7. Communication RLS fixes for super_admin + Realtime notices publication.
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS conversations_insert ON public.conversations;
CREATE POLICY conversations_insert ON public.conversations
  FOR INSERT TO authenticated
  WITH CHECK (
    created_by = auth.uid()
    AND (
      public.user_belongs_to_institution(institution_id)
      OR public.is_super_admin()
    )
  );

DROP POLICY IF EXISTS conv_participants_insert ON public.conversation_participants;
CREATE POLICY conv_participants_insert ON public.conversation_participants
  FOR INSERT TO authenticated
  WITH CHECK (
    user_id = auth.uid()
    OR public.is_super_admin()
    OR EXISTS (
      SELECT 1 FROM public.conversations c
      WHERE c.id = conversation_participants.conversation_id
        AND c.created_by = auth.uid()
    )
  );

DO $$
BEGIN
  IF to_regclass('public.notices') IS NOT NULL
     AND EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
     AND NOT EXISTS (
       SELECT 1 FROM pg_publication_tables
       WHERE pubname = 'supabase_realtime'
         AND schemaname = 'public'
         AND tablename = 'notices'
     ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notices;
  END IF;
END
$$;

-- -----------------------------------------------------------------------------
-- 8. Privilege escalation hardening on profiles and institution_memberships.
--    - Prevent institution_admin / principal from altering a super_admin's status.
--    - Enforce strict hierarchy on institution_memberships mutations so
--      non-super-admins cannot modify peer or higher-ranked memberships.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_profile_privilege_escalation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF (NEW.primary_role IS DISTINCT FROM OLD.primary_role OR NEW.email IS DISTINCT FROM OLD.email)
     AND NOT public.current_user_is_super_admin() THEN
    RAISE EXCEPTION 'Only a super administrator may change role or email directly.';
  END IF;

  IF NEW.account_status IS DISTINCT FROM OLD.account_status THEN
    IF NOT public.current_user_is_super_admin() THEN
      IF OLD.primary_role = 'super_admin' THEN
        RAISE EXCEPTION 'Only a super administrator may change a super administrator account status.';
      END IF;
      IF NOT public.admin_shares_institution_with_user(OLD.id) THEN
        RAISE EXCEPTION 'You are not authorized to change account status.';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP POLICY IF EXISTS "memberships_insert_admin_only" ON public.institution_memberships;
CREATE POLICY "memberships_insert_admin_only"
  ON public.institution_memberships FOR INSERT
  TO authenticated
  WITH CHECK (
    public.current_user_is_super_admin()
    OR (
      role_key NOT IN ('super_admin', 'institution_admin')
      AND public.user_has_institution_role(institution_id, ARRAY['institution_admin']::public.app_role[])
    )
    OR (
      role_key NOT IN ('super_admin', 'institution_admin', 'principal')
      AND public.user_has_institution_role(institution_id, ARRAY['principal']::public.app_role[])
    )
  );

DROP POLICY IF EXISTS "memberships_update_admin_only" ON public.institution_memberships;
CREATE POLICY "memberships_update_admin_only"
  ON public.institution_memberships FOR UPDATE
  TO authenticated
  USING (
    public.current_user_is_super_admin()
    OR (
      role_key NOT IN ('super_admin', 'institution_admin')
      AND public.user_has_institution_role(institution_id, ARRAY['institution_admin']::public.app_role[])
    )
    OR (
      role_key NOT IN ('super_admin', 'institution_admin', 'principal')
      AND public.user_has_institution_role(institution_id, ARRAY['principal']::public.app_role[])
    )
  )
  WITH CHECK (
    public.current_user_is_super_admin()
    OR (
      role_key NOT IN ('super_admin', 'institution_admin')
      AND public.user_has_institution_role(institution_id, ARRAY['institution_admin']::public.app_role[])
    )
    OR (
      role_key NOT IN ('super_admin', 'institution_admin', 'principal')
      AND public.user_has_institution_role(institution_id, ARRAY['principal']::public.app_role[])
    )
  );

DROP POLICY IF EXISTS "memberships_delete_admin_only" ON public.institution_memberships;
CREATE POLICY "memberships_delete_admin_only"
  ON public.institution_memberships FOR DELETE
  TO authenticated
  USING (
    public.current_user_is_super_admin()
    OR (
      role_key NOT IN ('super_admin', 'institution_admin')
      AND public.user_has_institution_role(institution_id, ARRAY['institution_admin']::public.app_role[])
    )
    OR (
      role_key NOT IN ('super_admin', 'institution_admin', 'principal')
      AND public.user_has_institution_role(institution_id, ARRAY['principal']::public.app_role[])
    )
  );

-- Refresh PostgREST schema cache so new RPCs and grants take effect immediately.
NOTIFY pgrst, 'reload schema';
