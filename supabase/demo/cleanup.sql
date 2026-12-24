-- =============================================================================
-- MMC Education (Siksha Nepal) — Controlled Demo Data Cleanup Script
-- File: /supabase/demo/cleanup.sql
-- =============================================================================
-- PURPOSE:
--   Safely removes ONLY the deterministic demo records inserted by
--   /supabase/demo/seed.sql (and trigger-created companion rows strictly tied
--   to those demo institution UUIDs).
--
-- EXECUTION CONTEXT (IMPORTANT):
--   - Run MANUALLY inside the Supabase SQL Editor (trusted postgres/admin role).
--   - Do NOT run through anon/authenticated client APIs and do NOT disable RLS.
--   - Keep this file outside /supabase/migrations/ (never auto-run on deploy).
--
-- SAFETY GUARANTEES:
--   - Wrapped in a single transaction (BEGIN ... COMMIT).
--   - NEVER truncates tables, drops schemas/tables, or deletes auth.users,
--     public.profiles, public.roles, public.permissions, or role_permissions.
--   - NEVER matches records using vague name/email patterns (like '%Demo%' or
--     '%test%'). Matches ONLY explicit deterministic UUID allowlists verified
--     against expected institution codes and @example.invalid inquiry domains.
--   - ABORTS immediately (RAISE EXCEPTION, zero rows deleted) if:
--       1. Any demo institution UUID maps to an unexpected institution code.
--       2. Any real user-bound data (memberships, parent links, enrollments,
--          attendance, LMS submissions/discussions, marks, results, fee
--          accounts/payments/receipts/refunds, conversations, messages,
--          notifications) or non-demo records exist inside a demo institution.
--       3. Any demo inquiry UUID maps to a non-@example.invalid email.
--   - Safe to execute multiple times (idempotent no-op when already clean).
-- =============================================================================

BEGIN;

-- Exact allowlist of the 3 demo institutions created by seed.sql.
CREATE TEMP TABLE demo_target_institutions (
  id uuid PRIMARY KEY,
  expected_code text NOT NULL
) ON COMMIT DROP;

INSERT INTO demo_target_institutions (id, expected_code) VALUES
  ('de000000-0000-4000-8000-010000000001'::uuid, 'DEMO-SVMS-01'),
  ('de000000-0000-4000-8000-010000000002'::uuid, 'DEMO-ATC-02'),
  ('de000000-0000-4000-8000-010000000003'::uuid, 'DEMO-LCA-03');

