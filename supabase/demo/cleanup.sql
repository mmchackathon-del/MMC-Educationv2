-- =============================================================================
-- MMC Education (Siksha Nepal) — Controlled Demo Data Cleanup Script (Phase 2)
-- File: /supabase/demo/cleanup.sql
-- =============================================================================
-- PURPOSE:
--   Safely removes ONLY the deterministic demo records inserted by
--   /supabase/demo/seed.sql (prefixes 01–46) plus trigger/RPC-created companion
--   rows strictly tied to those demo UUIDs inside the three verified demo
--   institutions (DEMO-SVMS-01, DEMO-ATC-02, DEMO-LCA-03).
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
--       2. Any demo inquiry UUID maps to a non-@example.invalid email.
--       3. Any NEVER-seeded sensitive table (student_parent_links, fee_refunds,
--          payment_gateway_configs) contains rows inside a demo institution.
--       4. Any non-demo row (UUID outside de000000-0000-4000-8000-%) was added
--          inside a demo institution (aside from strictly scoped trigger/RPC
--          companion rows referencing demo payment/message/exam UUIDs).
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
  -- Tables that seed.sql NEVER populates: abort if ANY row exists in a demo institution.
  v_never_seeded_tables text[] := ARRAY[
    'student_parent_links',
    'fee_refunds',
    'payment_gateway_configs'
  ];
  -- Seeded tables with institution_id + id: abort if ANY row has a non-demo UUID.
  v_seeded_child_tables text[] := ARRAY[
    'institution_memberships',
    'academic_sessions',
    'departments',
    'academic_classes',
    'class_sections',
    'subjects',
    'class_subjects',
    'admission_applications',
    'student_enrollments',
    'attendance_records',
    'timetable_periods',
    'timetable_entries',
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
    'grading_configs',
    'grade_boundaries',
    'examinations',
    'exam_classes',
    'exam_schedules',
    'exam_assessment_components',
    'student_exam_marks',
    'exam_results',
    'result_publications',
    'fee_structures',
    'fee_discounts',
    'scholarships',
    'student_scholarships',
    'student_fee_accounts',
    'fee_installments',
    'fee_payments',
    'notices',
    'conversations',
    'messages'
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

  -- 3. Stop if ANY rows exist inside demo institutions for never-seeded sensitive tables.
  FOREACH v_table_name IN ARRAY v_never_seeded_tables LOOP
    IF to_regclass('public.' || v_table_name) IS NOT NULL THEN
      EXECUTE format(
        'SELECT count(*) FROM public.%I WHERE institution_id IN (SELECT id FROM demo_target_institutions)',
        v_table_name
      ) INTO v_ref_count;

      IF v_ref_count > 0 THEN
        RAISE EXCEPTION
          'Cleanup aborted: public.% contains % row(s) linked to a demo institution. Review and remove manually first.',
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

  -- 5. Stop if any conversation_participants row inside a demo conversation is non-demo.
  SELECT count(*) INTO v_non_demo_count
  FROM public.conversation_participants cp
  WHERE cp.conversation_id IN (
    SELECT c.id FROM public.conversations c
    WHERE c.institution_id IN (SELECT id FROM demo_target_institutions)
  )
    AND cp.id::text NOT LIKE 'de000000-0000-4000-8000-%';

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.conversation_participants contains % non-demo record(s) inside a demo conversation.',
      v_non_demo_count;
  END IF;

  -- 6. Stop if any payment_receipts row inside a demo institution is neither a
  --    demo-UUID receipt nor a receipt issued for a demo payment (41%).
  SELECT count(*) INTO v_non_demo_count
  FROM public.payment_receipts r
  WHERE r.institution_id IN (SELECT id FROM demo_target_institutions)
    AND r.id::text NOT LIKE 'de000000-0000-4000-8000-%'
    AND r.payment_id::text NOT LIKE 'de000000-0000-4000-8000-41%';

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.payment_receipts contains % non-demo receipt(s) inside a demo institution.',
      v_non_demo_count;
  END IF;

  -- 7. Stop if any notifications row inside a demo institution is neither an
  --    explicit demo notification (46%) nor a trigger notification from a demo message (45%).
  SELECT count(*) INTO v_non_demo_count
  FROM public.notifications n
  WHERE n.institution_id IN (SELECT id FROM demo_target_institutions)
    AND n.id::text NOT LIKE 'de000000-0000-4000-8000-%'
    AND COALESCE(n.dedupe_key, '') NOT LIKE 'msg_de000000-0000-4000-8000-%'
    AND COALESCE(n.dedupe_key, '') NOT LIKE 'adm_decision_de000000-0000-4000-8000-%';

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.notifications contains % non-demo notification(s) inside a demo institution.',
      v_non_demo_count;
  END IF;

  -- 8. Stop if any exam_audit_logs row inside a demo institution references a non-demo exam/entity.
  SELECT count(*) INTO v_non_demo_count
  FROM public.exam_audit_logs l
  WHERE l.institution_id IN (SELECT id FROM demo_target_institutions)
    AND (l.entity_id IS NULL OR l.entity_id::text NOT LIKE 'de000000-0000-4000-8000-%')
    AND (l.examination_id IS NULL OR l.examination_id::text NOT LIKE 'de000000-0000-4000-8000-19%');

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.exam_audit_logs contains % record(s) referencing non-demo entities.',
      v_non_demo_count;
  END IF;

  -- 9. Stop if any finance_audit_logs row inside a demo institution references a non-demo entity.
  SELECT count(*) INTO v_non_demo_count
  FROM public.finance_audit_logs f
  WHERE f.institution_id IN (SELECT id FROM demo_target_institutions)
    AND (f.entity_id IS NULL OR f.entity_id::text NOT LIKE 'de000000-0000-4000-8000-%');

  IF v_non_demo_count > 0 THEN
    RAISE EXCEPTION
      'Cleanup aborted: public.finance_audit_logs contains % record(s) referencing non-demo entities.',
      v_non_demo_count;
  END IF;

  -- 10. Stop if any activity_logs row inside a demo institution points to a non-demo entity.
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
-- Ordered deletion (strict reverse FK dependency order: children -> parents)
-- Every DELETE is scoped strictly to demo UUIDs and verified demo institutions.
-- -----------------------------------------------------------------------------

-- Institution inquiries (standalone table, exact allowlist + @example.invalid check)
DELETE FROM public.institution_inquiries q
USING demo_target_inquiries d
WHERE q.id = d.id
  AND q.email LIKE '%@example.invalid';

-- Communication: notifications (explicit 46% + message-trigger companions), messages, participants, conversations, notices
DELETE FROM public.notifications
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND (
    id::text LIKE 'de000000-0000-4000-8000-46%'
    OR dedupe_key LIKE 'msg_de000000-0000-4000-8000-%'
    OR dedupe_key LIKE 'adm_decision_de000000-0000-4000-8000-%'
  );

DELETE FROM public.messages
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-45%';

DELETE FROM public.conversation_participants
WHERE conversation_id IN (
  SELECT id FROM public.conversations
  WHERE institution_id IN (SELECT id FROM demo_target_institutions)
    AND id::text LIKE 'de000000-0000-4000-8000-43%'
)
  AND id::text LIKE 'de000000-0000-4000-8000-44%';

DELETE FROM public.conversations
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-43%';

DELETE FROM public.notices
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-26%';

-- Finance ledger (respects ON DELETE RESTRICT: receipts -> payments -> installments -> accounts -> scholarships -> audit)
DELETE FROM public.finance_audit_logs
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND entity_id::text LIKE 'de000000-0000-4000-8000-%';

DELETE FROM public.payment_receipts
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND (
    id::text LIKE 'de000000-0000-4000-8000-42%'
    OR payment_id::text LIKE 'de000000-0000-4000-8000-41%'
  );

DELETE FROM public.fee_payments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-41%';

DELETE FROM public.fee_installments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-40%';

DELETE FROM public.student_fee_accounts
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-39%';

DELETE FROM public.student_scholarships
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-38%';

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

-- Examination outcomes, audit logs, and structure (deepest children first)
DELETE FROM public.exam_audit_logs
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND (
    entity_id::text LIKE 'de000000-0000-4000-8000-%'
    OR examination_id::text LIKE 'de000000-0000-4000-8000-19%'
  );

DELETE FROM public.result_publications
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-37%';

DELETE FROM public.exam_results
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-36%';

DELETE FROM public.student_exam_marks
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-35%';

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

-- LMS activity & content (delete discussion replies before parent topics)
DELETE FROM public.lms_discussions
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-34%'
  AND parent_id IS NOT NULL;

DELETE FROM public.lms_discussions
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-34%';

DELETE FROM public.lms_assignment_submissions
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-33%';

DELETE FROM public.lms_lesson_progress
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-32%';

DELETE FROM public.lms_course_enrollments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-31%';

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

-- Attendance, enrollments, memberships, timetables & admissions
DELETE FROM public.attendance_records
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-30%';

DELETE FROM public.student_enrollments
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-29%';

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

-- Demo institution memberships (never touches real non-demo memberships or profiles)
DELETE FROM public.institution_memberships
WHERE institution_id IN (SELECT id FROM demo_target_institutions)
  AND id::text LIKE 'de000000-0000-4000-8000-28%';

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
UNION ALL SELECT 'institution_memberships',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.institution_memberships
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
UNION ALL SELECT 'student_enrollments',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.student_enrollments
UNION ALL SELECT 'attendance_records',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.attendance_records
UNION ALL SELECT 'lms_courses',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_courses
UNION ALL SELECT 'lms_course_enrollments',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_course_enrollments
UNION ALL SELECT 'lms_lesson_progress',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_lesson_progress
UNION ALL SELECT 'lms_assignment_submissions',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_assignment_submissions
UNION ALL SELECT 'lms_discussions',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.lms_discussions
UNION ALL SELECT 'examinations',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.examinations
UNION ALL SELECT 'student_exam_marks',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.student_exam_marks
UNION ALL SELECT 'exam_results',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.exam_results
UNION ALL SELECT 'result_publications',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.result_publications
UNION ALL SELECT 'exam_audit_logs (demo refs)',
       count(*) FILTER (WHERE entity_id::text LIKE 'de000000-0000-4000-8000-%' OR examination_id::text LIKE 'de000000-0000-4000-8000-19%'),
       count(*) FILTER (WHERE (entity_id IS NULL OR entity_id::text NOT LIKE 'de000000-0000-4000-8000-%') AND (examination_id IS NULL OR examination_id::text NOT LIKE 'de000000-0000-4000-8000-19%'))
  FROM public.exam_audit_logs
UNION ALL SELECT 'fee_structures',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.fee_structures
UNION ALL SELECT 'student_scholarships',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.student_scholarships
UNION ALL SELECT 'student_fee_accounts',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.student_fee_accounts
UNION ALL SELECT 'fee_installments',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.fee_installments
UNION ALL SELECT 'fee_payments',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.fee_payments
UNION ALL SELECT 'payment_receipts',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%' OR payment_id::text LIKE 'de000000-0000-4000-8000-41%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%' AND payment_id::text NOT LIKE 'de000000-0000-4000-8000-41%')
  FROM public.payment_receipts
UNION ALL SELECT 'finance_audit_logs (demo refs)',
       count(*) FILTER (WHERE entity_id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE entity_id IS NULL OR entity_id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.finance_audit_logs
UNION ALL SELECT 'notices',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.notices
UNION ALL SELECT 'conversations',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.conversations
UNION ALL SELECT 'conversation_participants',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.conversation_participants
UNION ALL SELECT 'messages',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%')
  FROM public.messages
UNION ALL SELECT 'notifications (demo + msg/adm-trigger)',
       count(*) FILTER (WHERE id::text LIKE 'de000000-0000-4000-8000-%' OR dedupe_key LIKE 'msg_de000000-0000-4000-8000-%' OR dedupe_key LIKE 'adm_decision_de000000-0000-4000-8000-%'),
       count(*) FILTER (WHERE id::text NOT LIKE 'de000000-0000-4000-8000-%' AND COALESCE(dedupe_key, '') NOT LIKE 'msg_de000000-0000-4000-8000-%' AND COALESCE(dedupe_key, '') NOT LIKE 'adm_decision_de000000-0000-4000-8000-%')
  FROM public.notifications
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
