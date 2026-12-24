-- =============================================================================
-- Phase 16: Student Institution Selection Directory & Atomic Approval Workflow
-- Run AFTER 0015_phase15_backend_rbac_repair.sql (or via /supabase/complete_schema.sql).
-- =============================================================================
-- Adds:
--   1. Decision history columns on public.admission_applications
--      (reviewed_by, reviewed_at, decision_notes) — additive & nullable.
--   2. Partial unique index preventing duplicate pending student verification
--      requests for the same (institution_id, student_user_id).
--   3. list_public_institution_directory() — returns non-sensitive official
--      institution details + aggregate counts for active institutions only.
--   4. get_public_institution_detail(uuid) — returns active institution profile
--      with departments, active programs/classes, and published LMS courses
--      (zero student PII, emails, grades, or financial records).
--   5. decide_student_institution_request(uuid, admission_status, text) —
--      atomic, row-locked RPC authorizing super_admin or institution admin/
--      principal/academic_staff, recording decision history, activating the
--      student's institution_memberships row on accepted/enrolled, notifying
--      the student, and writing an activity_logs audit entry.
-- =============================================================================

-- 1. Additive decision history columns on admission_applications.
ALTER TABLE public.admission_applications
  ADD COLUMN IF NOT EXISTS reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS decision_notes text;

-- 2. Prevent duplicate pending self-service verification requests per student + institution.
CREATE UNIQUE INDEX IF NOT EXISTS idx_admissions_unique_pending_student
  ON public.admission_applications (institution_id, student_user_id)
  WHERE student_user_id IS NOT NULL
    AND status IN ('submitted', 'under_review');