-- Exact allowlist of the 4 demo inquiries created by seed.sql.
CREATE TEMP TABLE demo_target_inquiries (
  id uuid PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO demo_target_inquiries (id) VALUES
  ('de000000-0000-4000-8000-270000000001'::uuid),
  ('de000000-0000-4000-8000-270000000002'::uuid),
  ('de000000-0000-4000-8000-270000000003'::uuid),
  ('de000000-0000-4000-8000-270000000004'::uuid);

-- Pre-flight ambiguity & real-data protection checks.
-- Aborts the transaction before ANY DELETE runs if ownership is ambiguous.
DO $$
DECLARE
  v_bad_inst_count integer := 0;
  v_bad_inq_count integer := 0;
  v_ref_count integer := 0;
  v_table_name text;
  v_non_demo_count integer := 0;
  v_check_tables text[] := ARRAY[
    'institution_memberships',
    'student_parent_links',
    'student_enrollments',
    'attendance_records',
    'lms_course_enrollments',
    'lms_lesson_progress',
    'lms_assignment_submissions',
    'lms_discussions',
    'student_exam_marks',
    'exam_results',
    'result_publications',
    'exam_audit_logs',
    'student_scholarships',
    'student_fee_accounts',
    'fee_payments',
    'payment_receipts',
    'fee_refunds',
    'payment_gateway_configs',
    'finance_audit_logs',
    'conversations',
    'messages',
    'notifications'
  ];
  v_seeded_child_tables text[] := ARRAY[
    'academic_sessions',
    'departments',
    'academic_classes',
    'class_sections',
    'subjects',
    'class_subjects',
    'admission_applications',
    'timetable_periods',
    'timetable_entries',
    'lms_courses',
    'lms_modules',
    'lms_chapters',
    'lms_lessons',
    'lms_resources',
    'lms_assignments',
    'grading_configs',
    'grade_boundaries',
    'examinations',
    'exam_classes',
    'exam_schedules',
    'exam_assessment_components',
    'fee_structures',
    'fee_discounts',
    'scholarships',
    'notices'
  ];
BEGIN
  -- 1. Verify matched institution UUIDs still match expected demo codes.
  SELECT count(*) INTO v_bad_inst_count
  FROM public.institutions i
  JOIN demo_target_institutions d ON d.id = i.id
  WHERE i.code <> d.expected_code;

  IF v_bad_inst_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: % institution row(s) match a demo UUID but have an unexpected code.',
      v_bad_inst_count;
  END IF;

  -- 2. Verify matched inquiry UUIDs still carry @example.invalid domain.
  SELECT count(*) INTO v_bad_inq_count
  FROM public.institution_inquiries q
  JOIN demo_target_inquiries d ON d.id = q.id
  WHERE q.email NOT LIKE '%@example.invalid';

  IF v_bad_inq_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: % institution_inquiries row(s) match a demo UUID but do not use @example.invalid.',
      v_bad_inq_count;
  END IF;

  -- 3. Stop if ANY user-bound or operational records exist inside demo institutions.
  FOREACH v_table_name IN ARRAY v_check_tables LOOP
    IF to_regclass('public.' || v_table_name) IS NOT NULL THEN
      EXECUTE format(
        'SELECT count(*) FROM public.%I WHERE institution_id IN (SELECT id FROM demo_target_institutions)',
        v_table_name
      ) INTO v_ref_count;

      IF v_ref_count > 0 THEN
        RAISE EXCEPTION
          'Cleanup aborted: public.% contains % record(s) linked to a demo institution. Review and remove real/test operational rows manually first.',
          v_table_name, v_ref_count;
      END IF;
    END IF;
  END LOOP;

  -- 4. Stop if ANY non-demo rows (UUID outside reserved demo namespace) were added
  --    inside a demo institution's seeded tables.
  FOREACH v_table_name IN ARRAY v_seeded_child_tables LOOP
    IF to_regclass('public.' || v_table_name) IS NOT NULL THEN
      EXECUTE format(
        'SELECT count(*) FROM public.%I WHERE institution_id IN (SELECT id FROM demo_target_institutions) AND id::text NOT LIKE %L',
        v_table_name, 'de000000-0000-4000-8000-%'
      ) INTO v_non_demo_count;

      IF v_non_demo_count > 0 THEN
        RAISE EXCEPTION
          'Cleanup aborted: public.% contains % non-demo record(s) inside a demo institution.',
          v_table_name, v_non_demo_count;
      END IF;
    END IF;
  END LOOP;

  -- 5. Stop if any activity_logs row inside a demo institution points to a non-demo entity.
  SELECT count(*) INTO v_non_demo_count
  FROM public.activity_logs a
  WHERE a.institution_id IN (SELECT id FROM demo_target_institutions)
    AND a.entity_id IS NOT NULL
    AND a.entity_id::text NOT LIKE 'de000000-0000-4000-8000-%';

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.activity_logs contains % record(s) inside a demo institution referencing non-demo entities.',
      v_non_demo_count;
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- Ordered deletion (child tables -> parent institutions)
-- Every DELETE is scoped strictly to demo UUIDs and verified demo institutions.
-- -----------------------------------------------------------------------------

-- Institution inquiries (standalone table, exact allowlist + @example.invalid check)
DELETE FROM public.institution_inquiries q
USING demo_target_inquiries d
WHERE q.id = d.id
  AND q.email LIKE '%@example.invalid';

-- Communication notices
DELETE FROM public.notices
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-26%';

-- Finance catalog
DELETE FROM public.scholarships
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-25%';

DELETE FROM public.fee_discounts
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-24%';

DELETE FROM public.fee_structures
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-23%';

-- Examination structure (deepest children first)
DELETE FROM public.exam_assessment_components
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-22%';

DELETE FROM public.exam_schedules
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-21%';

DELETE FROM public.exam_classes
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-20%';

DELETE FROM public.examinations
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-19%';

DELETE FROM public.grade_boundaries
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-18%';

DELETE FROM public.grading_configs
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-17%';

-- LMS content (deepest children first)
DELETE FROM public.lms_assignments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-16%';

DELETE FROM public.lms_resources
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-15%';

DELETE FROM public.lms_lessons
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-14%';

DELETE FROM public.lms_chapters
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-13%';

DELETE FROM public.lms_modules
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-12%';

DELETE FROM public.lms_courses
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-11%';

-- Timetables & admissions
DELETE FROM public.timetable_entries
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-10%';

DELETE FROM public.timetable_periods
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-09%';

DELETE FROM public.admission_applications
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-08%';

-- Academic structure
DELETE FROM public.class_subjects
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-07%';

DELETE FROM public.subjects
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-06%';

DELETE FROM public.class_sections
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-05%';

DELETE FROM public.academic_classes
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-04%';

DELETE FROM public.departments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-03%';

DELETE FROM public.academic_sessions
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-02%';

-- Trigger-generated companion rows tied strictly to verified demo institutions
DELETE FROM public.activity_logs
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND (entity_id IS NULL OR entity_id::text LIKE 'de000000-0000-4000-8000-%');

DELETE FROM public.institution_settings
WHERE institution_id IN (SELECT id FROM demo_target_institutions);

-- Parent demo institutions (exact UUID + expected code match)
DELETE FROM public.institutions i
USING demo_target_institutions d
WHERE i.id = d.id
  AND i.code = d.expected_code;

COMMIT;

-- -----------------------------------------------------------------------------
-- Verification summary (read-only: every demo_remaining count should be 0)
-- -----------------------------------------------------------------------------
SELECT 'institutions' AS table_name,
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%') AS demo_remaining,
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%') AS non_demo_preserved
  FROM public.institutions
UNION ALL SELECT 'academic_sessions',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.academic_sessions
UNION ALL SELECT 'departments',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.departments
UNION ALL SELECT 'academic_classes',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.academic_classes
UNION ALL SELECT 'admission_applications',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.admission_applications
UNION ALL SELECT 'lms_courses',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_courses
UNION ALL SELECT 'examinations',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.examinations
UNION ALL SELECT 'fee_structures',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.fee_structures
UNION ALL SELECT 'notices',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.notices
UNION ALL SELECT 'institution_inquiries',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.institution_inquiries
UNION ALL SELECT 'activity_logs (demo inst refs)',
       count(*) FILTER (WHERE institution_id IN (
         'de000000-0000-4000-8000-010000000001'::uuid,
         'de000000-0000-4000-8000-010000000002'::uuid,
         'de000000-0000-4000-8000-010000000003'::uuid
       )),
       count(*) FILTER (WHERE institution_id IS NULL OR institution_id NOT IN (
         'de000000-0000-4000-8000-010000000001'::uuid,
         'de000000-0000-4000-8000-010000000002'::uuid,
         'de000000-0000-4000-8000-010000000003'::uuid
       ))
  FROM public.activity_logs
ORDER BY table_name;