-- 3. Enriched active institution directory RPC for authenticated users (no PII).
CREATE OR REPLACE FUNCTION public.list_public_institution_directory()
RETURNS TABLE (
  id uuid,
  name text,
  code text,
  registration_number text,
  institution_type public.institution_type,
  province text,
  district text,
  municipality text,
  ward text,
  address text,
  email text,
  phone text,
  website text,
  logo_url text,
  description text,
  department_count bigint,
  program_count bigint,
  published_course_count bigint,
  active_student_count bigint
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
    i.registration_number,
    i.institution_type,
    i.province,
    i.district,
    i.municipality,
    i.ward,
    i.address,
    i.email,
    i.phone,
    i.website,
    i.logo_url,
    i.description,
    (
      SELECT count(*) FROM public.departments d
      WHERE d.institution_id = i.id AND d.is_active = true
    ) AS department_count,
    (
      SELECT count(*) FROM public.academic_classes ac
      WHERE ac.institution_id = i.id AND ac.is_active = true
    ) AS program_count,
    (
      SELECT count(*) FROM public.lms_courses lc
      WHERE lc.institution_id = i.id AND lc.status = 'published'
    ) AS published_course_count,
    (
      SELECT count(*) FROM public.institution_memberships im
      WHERE im.institution_id = i.id
        AND im.role_key = 'student'
        AND im.status = 'active'
    ) AS active_student_count
  FROM public.institutions i
  WHERE i.is_active = true
  ORDER BY i.name ASC
  LIMIT 200;
$$;

REVOKE ALL ON FUNCTION public.list_public_institution_directory() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_public_institution_directory() TO authenticated;

-- 4. Detailed public profile RPC for a single active institution (no PII).
CREATE OR REPLACE FUNCTION public.get_public_institution_detail(
  p_institution_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inst public.institutions%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  SELECT * INTO v_inst
  FROM public.institutions
  WHERE id = p_institution_id
    AND is_active = true;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'institution', jsonb_build_object(
      'id', v_inst.id,
      'name', v_inst.name,
      'code', v_inst.code,
      'registration_number', v_inst.registration_number,
      'institution_type', v_inst.institution_type,
      'province', v_inst.province,
      'district', v_inst.district,
      'municipality', v_inst.municipality,
      'ward', v_inst.ward,
      'address', v_inst.address,
      'email', v_inst.email,
      'phone', v_inst.phone,
      'website', v_inst.website,
      'logo_url', v_inst.logo_url,
      'description', v_inst.description
    ),
    'departments', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', d.id,
          'name', d.name,
          'code', d.code,
          'description', d.description
        )
        ORDER BY d.name ASC
      )
      FROM public.departments d
      WHERE d.institution_id = v_inst.id
        AND d.is_active = true
    ), '[]'::jsonb),
    'programs', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', ac.id,
          'name', ac.name,
          'grade_level', ac.grade_level,
          'section', ac.section,
          'education_level', ac.education_level,
          'capacity', ac.capacity
        )
        ORDER BY ac.grade_level ASC, ac.name ASC
      )
      FROM public.academic_classes ac
      WHERE ac.institution_id = v_inst.id
        AND ac.is_active = true
    ), '[]'::jsonb),
    'published_courses', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', lc.id,
          'title', lc.title,
          'code', lc.code,
          'description', lc.description
        )
        ORDER BY lc.title ASC
      )
      FROM (
        SELECT id, title, code, description
        FROM public.lms_courses
        WHERE institution_id = v_inst.id
          AND status = 'published'
        ORDER BY title ASC
        LIMIT 20
      ) lc
    ), '[]'::jsonb),
    'counts', jsonb_build_object(
      'departments', (
        SELECT count(*) FROM public.departments d
        WHERE d.institution_id = v_inst.id AND d.is_active = true
      ),
      'programs', (
        SELECT count(*) FROM public.academic_classes ac
        WHERE ac.institution_id = v_inst.id AND ac.is_active = true
      ),
      'courses', (
        SELECT count(*) FROM public.lms_courses lc
        WHERE lc.institution_id = v_inst.id AND lc.status = 'published'
      ),
      'students', (
        SELECT count(*) FROM public.institution_memberships im
        WHERE im.institution_id = v_inst.id
          AND im.role_key = 'student'
          AND im.status = 'active'
      )
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_institution_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_institution_detail(uuid) TO authenticated;

-- 5. Atomic admission / student institution verification decision RPC.
CREATE OR REPLACE FUNCTION public.decide_student_institution_request(
  p_application_id uuid,
  p_decision public.admission_status,
  p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_id uuid := auth.uid();
  v_app public.admission_applications%ROWTYPE;
  v_inst_name text;
  v_clean_notes text := NULLIF(trim(COALESCE(p_notes, '')), '');
  v_membership_activated boolean := false;
  v_notif_title text;
  v_notif_body text;
  v_existing_status public.membership_status;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  IF p_decision = 'submitted' THEN
    RAISE EXCEPTION 'Cannot revert an application back to submitted.';
  END IF;

  SELECT * INTO v_app
  FROM public.admission_applications
  WHERE id = p_application_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Application not found.';
  END IF;

  IF NOT public.current_user_is_super_admin()
     AND NOT public.user_has_institution_role(
       v_app.institution_id,
       ARRAY['institution_admin', 'principal', 'academic_staff']::public.app_role[]
     ) THEN
    RAISE EXCEPTION 'Not authorized to decide admission requests for this institution.';
  END IF;

  -- Enforce workflow transition rules matching src/utils/adminControls.ts.
  IF v_app.status = p_decision THEN
    RAISE EXCEPTION 'Conflicting update: application is already in status %.', p_decision;
  END IF;

  IF v_app.status IN ('rejected', 'enrolled') THEN
    RAISE EXCEPTION 'Conflicting update: finalized application (%) cannot be modified.', v_app.status;
  END IF;

  IF v_app.status = 'accepted' AND p_decision <> 'enrolled' THEN
    RAISE EXCEPTION 'Conflicting update: accepted applications can only transition to enrolled.';
  END IF;

  SELECT name INTO v_inst_name
  FROM public.institutions
  WHERE id = v_app.institution_id;

  UPDATE public.admission_applications
  SET status = p_decision,
      reviewed_by = v_actor_id,
      reviewed_at = now(),
      decision_notes = COALESCE(v_clean_notes, decision_notes),
      updated_at = now()
  WHERE id = v_app.id;

  -- Atomically grant or activate student membership when approved or enrolled.
  IF p_decision IN ('accepted', 'enrolled') AND v_app.student_user_id IS NOT NULL THEN
    SELECT im.status INTO v_existing_status
    FROM public.institution_memberships im
    WHERE im.user_id = v_app.student_user_id
      AND im.institution_id = v_app.institution_id
      AND im.role_key = 'student';

    IF v_existing_status IS NULL THEN
      INSERT INTO public.institution_memberships (
        user_id, institution_id, role_key, status, admin_notes
      ) VALUES (
        v_app.student_user_id,
        v_app.institution_id,
        'student',
        'active',
        COALESCE(v_clean_notes, 'Activated via institution verification request approval.')
      );
      v_membership_activated := true;
    ELSIF v_existing_status IN ('invited', 'inactive') THEN
      UPDATE public.institution_memberships
      SET status = 'active',
          admin_notes = COALESCE(v_clean_notes, admin_notes),
          updated_at = now()
      WHERE user_id = v_app.student_user_id
        AND institution_id = v_app.institution_id
        AND role_key = 'student';
      v_membership_activated := true;
    ELSIF v_existing_status = 'active' THEN
      v_membership_activated := true;
    END IF;
  END IF;

  -- Notify the linked student account about the review decision.
  IF v_app.student_user_id IS NOT NULL THEN
    IF p_decision = 'under_review' THEN
      v_notif_title := 'Institution verification under review';
      v_notif_body := format(
        'Your verification request for %s is now under review by the administration.',
        COALESCE(v_inst_name, 'your selected institution')
      );
    ELSIF p_decision = 'accepted' THEN
      v_notif_title := 'Institution verification approved';
      v_notif_body := format(
        'Your request for %s has been approved. You can now switch to this institution in your dashboard.',
        COALESCE(v_inst_name, 'your selected institution')
      );
    ELSIF p_decision = 'enrolled' THEN
      v_notif_title := 'Institution enrollment confirmed';
      v_notif_body := format(
        'Your enrollment at %s is confirmed. Visit your dashboard to view classes, courses, and schedules.',
        COALESCE(v_inst_name, 'your selected institution')
      );
    ELSE
      v_notif_title := 'Institution verification declined';
      v_notif_body := format(
        'Your verification request for %s was declined.%s',
        COALESCE(v_inst_name, 'your selected institution'),
        CASE WHEN v_clean_notes IS NOT NULL THEN ' Reason: ' || v_clean_notes ELSE '' END
      );
    END IF;

    INSERT INTO public.notifications (
      institution_id,
      recipient_user_id,
      category,
      title,
      body,
      action_url,
      dedupe_key
    ) VALUES (
      v_app.institution_id,
      v_app.student_user_id,
      'system'::public.notification_category,
      v_notif_title,
      v_notif_body,
      '/dashboard/profile#institution-selection',
      'adm_decision_' || v_app.id::text || '_' || p_decision::text
    )
    ON CONFLICT DO NOTHING;
  END IF;

  -- Append immutable audit log entry.
  INSERT INTO public.activity_logs (
    institution_id,
    actor_user_id,
    action_type,
    entity_type,
    entity_id,
    summary,
    metadata
  ) VALUES (
    v_app.institution_id,
    v_actor_id,
    'admission_decision',
    'admission_application',
    v_app.id,
    format('Admission request for %s marked as %s.', v_app.applicant_name, p_decision::text),
    jsonb_build_object(
      'previous_status', v_app.status,
      'next_status', p_decision,
      'student_user_id', v_app.student_user_id,
      'membership_activated', v_membership_activated,
      'has_notes', v_clean_notes IS NOT NULL
    )
  );

  RETURN jsonb_build_object(
    'application_id', v_app.id,
    'institution_id', v_app.institution_id,
    'previous_status', v_app.status,
    'status', p_decision,
    'membership_activated', v_membership_activated,
    'reviewed_by', v_actor_id,
    'reviewed_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.decide_student_institution_request(uuid, public.admission_status, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_student_institution_request(uuid, public.admission_status, text) TO authenticated;

-- 6. Refresh PostgREST schema cache so new columns & RPCs are immediately visible.
NOTIFY pgrst, 'reload schema';
