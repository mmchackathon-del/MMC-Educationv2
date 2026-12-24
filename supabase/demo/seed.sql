-- =============================================================================
-- MMC Education (Siksha Nepal) — Controlled Demo Data Seed Script (Phase 2)
-- File: /supabase/demo/seed.sql
-- =============================================================================
-- PURPOSE:
--   Inserts realistic, clearly fictional, interconnected Nepal education demo
--   records covering every supported module of MMC Education so presenters can
--   demonstrate the platform using the two verified live accounts:
--     - Superadmin: deepakkarki691@gmail.com
--                   (02ec02ac-685f-487c-be89-ac7fd350807e)
--     - Student:    deepak.k.xettri@gmail.com
--                   (663dd99d-ba99-4735-9c5c-7ec1b75ae5f8)
--
--   Structural demo catalog (01–27):
--     Institutions, settings, academic sessions, departments, classes, sections,
--     subjects, class-subjects, admission applications (all 5 statuses),
--     timetable periods & entries, LMS courses/modules/chapters/lessons/
--     resources/assignments, grading configs/boundaries, examinations/classes/
--     schedules/components, finance catalog (fee structures, discounts,
--     scholarships), notices (all 4 statuses), and institution inquiries.
--
--   User-bound presentation records (28–46, ONLY when both verified live
--   accounts exist with expected UUID, email, primary_role, and active status):
--     - institution_memberships (super_admin linked to DEMO-SVMS-01 strictly
--       as institution_admin so students can message them; student linked as
--       student; DEMO-ATC-02 intentionally left un-enrolled for live student
--       browse/verification demo)
--     - student_enrollments, attendance_records
--     - lms_course_enrollments, lms_lesson_progress,
--       lms_assignment_submissions ('submitted', ready for live grading),
--       lms_discussions (thread + reply)
--     - Final Term Exam 2081 — Published (Demo) with student_exam_marks
--       ('submitted'), exam_results ('pass', GPA 3.80 / A), result_publications
--     - student_scholarships, student_fee_accounts, fee_installments,
--       fee_payments, payment_receipts — ALL clearly labeled
--       [DEMO — NOT A REAL TRANSACTION]
--     - conversations, conversation_participants, messages, notifications
--
-- EXECUTION CONTEXT (IMPORTANT):
--   - Run MANUALLY inside the Supabase SQL Editor (trusted postgres/admin role).
--   - Do NOT run through anon/authenticated client APIs and do NOT disable RLS.
--   - Keep this file outside /supabase/migrations/ (never auto-run on deploy).
--   - Requires migrations 0001 through 0015 applied first.
--
-- DEMO RECORD IDENTIFICATION & OWNERSHIP:
--   - Every explicitly inserted row uses a reserved deterministic UUID in the
--     RFC 4122 v4 namespace: de000000-0000-4000-8000-<12-hex-suffix>.
--   - Institution codes use unique prefixes: DEMO-SVMS-01, DEMO-ATC-02, DEMO-LCA-03.
--   - All fictional emails use the RFC 2606 reserved domain @example.invalid.
--   - All fictional phones use placeholder ranges (+977-01-55501xx / +977-9800000xxx).
--   - Trigger-created companion rows (institution_settings, activity_logs,
--     exam_audit_logs, finance_audit_logs, message notifications) remain strictly
--     linked to the demo institution UUIDs and de000000-0000-4000-8000-% IDs.
--
-- IDEMPOTENCY & SAFETY:
--   - Wrapped in a single transaction (BEGIN ... COMMIT).
--   - Uses INSERT ... SELECT ... WHERE NOT EXISTS (...) so re-running never
--     creates duplicates, never overwrites customized rows, and never re-fires
--     audit triggers on already-seeded records.
--   - Never inserts into auth.users, never creates fake profiles, never alters
--     real users' primary_role, account_status, full_name, or email, never
--     grants super_admin privileges, and never touches non-demo institutions.
--   - If either verified live account is absent (e.g., staging DB), the
--     user-bound block emits a NOTICE and skips cleanly without failing.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Institutions (3 fictional Nepal institutions: 2 active, 1 inactive)
--    Note: trg_institution_after_insert automatically creates default rows in
--    public.institution_settings and public.activity_logs for each new row.
-- -----------------------------------------------------------------------------
INSERT INTO public.institutions (
  id, name, code, registration_number, institution_type,
  province, district, municipality, ward, address,
  email, phone, website, description, is_active
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Sagarmatha Valley Model School (Demo)',
    'DEMO-SVMS-01',
    'DEMO-REG-KTM-2082',
    'higher_secondary'::public.institution_type,
    'Bagmati',
    'Kathmandu',
    'Kathmandu Metropolitan City',
    '10',
    'Demo Baneshwor Road, Block A (Fictional)',
    'office.svms@example.invalid',
    '+977-01-5550101',
    'https://svms-demo.example.invalid',
    'Fictional sample higher secondary school seeded for MMC Education testing.',
    true
  ),
  (
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Annapurna Technical Campus (Demo)',
    'DEMO-ATC-02',
    'DEMO-REG-KSK-2082',
    'technical'::public.institution_type,
    'Gandaki',
    'Kaski',
    'Pokhara Metropolitan City',
    '08',
    'Demo Lakeside Technical Lane (Fictional)',
    'info.atc@example.invalid',
    '+977-061-5550202',
    'https://atc-demo.example.invalid',
    'Fictional sample technical campus seeded for MMC Education testing.',
    true
  ),
  (
    'de000000-0000-4000-8000-010000000003'::uuid,
    'Lumbini Community Academy (Demo)',
    'DEMO-LCA-03',
    'DEMO-REG-RPD-2082',
    'campus'::public.institution_type,
    'Lumbini',
    'Rupandehi',
    'Butwal Sub-Metropolitan City',
    '04',
    'Demo Siddhartha Marg (Fictional)',
    'admin.lca@example.invalid',
    '+977-071-5550303',
    'https://lca-demo.example.invalid',
    'Fictional inactive community campus for testing institution status filters.',
    false
  )
) AS v(
  id, name, code, registration_number, institution_type,
  province, district, municipality, ward, address,
  email, phone, website, description, is_active
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.institutions existing
  WHERE existing.id = v.id OR existing.code = v.code
);

-- Configure initial institution_settings only if the demo row still carries
-- untouched defaults created by trg_institution_after_insert (never overwrites
-- settings after an admin customizes them in the UI).
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.institutions
    WHERE id = 'de000000-0000-4000-8000-010000000001'::uuid
      AND code = 'DEMO-SVMS-01'
  ) THEN
    -- Apply English default language only when untouched trigger defaults
    -- from trg_institution_after_insert are still present in this creation txn.
    UPDATE public.institution_settings s
    SET default_language = 'en',
        notification_email = 'office.svms@example.invalid'
    WHERE s.institution_id = 'de000000-0000-4000-8000-010000000001'::uuid
      AND s.calendar_system = 'bs'
      AND s.default_language = 'ne'
      AND s.grading_scale = 'gpa_4'
      AND s.updated_at = (
        SELECT i.created_at FROM public.institutions i
        WHERE i.id = s.institution_id
      );
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.institutions
    WHERE id = 'de000000-0000-4000-8000-010000000002'::uuid
      AND code = 'DEMO-ATC-02'
  ) THEN
    -- Apply AD/English/percentage defaults only when updated_at matches creation
    -- (i.e. freshly inserted by trg_institution_after_insert in this run).
    UPDATE public.institution_settings s
    SET calendar_system = 'ad',
        default_language = 'en',
        grading_scale = 'percentage',
        attendance_mode = 'period',
        notification_email = 'info.atc@example.invalid'
    WHERE s.institution_id = 'de000000-0000-4000-8000-010000000002'::uuid
      AND s.calendar_system = 'bs'
      AND s.default_language = 'ne'
      AND s.grading_scale = 'gpa_4'
      AND s.updated_at = (
        SELECT i.created_at FROM public.institutions i
        WHERE i.id = s.institution_id
      );
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Academic Sessions (completed + active current session per active demo inst)
-- -----------------------------------------------------------------------------
INSERT INTO public.academic_sessions (
  id, institution_id, name, calendar_system, start_date, end_date, is_current, status
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-020000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    '2081 BS (Demo)', 'bs', DATE '2024-04-13', DATE '2025-04-12', false, 'completed'::public.session_status
  ),
  (
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    '2082 BS (Demo)', 'bs', DATE '2025-04-14', DATE '2026-04-13', true, 'active'::public.session_status
  ),
  (
    'de000000-0000-4000-8000-020000000003'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    '2025 AD (Demo)', 'ad', DATE '2025-01-01', DATE '2025-12-31', false, 'completed'::public.session_status
  ),
  (
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    '2026 AD (Demo)', 'ad', DATE '2026-01-01', DATE '2026-12-31', true, 'active'::public.session_status
  )
) AS v(id, institution_id, name, calendar_system, start_date, end_date, is_current, status)
WHERE NOT EXISTS (
  SELECT 1 FROM public.academic_sessions existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.name = v.name)
);

-- -----------------------------------------------------------------------------
-- 3. Departments
-- -----------------------------------------------------------------------------
INSERT INTO public.departments (
  id, institution_id, name, code, head_user_id, description, is_active
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-030000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Science & Technology (Demo)', 'SCI-DEMO', NULL::uuid,
    'Physics, Chemistry, Biology, and Secondary Science labs.', true
  ),
  (
    'de000000-0000-4000-8000-030000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Mathematics & Computing (Demo)', 'MATH-DEMO', NULL::uuid,
    'Core mathematics, optional mathematics, and computer science.', true
  ),
  (
    'de000000-0000-4000-8000-030000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Languages & Humanities (Demo)', 'LANG-DEMO', NULL::uuid,
    'English, Nepali, and Social Studies curriculum group.', true
  ),
  (
    'de000000-0000-4000-8000-030000000004'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Information Technology (Demo)', 'IT-DEMO', NULL::uuid,
    'Software engineering, databases, and network administration.', true
  ),
  (
    'de000000-0000-4000-8000-030000000005'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Civil Engineering (Demo)', 'CE-DEMO', NULL::uuid,
    'Surveying, structural drawing, and construction technology.', true
  )
) AS v(id, institution_id, name, code, head_user_id, description, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.departments existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

-- -----------------------------------------------------------------------------
-- 4. Academic Classes & Sections
-- -----------------------------------------------------------------------------
INSERT INTO public.academic_classes (
  id, institution_id, session_id, department_id, name, grade_level,
  section, class_teacher_id, capacity, education_level, room_number, is_active
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-040000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-030000000001'::uuid,
    'Grade 9', '9', 'A', NULL::uuid, 40, 'secondary'::public.education_level, 'Room 101', true
  ),
  (
    'de000000-0000-4000-8000-040000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-030000000001'::uuid,
    'Grade 10', '10', 'A', NULL::uuid, 40, 'secondary'::public.education_level, 'Room 102', true
  ),
  (
    'de000000-0000-4000-8000-040000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-030000000001'::uuid,
    'Grade 11 Science', '11', 'A', NULL::uuid, 36, 'higher_secondary'::public.education_level, 'Room 201', true
  ),
  (
    'de000000-0000-4000-8000-040000000004'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-030000000004'::uuid,
    'Diploma IT Sem 1', 'Semester 1', 'A', NULL::uuid, 48, 'college_university'::public.education_level, 'Lab 1', true
  ),
  (
    'de000000-0000-4000-8000-040000000005'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-030000000005'::uuid,
    'Diploma Civil Sem 1', 'Semester 1', 'A', NULL::uuid, 45, 'college_university'::public.education_level, 'Hall B', true
  )
) AS v(
  id, institution_id, session_id, department_id, name, grade_level,
  section, class_teacher_id, capacity, education_level, room_number, is_active
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.academic_classes existing
  WHERE existing.id = v.id
     OR (
       existing.institution_id = v.institution_id
       AND existing.session_id IS NOT DISTINCT FROM v.session_id
       AND existing.name = v.name
       AND existing.section = v.section
     )
);

INSERT INTO public.class_sections (
  id, institution_id, class_id, name, room_number, capacity, class_teacher_id, is_active
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-050000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000001'::uuid, 'A', 'Room 101', 40, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000001'::uuid, 'B', 'Room 103', 40, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'A', 'Room 102', 40, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'B', 'Room 104', 40, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000003'::uuid, 'A', 'Room 201', 36, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'A', 'Lab 1', 48, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000005'::uuid, 'A', 'Hall B', 45, NULL::uuid, true)
) AS v(id, institution_id, class_id, name, room_number, capacity, class_teacher_id, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.class_sections existing
  WHERE existing.id = v.id
     OR (existing.class_id = v.class_id AND existing.name = v.name)
);

-- -----------------------------------------------------------------------------
-- 5. Subjects & Class-Subject Mappings
-- -----------------------------------------------------------------------------
INSERT INTO public.subjects (
  id, institution_id, department_id, name, code, education_level,
  credit_hours, subject_type, description, is_active
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-060000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000002'::uuid, 'Compulsory Mathematics', 'MATH-10-D', 'secondary'::public.education_level, 5.0, 'compulsory'::public.subject_type, 'Algebra, geometry, trigonometry, and statistics.', true),
  ('de000000-0000-4000-8000-060000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000001'::uuid, 'Science & Technology', 'SCI-10-D', 'secondary'::public.education_level, 5.0, 'compulsory'::public.subject_type, 'Integrated physics, chemistry, biology, and practical lab work.', true),
  ('de000000-0000-4000-8000-060000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000003'::uuid, 'English Literature & Grammar', 'ENG-10-D', 'secondary'::public.education_level, 4.0, 'compulsory'::public.subject_type, 'Reading comprehension, academic writing, and speaking.', true),
  ('de000000-0000-4000-8000-060000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000002'::uuid, 'Computer Science (Optional)', 'COMP-10-D', 'secondary'::public.education_level, 4.0, 'optional'::public.subject_type, 'Networking basics, DBMS concepts, and structured programming.', true),
  ('de000000-0000-4000-8000-060000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000001'::uuid, 'Physics (Grade 11)', 'PHY-11-D', 'higher_secondary'::public.education_level, 5.0, 'compulsory'::public.subject_type, 'Mechanics, optics, electricity, and laboratory experiments.', true),
  ('de000000-0000-4000-8000-060000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000004'::uuid, 'Programming Fundamentals', 'IT-101-D', 'college_university'::public.education_level, 4.0, 'compulsory'::public.subject_type, 'Problem solving, control structures, and functions.', true),
  ('de000000-0000-4000-8000-060000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000004'::uuid, 'Database Systems', 'IT-102-D', 'college_university'::public.education_level, 3.0, 'compulsory'::public.subject_type, 'Relational modeling, normalization, and SQL queries.', true),
  ('de000000-0000-4000-8000-060000000008'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000005'::uuid, 'Engineering Drawing', 'CE-101-D', 'college_university'::public.education_level, 3.0, 'compulsory'::public.subject_type, 'Orthographic projection, scales, and CAD fundamentals.', true)
) AS v(id, institution_id, department_id, name, code, education_level, credit_hours, subject_type, description, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.subjects existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

INSERT INTO public.class_subjects (
  id, institution_id, class_id, section_id, subject_id, teacher_user_id, weekly_periods
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-070000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000001'::uuid, NULL::uuid, 6),
  ('de000000-0000-4000-8000-070000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000002'::uuid, NULL::uuid, 6),
  ('de000000-0000-4000-8000-070000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000003'::uuid, NULL::uuid, 5),
  ('de000000-0000-4000-8000-070000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000004'::uuid, NULL::uuid, 4),
  ('de000000-0000-4000-8000-070000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000003'::uuid, 'de000000-0000-4000-8000-050000000005'::uuid, 'de000000-0000-4000-8000-060000000005'::uuid, NULL::uuid, 6),
  ('de000000-0000-4000-8000-070000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid, 'de000000-0000-4000-8000-060000000006'::uuid, NULL::uuid, 5),
  ('de000000-0000-4000-8000-070000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid, 'de000000-0000-4000-8000-060000000007'::uuid, NULL::uuid, 4),
  ('de000000-0000-4000-8000-070000000008'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000005'::uuid, 'de000000-0000-4000-8000-050000000007'::uuid, 'de000000-0000-4000-8000-060000000008'::uuid, NULL::uuid, 4)
) AS v(id, institution_id, class_id, section_id, subject_id, teacher_user_id, weekly_periods)
WHERE NOT EXISTS (
  SELECT 1 FROM public.class_subjects existing
  WHERE existing.id = v.id
     OR (
       existing.class_id = v.class_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
       AND existing.subject_id = v.subject_id
     )
);

-- -----------------------------------------------------------------------------
-- 6. Student Admission / Verification Applications (ALL 5 admission_status values)
--    student_user_id is intentionally NULL (no fake auth.users inserted).
-- -----------------------------------------------------------------------------
INSERT INTO public.admission_applications (
  id, institution_id, session_id, applicant_name, date_of_birth, gender,
  guardian_name, guardian_phone, guardian_email, target_class_id,
  previous_school, address, status, student_user_id, notes
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-080000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'Aarav Fictional Shrestha', DATE '2010-05-14', 'male',
    'Ramesh Fictional Shrestha', '+977-9800000101', 'ramesh.shrestha.demo@example.invalid',
    'de000000-0000-4000-8000-040000000002'::uuid,
    'Demo Sunrise Basic School', 'Baneshwor, Kathmandu (Fictional)',
    'submitted'::public.admission_status, NULL::uuid,
    'Awaiting initial document verification in Academics > Admissions.'
  ),
  (
    'de000000-0000-4000-8000-080000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'Bipana Fictional Magar', DATE '2009-11-22', 'female',
    'Kamala Fictional Magar', '+977-9800000102', 'kamala.magar.demo@example.invalid',
    'de000000-0000-4000-8000-040000000003'::uuid,
    'Demo Valley Public School', 'Koteshwor, Kathmandu (Fictional)',
    'under_review'::public.admission_status, NULL::uuid,
    'Grade 10 transcript checked; entrance placement pending review.'
  ),
  (
    'de000000-0000-4000-8000-080000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'Dipesh Fictional Tamang', DATE '2011-02-08', 'male',
    'Surya Fictional Tamang', '+977-9800000103', 'surya.tamang.demo@example.invalid',
    'de000000-0000-4000-8000-040000000001'::uuid,
    'Demo Hillcrest Academy', 'Chabahil, Kathmandu (Fictional)',
    'accepted'::public.admission_status, NULL::uuid,
    'Approved by sample admissions desk; awaiting student account registration.'
  ),
  (
    'de000000-0000-4000-8000-080000000004'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'Nisha Fictional Gurung', DATE '2009-07-30', 'female',
    'Hari Fictional Gurung', '+977-9800000104', 'hari.gurung.demo@example.invalid',
    'de000000-0000-4000-8000-040000000003'::uuid,
    'Demo Lakeview School', 'Patan, Lalitpur (Fictional)',
    'rejected'::public.admission_status, NULL::uuid,
    'Demo rejected request: required transfer certificate missing at review.'
  ),
  (
    'de000000-0000-4000-8000-080000000005'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'Pratik Fictional Tharu', DATE '2008-03-19', 'male',
    'Laxmi Fictional Tharu', '+977-9800000105', 'laxmi.tharu.demo@example.invalid',
    'de000000-0000-4000-8000-040000000004'::uuid,
    'Demo Pokhara Technical School', 'Lakeside, Pokhara (Fictional)',
    'enrolled'::public.admission_status, NULL::uuid,
    'Demo enrolled applicant awaiting link to a real test student account.'
  ),
  (
    'de000000-0000-4000-8000-080000000006'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'Samikshya Fictional Poudel', DATE '2008-09-05', 'female',
    'Gopal Fictional Poudel', '+977-9800000106', 'gopal.poudel.demo@example.invalid',
    'de000000-0000-4000-8000-040000000005'::uuid,
    'Demo Gandaki Secondary', 'New Road, Pokhara (Fictional)',
    'submitted'::public.admission_status, NULL::uuid,
    'Pending review for Diploma Civil Engineering Semester 1.'
  )
) AS v(
  id, institution_id, session_id, applicant_name, date_of_birth, gender,
  guardian_name, guardian_phone, guardian_email, target_class_id,
  previous_school, address, status, student_user_id, notes
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.admission_applications existing WHERE existing.id = v.id
);

-- -----------------------------------------------------------------------------
-- 7. Timetable Periods & Entries (Nepal Sunday=0 .. Thursday=4; no room conflicts)
-- -----------------------------------------------------------------------------
INSERT INTO public.timetable_periods (
  id, institution_id, name, period_number, start_time, end_time, is_break
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Period 1', 1, TIME '10:00', TIME '10:45', false),
  ('de000000-0000-4000-8000-090000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Period 2', 2, TIME '10:45', TIME '11:30', false),
  ('de000000-0000-4000-8000-090000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Tiffin Break', 3, TIME '11:30', TIME '12:00', true),
  ('de000000-0000-4000-8000-090000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Period 3', 4, TIME '12:00', TIME '12:45', false),
  ('de000000-0000-4000-8000-090000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Period 4', 5, TIME '12:45', TIME '13:30', false),
  ('de000000-0000-4000-8000-090000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'Lecture 1', 1, TIME '07:00', TIME '08:00', false),
  ('de000000-0000-4000-8000-090000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'Lecture 2', 2, TIME '08:00', TIME '09:00', false),
  ('de000000-0000-4000-8000-090000000008'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'Break', 3, TIME '09:00', TIME '09:30', true),
  ('de000000-0000-4000-8000-090000000009'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'Lab Session', 4, TIME '09:30', TIME '11:00', false)
) AS v(id, institution_id, name, period_number, start_time, end_time, is_break)
WHERE NOT EXISTS (
  SELECT 1 FROM public.timetable_periods existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.period_number = v.period_number)
);

INSERT INTO public.timetable_entries (
  id, institution_id, session_id, class_id, section_id,
  day_of_week, period_id, subject_id, teacher_user_id, room_number
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-100000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 0, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000001'::uuid, NULL::uuid, 'Room 102'),
  ('de000000-0000-4000-8000-100000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 0, 'de000000-0000-4000-8000-090000000002'::uuid, 'de000000-0000-4000-8000-060000000002'::uuid, NULL::uuid, 'Room 102'),
  ('de000000-0000-4000-8000-100000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 1, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000003'::uuid, NULL::uuid, 'Room 102'),
  ('de000000-0000-4000-8000-100000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 1, 'de000000-0000-4000-8000-090000000004'::uuid, 'de000000-0000-4000-8000-060000000004'::uuid, NULL::uuid, 'Computer Lab'),
  ('de000000-0000-4000-8000-100000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000003'::uuid, 'de000000-0000-4000-8000-050000000005'::uuid, 0, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000005'::uuid, NULL::uuid, 'Room 201'),
  ('de000000-0000-4000-8000-100000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid, 0, 'de000000-0000-4000-8000-090000000006'::uuid, 'de000000-0000-4000-8000-060000000006'::uuid, NULL::uuid, 'Lab 1'),
  ('de000000-0000-4000-8000-100000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid, 0, 'de000000-0000-4000-8000-090000000009'::uuid, 'de000000-0000-4000-8000-060000000007'::uuid, NULL::uuid, 'Lab 1')
) AS v(id, institution_id, session_id, class_id, section_id, day_of_week, period_id, subject_id, teacher_user_id, room_number)
WHERE NOT EXISTS (
  SELECT 1 FROM public.timetable_entries existing
  WHERE existing.id = v.id
     OR (
       existing.class_id = v.class_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
       AND existing.day_of_week = v.day_of_week
       AND existing.period_id = v.period_id
     )
);

-- -----------------------------------------------------------------------------
-- 8. LMS Courses, Modules, Chapters, Lessons, External Resources & Assignments
-- -----------------------------------------------------------------------------
INSERT INTO public.lms_courses (
  id, institution_id, class_id, section_id, subject_id, instructor_id,
  title, code, description, status, available_from, available_until,
  discussions_enabled, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-110000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-040000000002'::uuid,
    'de000000-0000-4000-8000-050000000003'::uuid,
    'de000000-0000-4000-8000-060000000001'::uuid,
    NULL::uuid,
    'Grade 10 Mathematics (Demo)', 'DEMO-M10',
    'Core secondary mathematics units covering sets, algebra, geometry, and statistics.',
    'published'::public.course_status, DATE '2025-04-14', NULL::date,
    true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-110000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-040000000002'::uuid,
    'de000000-0000-4000-8000-050000000003'::uuid,
    'de000000-0000-4000-8000-060000000002'::uuid,
    NULL::uuid,
    'Grade 10 Science & Technology (Demo)', 'DEMO-S10',
    'Force, pressure, electricity, chemical reactions, and environmental science.',
    'published'::public.course_status, DATE '2025-04-14', NULL::date,
    true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-110000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-040000000003'::uuid,
    'de000000-0000-4000-8000-050000000005'::uuid,
    'de000000-0000-4000-8000-060000000005'::uuid,
    NULL::uuid,
    'Grade 11 Physics Lab Preparation (Demo Draft)', 'DEMO-P11',
    'Draft course outline prepared for instructor review before publishing.',
    'draft'::public.course_status, DATE '2025-05-01', NULL::date,
    true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-110000000004'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-040000000004'::uuid,
    'de000000-0000-4000-8000-050000000006'::uuid,
    'de000000-0000-4000-8000-060000000007'::uuid,
    NULL::uuid,
    'Relational Database Systems (Demo)', 'DEMO-IT102',
    'ER modeling, normalization, SQL querying, and access control fundamentals.',
    'published'::public.course_status, DATE '2026-01-01', NULL::date,
    true, NULL::uuid
  )
) AS v(
  id, institution_id, class_id, section_id, subject_id, instructor_id,
  title, code, description, status, available_from, available_until,
  discussions_enabled, created_by
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.lms_courses existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

-- Keep previously seeded demo courses visible past 2026-04-13 without overwriting custom dates.
UPDATE public.lms_courses
SET available_until = NULL
WHERE id IN (
  'de000000-0000-4000-8000-110000000001'::uuid,
  'de000000-0000-4000-8000-110000000002'::uuid,
  'de000000-0000-4000-8000-110000000003'::uuid,
  'de000000-0000-4000-8000-110000000004'::uuid
)
  AND available_until IN (DATE '2026-04-13', DATE '2026-12-31');

INSERT INTO public.lms_modules (id, institution_id, course_id, title, description, sort_order)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-120000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-110000000001'::uuid, 'Module 1: Sets & Arithmetic', 'Venn diagrams, cardinality, compound interest, and population growth.', 1),
  ('de000000-0000-4000-8000-120000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-110000000002'::uuid, 'Module 1: Force & Gravitation', 'Newton''s law of universal gravitation, mass vs weight, and free fall.', 1),
  ('de000000-0000-4000-8000-120000000003'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-110000000004'::uuid, 'Module 1: Relational Modeling & SQL', 'Tables, primary/foreign keys, and safe SELECT/JOIN queries.', 1)
) AS v(id, institution_id, course_id, title, description, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM public.lms_modules existing WHERE existing.id = v.id);

INSERT INTO public.lms_chapters (id, institution_id, course_id, module_id, title, sort_order)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-130000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-110000000001'::uuid, 'de000000-0000-4000-8000-120000000001'::uuid, 'Chapter 1.1: Operations on Sets', 1),
  ('de000000-0000-4000-8000-130000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-110000000002'::uuid, 'de000000-0000-4000-8000-120000000002'::uuid, 'Chapter 1.1: Universal Gravitation', 1),
  ('de000000-0000-4000-8000-130000000003'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-110000000004'::uuid, 'de000000-0000-4000-8000-120000000003'::uuid, 'Chapter 1.1: Keys and Constraints', 1)
) AS v(id, institution_id, course_id, module_id, title, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM public.lms_chapters existing WHERE existing.id = v.id);

INSERT INTO public.lms_lessons (
  id, institution_id, course_id, module_id, chapter_id,
  title, content_type, body_text, duration_minutes, sort_order, is_published
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-140000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000001'::uuid,
    'de000000-0000-4000-8000-120000000001'::uuid,
    'de000000-0000-4000-8000-130000000001'::uuid,
    'Union, Intersection, and Cardinality',
    'text'::public.lesson_content_type,
    'Sample lesson reviewing n(A U B) = n(A) + n(B) - n(A n B) with two-set and three-set Venn diagram examples.',
    35, 1, true
  ),
  (
    'de000000-0000-4000-8000-140000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000001'::uuid,
    'de000000-0000-4000-8000-120000000001'::uuid,
    'de000000-0000-4000-8000-130000000001'::uuid,
    'Word Problems with Three Sets',
    'text'::public.lesson_content_type,
    'Worked survey problems demonstrating step-by-step set region labeling and answer verification.',
    40, 2, true
  ),
  (
    'de000000-0000-4000-8000-140000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000002'::uuid,
    'de000000-0000-4000-8000-120000000002'::uuid,
    'de000000-0000-4000-8000-130000000002'::uuid,
    'Newton''s Law of Gravitation',
    'text'::public.lesson_content_type,
    'Introduces F = G * m1 * m2 / r^2 and compares gravitational acceleration at sea level versus high altitude.',
    45, 1, true
  ),
  (
    'de000000-0000-4000-8000-140000000004'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-110000000004'::uuid,
    'de000000-0000-4000-8000-120000000003'::uuid,
    'de000000-0000-4000-8000-130000000003'::uuid,
    'Primary Keys, Foreign Keys, and Cascading Rules',
    'text'::public.lesson_content_type,
    'Explains referential integrity with ON DELETE CASCADE vs ON DELETE SET NULL vs ON DELETE RESTRICT.',
    50, 1, true
  )
) AS v(
  id, institution_id, course_id, module_id, chapter_id,
  title, content_type, body_text, duration_minutes, sort_order, is_published
)
WHERE NOT EXISTS (SELECT 1 FROM public.lms_lessons existing WHERE existing.id = v.id);

INSERT INTO public.lms_resources (
  id, institution_id, course_id, lesson_id, title, resource_type,
  external_url, alt_text, allow_download, uploaded_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-150000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000001'::uuid,
    'de000000-0000-4000-8000-140000000001'::uuid,
    'Sets Practice Worksheet (Demo Link)',
    'external_link'::public.lms_resource_type,
    'https://docs-demo.example.invalid/math/sets-worksheet',
    'Sample reference link (non-functional placeholder domain).',
    true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-150000000002'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-110000000004'::uuid,
    'de000000-0000-4000-8000-140000000004'::uuid,
    'ERD Normalization Cheat Sheet (Demo Link)',
    'external_link'::public.lms_resource_type,
    'https://docs-demo.example.invalid/it/erd-cheatsheet',
    'Sample reference link (non-functional placeholder domain).',
    true, NULL::uuid
  )
) AS v(id, institution_id, course_id, lesson_id, title, resource_type, external_url, alt_text, allow_download, uploaded_by)
WHERE NOT EXISTS (SELECT 1 FROM public.lms_resources existing WHERE existing.id = v.id);

INSERT INTO public.lms_assignments (
  id, institution_id, course_id, lesson_id, title, description,
  due_at, max_marks, allow_resubmission, is_published, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-160000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000001'::uuid,
    'de000000-0000-4000-8000-140000000002'::uuid,
    'Exercise 1: Venn Diagram Survey Problems (Demo)',
    'Solve five fictional school survey problems and show complete cardinality steps.',
    TIMESTAMPTZ '2026-03-15 17:00:00+05:45', 25.00, true, true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-160000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-110000000002'::uuid,
    'de000000-0000-4000-8000-140000000003'::uuid,
    'Lab Report: Measuring Weight & Acceleration (Demo)',
    'Submit a concise summary comparing mass and weight across elevation values.',
    TIMESTAMPTZ '2026-03-22 17:00:00+05:45', 20.00, false, true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-160000000003'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-110000000004'::uuid,
    'de000000-0000-4000-8000-140000000004'::uuid,
    'Schema Design Mini-Project (Demo)',
    'Design a normalized library borrowing schema with primary keys and foreign keys.',
    TIMESTAMPTZ '2026-05-10 17:00:00+05:45', 50.00, true, true, NULL::uuid
  )
) AS v(id, institution_id, course_id, lesson_id, title, description, due_at, max_marks, allow_resubmission, is_published, created_by)
WHERE NOT EXISTS (SELECT 1 FROM public.lms_assignments existing WHERE existing.id = v.id);

-- -----------------------------------------------------------------------------
-- 9. Grading Configs, Boundaries, Examinations, Schedules & Components
-- -----------------------------------------------------------------------------
INSERT INTO public.grading_configs (
  id, institution_id, name, description, mode, gpa_scale,
  pass_percentage, require_component_pass, use_credit_weighted_gpa,
  enable_ranking, is_default, is_active, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-170000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'NEB-Style 4.0 GPA Scale (Demo)',
    'Sample credit-weighted GPA grading configuration for demo secondary school.',
    'gpa'::public.grading_mode, 4.00, 35.00, true, true, false, true, true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-170000000002'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Percentage Evaluation Scale (Demo)',
    'Sample percentage grading configuration for technical diploma courses.',
    'percentage'::public.grading_mode, NULL::numeric, 40.00, true, false, true, true, true, NULL::uuid
  )
) AS v(
  id, institution_id, name, description, mode, gpa_scale,
  pass_percentage, require_component_pass, use_credit_weighted_gpa,
  enable_ranking, is_default, is_active, created_by
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.grading_configs existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.name = v.name)
);

INSERT INTO public.grade_boundaries (
  id, institution_id, grading_config_id, label, min_percentage, max_percentage,
  grade_point, is_passing, description, sort_order
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-180000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'A+', 90.00, 100.00, 4.00, true, 'Outstanding', 1),
  ('de000000-0000-4000-8000-180000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'A',  80.00,  89.99, 3.60, true, 'Excellent', 2),
  ('de000000-0000-4000-8000-180000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'B+', 70.00,  79.99, 3.20, true, 'Very Good', 3),
  ('de000000-0000-4000-8000-180000000004'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'B',  60.00,  69.99, 2.80, true, 'Good', 4),
  ('de000000-0000-4000-8000-180000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'C',  35.00,  59.99, 2.00, true, 'Satisfactory', 5),
  ('de000000-0000-4000-8000-180000000006'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-170000000001'::uuid, 'NG',  0.00,  34.99, 0.00, false, 'Non-Graded', 6),
  ('de000000-0000-4000-8000-180000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-170000000002'::uuid, 'Distinction', 80.00, 100.00, NULL::numeric, true, 'First Division with Distinction', 1),
  ('de000000-0000-4000-8000-180000000008'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-170000000002'::uuid, 'First',       60.00,  79.99, NULL::numeric, true, 'First Division', 2),
  ('de000000-0000-4000-8000-180000000009'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-170000000002'::uuid, 'Pass',        40.00,  59.99, NULL::numeric, true, 'Pass Division', 3),
  ('de000000-0000-4000-8000-180000000010'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-170000000002'::uuid, 'Fail',         0.00,  39.99, NULL::numeric, false, 'Below Pass Threshold', 4)
) AS v(id, institution_id, grading_config_id, label, min_percentage, max_percentage, grade_point, is_passing, description, sort_order)
WHERE NOT EXISTS (
  SELECT 1 FROM public.grade_boundaries existing
  WHERE existing.id = v.id
     OR (existing.grading_config_id = v.grading_config_id AND existing.label = v.label)
);

INSERT INTO public.examinations (
  id, institution_id, academic_session_id, grading_config_id, name,
  exam_type, description, start_date, end_date, notice_title, notice_body,
  enable_ranking, status, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-190000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-170000000001'::uuid,
    'First Term Examination 2082 (Demo)',
    'first_term'::public.exam_type,
    'Sample terminal examination schedule prepared for marks-entry testing.',
    DATE '2025-07-10', DATE '2025-07-18',
    'Exam Schedule Published (Demo)',
    'Students should arrive 15 minutes before the scheduled start time.',
    false, 'marks_entry'::public.exam_status, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-190000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-170000000001'::uuid,
    'Unit Test 2 — Grade 10 (Demo)',
    'unit_test'::public.exam_type,
    'Scheduled classroom unit test for core subjects.',
    DATE '2025-09-02', DATE '2025-09-04',
    NULL, NULL,
    false, 'scheduled'::public.exam_status, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-190000000003'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-170000000002'::uuid,
    'Mid-Semester Assessment 2026 (Demo)',
    'terminal'::public.exam_type,
    'Draft mid-semester schedule for Diploma IT Semester 1.',
    DATE '2026-04-05', DATE '2026-04-12',
    NULL, NULL,
    true, 'draft'::public.exam_status, NULL::uuid
  )
) AS v(
  id, institution_id, academic_session_id, grading_config_id, name,
  exam_type, description, start_date, end_date, notice_title, notice_body,
  enable_ranking, status, created_by
)
WHERE NOT EXISTS (SELECT 1 FROM public.examinations existing WHERE existing.id = v.id);

INSERT INTO public.exam_classes (id, institution_id, examination_id, class_id, section_id)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-200000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid),
  ('de000000-0000-4000-8000-200000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-190000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid),
  ('de000000-0000-4000-8000-200000000003'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-190000000003'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid)
) AS v(id, institution_id, examination_id, class_id, section_id)
WHERE NOT EXISTS (
  SELECT 1 FROM public.exam_classes existing
  WHERE existing.id = v.id
     OR (
       existing.examination_id = v.examination_id
       AND existing.class_id = v.class_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
     )
);

INSERT INTO public.exam_schedules (
  id, institution_id, examination_id, class_id, section_id, subject_id,
  exam_date, start_time, end_time, room_label,
  theory_full_marks, theory_pass_marks, practical_full_marks, practical_pass_marks,
  credit_hours, instructions
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-210000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000001'::uuid, DATE '2025-07-10', TIME '10:30', TIME '13:30', 'Hall A', 75.00, 27.00, 25.00, 10.00, 5.00, 'Graph paper provided in exam hall.'),
  ('de000000-0000-4000-8000-210000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 'de000000-0000-4000-8000-060000000002'::uuid, DATE '2025-07-13', TIME '10:30', TIME '13:30', 'Hall A', 75.00, 27.00, 25.00, 10.00, 5.00, 'Separate lab viva follows written exam.'),
  ('de000000-0000-4000-8000-210000000003'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-190000000003'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'de000000-0000-4000-8000-050000000006'::uuid, 'de000000-0000-4000-8000-060000000007'::uuid, DATE '2026-04-07', TIME '08:00', TIME '10:00', 'Lab 1', 60.00, 24.00, 40.00, 16.00, 3.00, 'SQL practical conducted on isolated test schema.')
) AS v(
  id, institution_id, examination_id, class_id, section_id, subject_id,
  exam_date, start_time, end_time, room_label,
  theory_full_marks, theory_pass_marks, practical_full_marks, practical_pass_marks,
  credit_hours, instructions
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.exam_schedules existing
  WHERE existing.id = v.id
     OR (
       existing.examination_id = v.examination_id
       AND existing.class_id = v.class_id
       AND existing.subject_id = v.subject_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
     )
);

INSERT INTO public.exam_assessment_components (
  id, institution_id, exam_schedule_id, name, component_kind,
  full_marks, pass_marks, weight_percentage, sort_order
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-220000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-210000000002'::uuid, 'Written Theory Paper', 'theory', 75.00, 27.00, 75.00, 1),
  ('de000000-0000-4000-8000-220000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-210000000002'::uuid, 'Science Lab Practical', 'practical', 15.00, 6.00, 15.00, 2),
  ('de000000-0000-4000-8000-220000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-210000000002'::uuid, 'Internal Project & Viva', 'internal', 10.00, 4.00, 10.00, 3)
) AS v(id, institution_id, exam_schedule_id, name, component_kind, full_marks, pass_marks, weight_percentage, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM public.exam_assessment_components existing WHERE existing.id = v.id);

-- -----------------------------------------------------------------------------
-- 10. Finance Catalog (Fee Structures, Discounts & Scholarships — NPR only)
--     Student-bound ledger rows are seeded conditionally in Section 13 below
--     and explicitly labeled [DEMO — NOT A REAL TRANSACTION].
-- -----------------------------------------------------------------------------
INSERT INTO public.fee_structures (
  id, institution_id, academic_session_id, class_id, name, category,
  frequency, amount_npr, currency, due_date, description, is_optional, is_active, created_by
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-230000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'Grade 10 Monthly Tuition (Demo)', 'tuition'::public.fee_category, 'monthly'::public.fee_billing_frequency, 4500.00, 'NPR', DATE '2025-07-01', 'Sample monthly tuition fee template.', false, true, NULL::uuid),
  ('de000000-0000-4000-8000-230000000002'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'First Term Examination Fee (Demo)', 'examination'::public.fee_category, 'term'::public.fee_billing_frequency, 1200.00, 'NPR', DATE '2025-07-05', 'Sample terminal exam fee template.', false, true, NULL::uuid),
  ('de000000-0000-4000-8000-230000000003'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, NULL::uuid, 'School Bus Transport (Demo Optional)', 'transportation'::public.fee_category, 'monthly'::public.fee_billing_frequency, 2200.00, 'NPR', DATE '2025-07-01', 'Optional sample transportation fee.', true, true, NULL::uuid),
  ('de000000-0000-4000-8000-230000000004'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'Diploma IT Semester 1 Tuition (Demo)', 'tuition'::public.fee_category, 'semester'::public.fee_billing_frequency, 28000.00, 'NPR', DATE '2026-02-15', 'Sample semester tuition template.', false, true, NULL::uuid)
) AS v(id, institution_id, academic_session_id, class_id, name, category, frequency, amount_npr, currency, due_date, description, is_optional, is_active, created_by)
WHERE NOT EXISTS (SELECT 1 FROM public.fee_structures existing WHERE existing.id = v.id);

INSERT INTO public.fee_discounts (
  id, institution_id, name, value_type, value, description, requires_approval, is_active, created_by
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-240000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'Sibling Tuition Concession (Demo)', 'percentage'::public.discount_value_type, 15.00, 'Sample discount when multiple siblings enroll.', true, true, NULL::uuid),
  ('de000000-0000-4000-8000-240000000002'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'Early Admission Rebate (Demo)', 'fixed'::public.discount_value_type, 2000.00, 'Fixed NPR concession for early semester registration.', true, true, NULL::uuid)
) AS v(id, institution_id, name, value_type, value, description, requires_approval, is_active, created_by)
WHERE NOT EXISTS (SELECT 1 FROM public.fee_discounts existing WHERE existing.id = v.id);

INSERT INTO public.scholarships (
  id, institution_id, academic_session_id, name, value_type, value,
  eligibility_notes, budget_npr, is_active, created_by
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-250000000001'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'Academic Merit Scholarship (Demo)', 'percentage'::public.discount_value_type, 50.00, 'Awarded to sample top-performing learners per term.', 250000.00, true, NULL::uuid),
  ('de000000-0000-4000-8000-250000000002'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'Community Technical Grant (Demo)', 'fixed'::public.discount_value_type, 10000.00, 'Need-based sample grant for technical diploma students.', 150000.00, true, NULL::uuid)
) AS v(id, institution_id, academic_session_id, name, value_type, value, eligibility_notes, budget_npr, is_active, created_by)
WHERE NOT EXISTS (SELECT 1 FROM public.scholarships existing WHERE existing.id = v.id);

-- -----------------------------------------------------------------------------
-- 11. Communication Notices (ALL 4 notice_status values & ALL 5 audiences)
-- -----------------------------------------------------------------------------
INSERT INTO public.notices (
  id, institution_id, title, body, audience, target_class_id,
  status, priority, scheduled_for, published_at, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-260000000001'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Welcome to Academic Session 2082 BS (Demo)',
    'Sample published announcement visible across the entire institution for testing the Communication Notices tab.',
    'institution_all'::public.notice_audience, NULL::uuid,
    'published'::public.notice_status, 'normal',
    NULL::timestamptz, TIMESTAMPTZ '2025-04-14 09:00:00+05:45', NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000002'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Grade 10 Practical Lab Guidelines (Demo)',
    'Class-specific published notice reminding Grade 10 Section A learners to bring lab notebooks on Tuesday.',
    'class_specific'::public.notice_audience, 'de000000-0000-4000-8000-040000000002'::uuid,
    'published'::public.notice_status, 'high',
    NULL::timestamptz, TIMESTAMPTZ '2025-07-01 10:00:00+05:45', NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000003'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Faculty Meeting Draft Agenda (Demo)',
    'Draft notice for teachers covering exam moderation checklists before publication.',
    'teachers'::public.notice_audience, NULL::uuid,
    'draft'::public.notice_status, 'normal',
    NULL::timestamptz, NULL::timestamptz, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000004'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Parent-Teacher Conference Reminder (Demo)',
    'Scheduled notice for parents announcing the upcoming term review meeting.',
    'parents'::public.notice_audience, NULL::uuid,
    'scheduled'::public.notice_status, 'normal',
    TIMESTAMPTZ '2026-08-01 09:00:00+05:45', NULL::timestamptz, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000005'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Past Semester Orientation Summary (Demo)',
    'Archived sample notice for Diploma IT students from previous intake.',
    'students'::public.notice_audience, NULL::uuid,
    'archived'::public.notice_status, 'low',
    NULL::timestamptz, TIMESTAMPTZ '2025-01-10 08:00:00+05:45', NULL::uuid
  )
) AS v(
  id, institution_id, title, body, audience, target_class_id,
  status, priority, scheduled_for, published_at, created_by
)
WHERE NOT EXISTS (SELECT 1 FROM public.notices existing WHERE existing.id = v.id);

-- -----------------------------------------------------------------------------
-- 12. Institution Inquiries (ALL 4 statuses — visible to active super_admin)
--     All emails use @example.invalid; reviewed_by is NULL.
-- -----------------------------------------------------------------------------
INSERT INTO public.institution_inquiries (
  id, full_name, institution_name, email, phone, role, message, status, reviewed_by, reviewed_at
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-270000000001'::uuid,
    'Maya Fictional Thapa', 'Demo Everest Secondary School',
    'maya.thapa.demo@example.invalid', '+977-9800000201', 'administrator',
    'Fictional sample inquiry requesting onboarding information for 400 students.',
    'new', NULL::uuid, NULL::timestamptz
  ),
  (
    'de000000-0000-4000-8000-270000000002'::uuid,
    'Binod Fictional Rai', 'Demo Koshi Science College',
    'binod.rai.demo@example.invalid', '+977-9800000202', 'teacher',
    'Fictional sample inquiry asking about LMS lesson resources and exam scheduling.',
    'reviewed', NULL::uuid, TIMESTAMPTZ '2025-05-12 11:00:00+05:45'
  ),
  (
    'de000000-0000-4000-8000-270000000003'::uuid,
    'Sunita Fictional Karki', 'Demo Terai Technical Institute',
    'sunita.karki.demo@example.invalid', '+977-9800000203', 'administrator',
    'Fictional sample inquiry following up on Nepali/English bilingual interface options.',
    'contacted', NULL::uuid, TIMESTAMPTZ '2025-05-15 14:30:00+05:45'
  ),
  (
    'de000000-0000-4000-8000-270000000004'::uuid,
    'Rajan Fictional Adhikari', 'Demo Karnali Community School',
    'rajan.adhikari.demo@example.invalid', '+977-9800000204', 'parent',
    'Fictional archived sample inquiry testing inquiry status filters.',
    'archived', NULL::uuid, TIMESTAMPTZ '2025-05-18 16:00:00+05:45'
  )
) AS v(id, full_name, institution_name, email, phone, role, message, status, reviewed_by, reviewed_at)
WHERE NOT EXISTS (SELECT 1 FROM public.institution_inquiries existing WHERE existing.id = v.id);

-- -----------------------------------------------------------------------------
-- 13. Phase 2 User-Bound Interconnected Presentation Data (Prefixes 28–46)
--     Strictly guarded on the two verified live accounts (never modifies
--     profiles.primary_role, account_status, full_name, or email).
--     Leaves DEMO-ATC-02 (010000000002) un-enrolled so the student can also
--     demonstrate browsing another active institution and submitting a live
--     verification request from /dashboard/profile.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_super_id   constant uuid := '02ec02ac-685f-487c-be89-ac7fd350807e'::uuid;
  v_student_id constant uuid := '663dd99d-ba99-4735-9c5c-7ec1b75ae5f8'::uuid;
  v_svms_id    constant uuid := 'de000000-0000-4000-8000-010000000001'::uuid;
  v_sess_2081  constant uuid := 'de000000-0000-4000-8000-020000000001'::uuid;
  v_sess_2082  constant uuid := 'de000000-0000-4000-8000-020000000002'::uuid;
  v_cls_g10    constant uuid := 'de000000-0000-4000-8000-040000000002'::uuid;
  v_sec_g10a   constant uuid := 'de000000-0000-4000-8000-050000000003'::uuid;
  v_sub_math   constant uuid := 'de000000-0000-4000-8000-060000000001'::uuid;
  v_sub_sci    constant uuid := 'de000000-0000-4000-8000-060000000002'::uuid;
  v_course_m10 constant uuid := 'de000000-0000-4000-8000-110000000001'::uuid;
  v_course_s10 constant uuid := 'de000000-0000-4000-8000-110000000002'::uuid;
  v_grad_cfg   constant uuid := 'de000000-0000-4000-8000-170000000001'::uuid;
  v_exam_pub   constant uuid := 'de000000-0000-4000-8000-190000000004'::uuid;
  v_super_ok   boolean := false;
  v_student_ok boolean := false;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_super_id
      AND lower(email) = 'deepakkarki691@gmail.com'
      AND primary_role = 'super_admin'::public.app_role
      AND account_status = 'active'::public.account_status
  ) INTO v_super_ok;

  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_student_id
      AND lower(email) = 'deepak.k.xettri@gmail.com'
      AND primary_role = 'student'::public.app_role
      AND account_status = 'active'::public.account_status
  ) INTO v_student_ok;

  IF NOT (v_super_ok AND v_student_ok) THEN
    RAISE NOTICE
      'Skipping Section 13 user-bound demo records (super_admin_ok=%, student_ok=%). Structural demo catalog (01–27) was still seeded cleanly.',
      v_super_ok, v_student_ok;
    RETURN;
  END IF;

  -- 13.1 Institution Memberships (Prefix 28)
  --      Note: global super_admin is assigned institution_admin inside DEMO-SVMS-01
  --      (strictly narrower than global super_admin) so the student can discover and
  --      message them under migration 0013's messaging role rule.
  INSERT INTO public.institution_memberships (
    id, user_id, institution_id, role_key, status,
    student_id_number, class_name, section_name,
    employee_id, qualifications, subjects, employment_info, admin_notes
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-280000000001'::uuid,
      v_super_id,
      v_svms_id,
      'institution_admin'::public.app_role,
      'active'::public.membership_status,
      NULL::text, NULL::text, NULL::text,
      'DEMO-EMP-001',
      'M.Ed. Educational Leadership (Demo)',
      ARRAY['Mathematics', 'School Administration']::text[],
      'Demo Institutional Administrator (Presentation Environment)',
      'Seeded by /supabase/demo/seed.sql. Safe to remove via cleanup.sql.'
    ),
    (
      'de000000-0000-4000-8000-280000000002'::uuid,
      v_student_id,
      v_svms_id,
      'student'::public.app_role,
      'active'::public.membership_status,
      'DEMO-SVMS-G10-001',
      'Grade 10',
      'A',
      NULL::text, NULL::text, '{}'::text[], NULL::text,
      'Seeded by /supabase/demo/seed.sql. Safe to remove via cleanup.sql.'
    )
  ) AS v(
    id, user_id, institution_id, role_key, status,
    student_id_number, class_name, section_name,
    employee_id, qualifications, subjects, employment_info, admin_notes
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.institution_memberships existing
    WHERE existing.id = v.id
       OR (
         existing.user_id = v.user_id
         AND existing.institution_id = v.institution_id
         AND existing.role_key = v.role_key
       )
  );

  -- Link staff ownership fields on DEMO-SVMS-01 structural rows ONLY where currently NULL.
  UPDATE public.departments
  SET head_user_id = v_super_id
  WHERE institution_id = v_svms_id
    AND id::text LIKE 'de000000-0000-4000-8000-03%'
    AND head_user_id IS NULL;

  UPDATE public.academic_classes
  SET class_teacher_id = v_super_id
  WHERE id = v_cls_g10
    AND class_teacher_id IS NULL;

  UPDATE public.class_sections
  SET class_teacher_id = v_super_id
  WHERE id = v_sec_g10a
    AND class_teacher_id IS NULL;

  UPDATE public.class_subjects
  SET teacher_user_id = v_super_id
  WHERE institution_id = v_svms_id
    AND id::text LIKE 'de000000-0000-4000-8000-07%'
    AND teacher_user_id IS NULL;

  -- Assign only non-overlapping Grade 10 Section A slots to avoid prevent_timetable_conflict()
  -- (100000000005 is Grade 11 A during Sunday Period 1, overlapping 100000000001).
  UPDATE public.timetable_entries
  SET teacher_user_id = v_super_id
  WHERE institution_id = v_svms_id
    AND id IN (
      'de000000-0000-4000-8000-100000000001'::uuid,
      'de000000-0000-4000-8000-100000000002'::uuid,
      'de000000-0000-4000-8000-100000000003'::uuid,
      'de000000-0000-4000-8000-100000000004'::uuid
    )
    AND teacher_user_id IS NULL;

  UPDATE public.lms_courses
  SET instructor_id = v_super_id,
      created_by = COALESCE(created_by, v_super_id)
  WHERE institution_id = v_svms_id
    AND id IN (v_course_m10, v_course_s10, 'de000000-0000-4000-8000-110000000003'::uuid)
    AND instructor_id IS NULL;

  -- 13.2 Student Enrollment (Prefix 29)
  INSERT INTO public.student_enrollments (
    id, institution_id, session_id, student_user_id, class_id, section_id,
    student_id_number, roll_number, enrollment_date, status, notes
  )
  SELECT
    'de000000-0000-4000-8000-290000000001'::uuid,
    v_svms_id,
    v_sess_2082,
    v_student_id,
    v_cls_g10,
    v_sec_g10a,
    'DEMO-SVMS-G10-001',
    1,
    DATE '2025-04-14',
    'active'::public.enrollment_status,
    'Demo Grade 10 Section A enrollment for presentation walkthrough.'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.student_enrollments existing
    WHERE existing.id = 'de000000-0000-4000-8000-290000000001'::uuid
       OR (existing.institution_id = v_svms_id AND existing.student_id_number = 'DEMO-SVMS-G10-001')
       OR (existing.institution_id = v_svms_id AND existing.session_id = v_sess_2082 AND existing.student_user_id = v_student_id AND existing.status = 'active')
  );

  -- 13.3 Daily Attendance Records (Prefix 30 — present, late, absent, excused)
  INSERT INTO public.attendance_records (
    id, institution_id, session_id, class_id, section_id, subject_id,
    student_user_id, enrollment_id, attendance_date, bs_date_label,
    status, marked_by, remarks
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-300000000001'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-06', '2082-03-22 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000002'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-07', '2082-03-23 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000003'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-08', '2082-03-24 BS', 'late'::public.attendance_status,    v_super_id, 'Arrived 10 minutes late due to traffic (Demo)'),
    ('de000000-0000-4000-8000-300000000004'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-09', '2082-03-25 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000005'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-10', '2082-03-26 BS', 'excused'::public.attendance_status, v_super_id, 'Approved medical note submitted (Demo)'),
    ('de000000-0000-4000-8000-300000000006'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-13', '2082-03-29 BS', 'present'::public.attendance_status, v_super_id, 'Present for Science lab review (Demo)'),
    ('de000000-0000-4000-8000-300000000007'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student_id, 'de000000-0000-4000-8000-290000000001'::uuid, DATE '2025-07-14', '2082-03-30 BS', 'absent'::public.attendance_status,  v_super_id, 'Unexcused absence sample entry (Demo)')
  ) AS v(
    id, institution_id, session_id, class_id, section_id, subject_id,
    student_user_id, enrollment_id, attendance_date, bs_date_label,
    status, marked_by, remarks
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.attendance_records existing
    WHERE existing.id = v.id
       OR (
         existing.class_id = v.class_id
         AND existing.subject_id IS NULL
         AND existing.student_user_id = v.student_user_id
         AND existing.attendance_date = v.attendance_date
       )
  );

  -- 13.4 LMS Enrollments, Lesson Progress, Assignment Submission & Discussions (Prefixes 31–34)
  INSERT INTO public.lms_course_enrollments (
    id, institution_id, course_id, student_user_id, enrolled_at, last_lesson_id
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-310000000001'::uuid, v_svms_id, v_course_m10, v_student_id, TIMESTAMPTZ '2025-04-15 10:00:00+05:45', 'de000000-0000-4000-8000-140000000002'::uuid),
    ('de000000-0000-4000-8000-310000000002'::uuid, v_svms_id, v_course_s10, v_student_id, TIMESTAMPTZ '2025-04-15 10:05:00+05:45', 'de000000-0000-4000-8000-140000000003'::uuid)
  ) AS v(id, institution_id, course_id, student_user_id, enrolled_at, last_lesson_id)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_course_enrollments existing
    WHERE existing.id = v.id
       OR (existing.course_id = v.course_id AND existing.student_user_id = v.student_user_id)
  );

  INSERT INTO public.lms_lesson_progress (
    id, institution_id, course_id, lesson_id, student_user_id,
    is_completed, completed_at, last_accessed_at
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-320000000001'::uuid, v_svms_id, v_course_m10, 'de000000-0000-4000-8000-140000000001'::uuid, v_student_id, true,  TIMESTAMPTZ '2025-07-02 18:15:00+05:45', TIMESTAMPTZ '2025-07-02 18:15:00+05:45'),
    ('de000000-0000-4000-8000-320000000002'::uuid, v_svms_id, v_course_m10, 'de000000-0000-4000-8000-140000000002'::uuid, v_student_id, true,  TIMESTAMPTZ '2025-07-04 19:00:00+05:45', TIMESTAMPTZ '2025-07-04 19:00:00+05:45'),
    ('de000000-0000-4000-8000-320000000003'::uuid, v_svms_id, v_course_s10, 'de000000-0000-4000-8000-140000000003'::uuid, v_student_id, false, NULL::timestamptz,                         TIMESTAMPTZ '2025-07-05 17:30:00+05:45')
  ) AS v(id, institution_id, course_id, lesson_id, student_user_id, is_completed, completed_at, last_accessed_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_lesson_progress existing
    WHERE existing.id = v.id
       OR (existing.lesson_id = v.lesson_id AND existing.student_user_id = v.student_user_id)
  );

  -- NOTE: trg_protect_submission_grading strips grades when auth.uid() is NULL
  -- (inside SQL Editor), so seed with status = 'submitted' ready for live grading.
  INSERT INTO public.lms_assignment_submissions (
    id, institution_id, course_id, assignment_id, student_user_id,
    answer_text, attempt_number, status, submitted_at
  )
  SELECT
    'de000000-0000-4000-8000-330000000001'::uuid,
    v_svms_id,
    v_course_m10,
    'de000000-0000-4000-8000-160000000001'::uuid,
    v_student_id,
    '[DEMO SUBMISSION] Completed all five Venn diagram survey cardinality problems showing step-by-step region counts and union/intersection checks. Ready for live instructor grading during presentation.',
    1,
    'submitted'::public.submission_status,
    TIMESTAMPTZ '2025-07-06 16:40:00+05:45'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_assignment_submissions existing
    WHERE existing.id = 'de000000-0000-4000-8000-330000000001'::uuid
       OR (existing.assignment_id = 'de000000-0000-4000-8000-160000000001'::uuid AND existing.student_user_id = v_student_id)
  );

  INSERT INTO public.lms_discussions (
    id, institution_id, course_id, parent_id, author_user_id, title, body, is_pinned, created_at
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-340000000001'::uuid,
      v_svms_id, v_course_m10, NULL::uuid, v_super_id,
      'Welcome & Sets Q&A Thread (Demo)',
      'Please post any questions about two-set or three-set Venn diagram word problems before the upcoming term review.',
      true, TIMESTAMPTZ '2025-07-01 09:30:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-340000000002'::uuid,
      v_svms_id, v_course_m10, 'de000000-0000-4000-8000-340000000001'::uuid, v_student_id,
      NULL::text,
      'Thank you! Could we review how to handle respondents who picked none of the three clubs in Question 4?',
      false, TIMESTAMPTZ '2025-07-02 18:25:00+05:45'
    )
  ) AS v(id, institution_id, course_id, parent_id, author_user_id, title, body, is_pinned, created_at)
  WHERE NOT EXISTS (SELECT 1 FROM public.lms_discussions existing WHERE existing.id = v.id);

  -- 13.5 Published Demo Examination + Marks + Results + Publication (Prefixes 19/20/21 + 35–37)
  --      Trigger-safe order inside SQL Editor (auth.uid() is NULL):
  --        1) Insert exam 190000000004 as 'marks_entry'
  --        2) Insert marks as 'submitted' (NOT 'approved'/'locked')
  --        3) Insert published exam_results + result_publications
  --        4) Transition exam 190000000004 status to 'published'
  INSERT INTO public.examinations (
    id, institution_id, academic_session_id, grading_config_id, name,
    exam_type, description, start_date, end_date, notice_title, notice_body,
    notice_published_at, enable_ranking, status, created_by
  )
  SELECT
    v_exam_pub,
    v_svms_id,
    v_sess_2081,
    v_grad_cfg,
    'Final Term Examination 2081 — Published (Demo)',
    'final'::public.exam_type,
    'Completed sample examination with published student result and GPA report.',
    DATE '2025-03-20', DATE '2025-03-28',
    'Final Term 2081 Results Published (Demo)',
    'Sample published results are now viewable in Examinations > Results.',
    TIMESTAMPTZ '2025-04-09 09:45:00+05:45',
    false,
    'marks_entry'::public.exam_status,
    v_super_id
  WHERE NOT EXISTS (SELECT 1 FROM public.examinations existing WHERE existing.id = v_exam_pub);

  INSERT INTO public.exam_classes (id, institution_id, examination_id, class_id, section_id)
  SELECT
    'de000000-0000-4000-8000-200000000004'::uuid,
    v_svms_id, v_exam_pub, v_cls_g10, v_sec_g10a
  WHERE NOT EXISTS (
    SELECT 1 FROM public.exam_classes existing
    WHERE existing.id = 'de000000-0000-4000-8000-200000000004'::uuid
       OR (existing.examination_id = v_exam_pub AND existing.class_id = v_cls_g10 AND existing.section_id IS NOT DISTINCT FROM v_sec_g10a)
  );

  INSERT INTO public.exam_schedules (
    id, institution_id, examination_id, class_id, section_id, subject_id,
    exam_date, start_time, end_time, room_label,
    theory_full_marks, theory_pass_marks, practical_full_marks, practical_pass_marks,
    credit_hours, instructions
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-210000000004'::uuid, v_svms_id, v_exam_pub, v_cls_g10, v_sec_g10a, v_sub_math, DATE '2025-03-20', TIME '10:30', TIME '13:30', 'Hall A', 75.00, 27.00, 25.00, 10.00, 5.00, 'Final term mathematics paper (Demo).'),
    ('de000000-0000-4000-8000-210000000005'::uuid, v_svms_id, v_exam_pub, v_cls_g10, v_sec_g10a, v_sub_sci,  DATE '2025-03-23', TIME '10:30', TIME '13:30', 'Hall A', 75.00, 27.00, 25.00, 10.00, 5.00, 'Final term science & lab practical (Demo).')
  ) AS v(
    id, institution_id, examination_id, class_id, section_id, subject_id,
    exam_date, start_time, end_time, room_label,
    theory_full_marks, theory_pass_marks, practical_full_marks, practical_pass_marks,
    credit_hours, instructions
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.exam_schedules existing
    WHERE existing.id = v.id
       OR (existing.examination_id = v.examination_id AND existing.class_id = v.class_id AND existing.subject_id = v.subject_id AND existing.section_id IS NOT DISTINCT FROM v.section_id)
  );

  -- Insert marks for the published demo exam only while it is still 'marks_entry'.
  IF EXISTS (
    SELECT 1 FROM public.examinations
    WHERE id = v_exam_pub AND status = 'marks_entry'::public.exam_status
  ) THEN
    INSERT INTO public.student_exam_marks (
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    SELECT v.*
    FROM (VALUES
      ('de000000-0000-4000-8000-350000000001'::uuid, v_svms_id, v_exam_pub, 'de000000-0000-4000-8000-210000000004'::uuid, v_cls_g10, v_sub_math, v_student_id, 64.00, 23.00, false, 'Strong analytical work (Demo).', 'submitted'::public.marks_status, v_super_id),
      ('de000000-0000-4000-8000-350000000002'::uuid, v_svms_id, v_exam_pub, 'de000000-0000-4000-8000-210000000005'::uuid, v_cls_g10, v_sub_sci,  v_student_id, 68.00, 24.00, false, 'Excellent lab report & theory (Demo).', 'submitted'::public.marks_status, v_super_id)
    ) AS v(
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    WHERE NOT EXISTS (
      SELECT 1 FROM public.student_exam_marks existing
      WHERE existing.id = v.id
         OR (existing.exam_schedule_id = v.exam_schedule_id AND existing.student_user_id = v.student_user_id)
    );
  END IF;

  -- Also seed submitted marks for active marks_entry exam 190000000001 (First Term 2082).
  IF EXISTS (
    SELECT 1 FROM public.examinations
    WHERE id = 'de000000-0000-4000-8000-190000000001'::uuid
      AND status = 'marks_entry'::public.exam_status
  ) THEN
    INSERT INTO public.student_exam_marks (
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    SELECT v.*
    FROM (VALUES
      ('de000000-0000-4000-8000-350000000003'::uuid, v_svms_id, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-210000000001'::uuid, v_cls_g10, v_sub_math, v_student_id, 60.00, 22.00, false, 'Awaiting principal review & publication (Demo).', 'submitted'::public.marks_status, v_super_id),
      ('de000000-0000-4000-8000-350000000004'::uuid, v_svms_id, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-210000000002'::uuid, v_cls_g10, v_sub_sci,  v_student_id, 65.00, 23.00, false, 'Consistent practical performance (Demo).', 'submitted'::public.marks_status, v_super_id)
    ) AS v(
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    WHERE NOT EXISTS (
      SELECT 1 FROM public.student_exam_marks existing
      WHERE existing.id = v.id
         OR (existing.exam_schedule_id = v.exam_schedule_id AND existing.student_user_id = v.student_user_id)
    );
  END IF;

  INSERT INTO public.exam_results (
    id, institution_id, examination_id, class_id, section_id, student_user_id,
    total_full_marks, total_obtained_marks, percentage, gpa, overall_grade,
    result_status, class_rank, subject_count, passed_subjects, failed_subjects,
    attendance_present, attendance_total, teacher_remarks, principal_remarks,
    source_hash, is_published, processed_at, published_at
  )
  SELECT
    'de000000-0000-4000-8000-360000000001'::uuid,
    v_svms_id, v_exam_pub, v_cls_g10, v_sec_g10a, v_student_id,
    200.00, 179.00, 89.50, 3.80, 'A',
    'pass'::public.result_status, 1, 2, 2, 0,
    5, 7,
    'Commendable progress in Mathematics and Science (Demo).',
    'Approved for Grade 10 session 2082 BS (Demo).',
    md5('demo-result-190000000004-student-math87-sci92'),
    true,
    TIMESTAMPTZ '2025-04-08 14:30:00+05:45',
    TIMESTAMPTZ '2025-04-09 10:00:00+05:45'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.exam_results existing
    WHERE existing.id = 'de000000-0000-4000-8000-360000000001'::uuid
       OR (existing.examination_id = v_exam_pub AND existing.student_user_id = v_student_id)
  );

  INSERT INTO public.result_publications (
    id, institution_id, examination_id, published_by, published_at,
    student_count, pass_count, fail_count, notes
  )
  SELECT
    'de000000-0000-4000-8000-370000000001'::uuid,
    v_svms_id, v_exam_pub, v_super_id,
    TIMESTAMPTZ '2025-04-09 10:00:00+05:45',
    1, 1, 0,
    'Demo published final term result for presentation walkthrough.'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.result_publications existing
    WHERE existing.id = 'de000000-0000-4000-8000-370000000001'::uuid
       OR existing.examination_id = v_exam_pub
  );

  -- Transition exam 190000000004 to 'published' now that marks & results are in place.
  UPDATE public.examinations
  SET status = 'published'::public.exam_status,
      approved_by = v_super_id,
      approved_at = TIMESTAMPTZ '2025-04-08 15:00:00+05:45',
      result_published_at = TIMESTAMPTZ '2025-04-09 10:00:00+05:45'
  WHERE id = v_exam_pub
    AND status = 'marks_entry'::public.exam_status;

  -- 13.6 Student Scholarships (Prefix 38)
  INSERT INTO public.student_scholarships (
    id, institution_id, scholarship_id, student_user_id, academic_session_id,
    status, approved_by, approved_at, notes
  )
  SELECT
    'de000000-0000-4000-8000-380000000001'::uuid,
    v_svms_id,
    'de000000-0000-4000-8000-250000000001'::uuid,
    v_student_id,
    v_sess_2082,
    'approved',
    v_super_id,
    TIMESTAMPTZ '2025-04-16 11:00:00+05:45',
    '[DEMO — NOT A REAL TRANSACTION] 50% academic merit tuition concession.'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.student_scholarships existing
    WHERE existing.id = 'de000000-0000-4000-8000-380000000001'::uuid
       OR (
         existing.institution_id = v_svms_id
         AND existing.scholarship_id = 'de000000-0000-4000-8000-250000000001'::uuid
         AND existing.student_user_id = v_student_id
       )
  );

  -- 13.7 Student Fee Accounts, Installments, Payments & Receipts (Prefixes 39–42)
  --      ALL rows are clearly labeled [DEMO — NOT A REAL TRANSACTION].
  INSERT INTO public.student_fee_accounts (
    id, institution_id, student_user_id, fee_structure_id, academic_session_id,
    class_id, title, category, base_amount_npr, discount_id, discount_amount_npr,
    scholarship_id, scholarship_amount_npr, net_amount_npr, paid_amount_npr,
    refunded_amount_npr, currency, due_date, status, notes, created_by
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-390000000001'::uuid,
      v_svms_id, v_student_id, 'de000000-0000-4000-8000-230000000002'::uuid, v_sess_2082, v_cls_g10,
      '[DEMO — NOT A REAL TRANSACTION] Grade 10 First Term Exam Fee',
      'examination'::public.fee_category,
      1200.00, NULL::uuid, 0.00, NULL::uuid, 0.00,
      1200.00, 1200.00, 0.00, 'NPR', DATE '2025-07-05',
      'paid'::public.fee_account_status,
      '[DEMO — NOT A REAL TRANSACTION] Sample settled examination fee account.',
      v_super_id
    ),
    (
      'de000000-0000-4000-8000-390000000002'::uuid,
      v_svms_id, v_student_id, 'de000000-0000-4000-8000-230000000001'::uuid, v_sess_2082, v_cls_g10,
      '[DEMO — NOT A REAL TRANSACTION] Grade 10 Tuition — Baisakh & Jestha',
      'tuition'::public.fee_category,
      9000.00, NULL::uuid, 0.00, 'de000000-0000-4000-8000-250000000001'::uuid, 4500.00,
      4500.00, 2250.00, 0.00, 'NPR', DATE '2025-07-15',
      'partial'::public.fee_account_status,
      '[DEMO — NOT A REAL TRANSACTION] 50% merit scholarship applied; Installment 2 voucher awaits live verification.',
      v_super_id
    ),
    (
      'de000000-0000-4000-8000-390000000003'::uuid,
      v_svms_id, v_student_id, 'de000000-0000-4000-8000-230000000003'::uuid, v_sess_2082, v_cls_g10,
      '[DEMO — NOT A REAL TRANSACTION] School Bus Transport — Ashadh',
      'transportation'::public.fee_category,
      2200.00, NULL::uuid, 0.00, NULL::uuid, 0.00,
      2200.00, 0.00, 0.00, 'NPR', DATE '2025-07-30',
      'pending'::public.fee_account_status,
      '[DEMO — NOT A REAL TRANSACTION] Optional sample pending transport fee.',
      v_super_id
    )
  ) AS v(
    id, institution_id, student_user_id, fee_structure_id, academic_session_id,
    class_id, title, category, base_amount_npr, discount_id, discount_amount_npr,
    scholarship_id, scholarship_amount_npr, net_amount_npr, paid_amount_npr,
    refunded_amount_npr, currency, due_date, status, notes, created_by
  )
  WHERE NOT EXISTS (SELECT 1 FROM public.student_fee_accounts existing WHERE existing.id = v.id);

  INSERT INTO public.fee_installments (
    id, institution_id, fee_account_id, installment_number, label,
    amount_npr, paid_amount_npr, due_date, status
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-400000000001'::uuid, v_svms_id, 'de000000-0000-4000-8000-390000000002'::uuid, 1, 'Installment 1 — Baisakh [DEMO — NOT A REAL TRANSACTION]', 2250.00, 2250.00, DATE '2025-05-15', 'paid'::public.installment_status),
    ('de000000-0000-4000-8000-400000000002'::uuid, v_svms_id, 'de000000-0000-4000-8000-390000000002'::uuid, 2, 'Installment 2 — Jestha [DEMO — NOT A REAL TRANSACTION]',  2250.00,    0.00, DATE '2025-07-15', 'pending'::public.installment_status)
  ) AS v(id, institution_id, fee_account_id, installment_number, label, amount_npr, paid_amount_npr, due_date, status)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.fee_installments existing
    WHERE existing.id = v.id
       OR (existing.fee_account_id = v.fee_account_id AND existing.installment_number = v.installment_number)
  );

  INSERT INTO public.fee_payments (
    id, institution_id, fee_account_id, installment_id, student_user_id,
    amount_npr, currency, method, status, idempotency_key,
    transaction_reference, signature_verified, paid_at,
    recorded_by, verified_by, verified_at, notes
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-410000000001'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-390000000001'::uuid, NULL::uuid, v_student_id,
      1200.00, 'NPR', 'cash'::public.payment_method, 'completed'::public.payment_status,
      'demo-phase2-exam-fee-cash-0001', 'DEMO-CASH-2082-001', false,
      TIMESTAMPTZ '2025-07-02 11:15:00+05:45',
      v_super_id, v_super_id, TIMESTAMPTZ '2025-07-02 11:15:00+05:45',
      '[DEMO — NOT A REAL TRANSACTION] Sample counter cash exam fee payment.'
    ),
    (
      'de000000-0000-4000-8000-410000000002'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-390000000002'::uuid, 'de000000-0000-4000-8000-400000000001'::uuid, v_student_id,
      2250.00, 'NPR', 'cash'::public.payment_method, 'completed'::public.payment_status,
      'demo-phase2-tuition-inst1-0002', 'DEMO-CASH-2082-002', false,
      TIMESTAMPTZ '2025-05-12 10:30:00+05:45',
      v_super_id, v_super_id, TIMESTAMPTZ '2025-05-12 10:30:00+05:45',
      '[DEMO — NOT A REAL TRANSACTION] Sample counter payment for Installment 1.'
    ),
    (
      'de000000-0000-4000-8000-410000000003'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-390000000002'::uuid, 'de000000-0000-4000-8000-400000000002'::uuid, v_student_id,
      2250.00, 'NPR', 'bank_transfer'::public.payment_method, 'awaiting_verification'::public.payment_status,
      'demo-phase2-tuition-inst2-0003', 'DEMO-VOUCHER-2082-003', false,
      TIMESTAMPTZ '2025-07-06 14:20:00+05:45',
      v_super_id, NULL::uuid, NULL::timestamptz,
      '[DEMO — NOT A REAL TRANSACTION] Sample pending bank voucher ready for admin verification in Finance.'
    )
  ) AS v(
    id, institution_id, fee_account_id, installment_id, student_user_id,
    amount_npr, currency, method, status, idempotency_key,
    transaction_reference, signature_verified, paid_at,
    recorded_by, verified_by, verified_at, notes
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.fee_payments existing
    WHERE existing.id = v.id
       OR (existing.institution_id = v.institution_id AND existing.idempotency_key = v.idempotency_key)
  );

  INSERT INTO public.payment_receipts (
    id, institution_id, payment_id, student_user_id, receipt_number,
    amount_npr, currency, issued_at, issued_by, snapshot
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-420000000001'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-410000000001'::uuid, v_student_id,
      'DEMO-RCPT-2082-0001', 1200.00, 'NPR',
      TIMESTAMPTZ '2025-07-02 11:16:00+05:45', v_super_id,
      jsonb_build_object(
        'demo', true,
        'disclaimer', '[DEMO — NOT A REAL TRANSACTION]',
        'title', 'Grade 10 First Term Exam Fee',
        'method', 'cash',
        'reference', 'DEMO-CASH-2082-001'
      )
    ),
    (
      'de000000-0000-4000-8000-420000000002'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-410000000002'::uuid, v_student_id,
      'DEMO-RCPT-2082-0002', 2250.00, 'NPR',
      TIMESTAMPTZ '2025-05-12 10:31:00+05:45', v_super_id,
      jsonb_build_object(
        'demo', true,
        'disclaimer', '[DEMO — NOT A REAL TRANSACTION]',
        'title', 'Grade 10 Tuition — Installment 1 (Baisakh)',
        'method', 'cash',
        'reference', 'DEMO-CASH-2082-002'
      )
    )
  ) AS v(id, institution_id, payment_id, student_user_id, receipt_number, amount_npr, currency, issued_at, issued_by, snapshot)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.payment_receipts existing
    WHERE existing.id = v.id
       OR existing.payment_id = v.payment_id
       OR (existing.institution_id = v.institution_id AND existing.receipt_number = v.receipt_number)
  );

  -- 13.8 Messaging Thread & Participants (Prefixes 43–45)
  --      Note: trg_notify_conversation_message automatically generates message
  --      notifications with dedupe_key 'msg_de000000-0000-4000-8000-45%_<uid>'.
  INSERT INTO public.conversations (
    id, institution_id, subject, conversation_type, created_by, last_message_at, is_archived
  )
  SELECT
    'de000000-0000-4000-8000-430000000001'::uuid,
    v_svms_id,
    'Grade 10 Exam Preparation & Lab Schedule (Demo)',
    'direct_teacher_student'::public.conversation_type,
    v_student_id,
    TIMESTAMPTZ '2025-07-06 10:15:00+05:45',
    false
  WHERE NOT EXISTS (
    SELECT 1 FROM public.conversations existing
    WHERE existing.id = 'de000000-0000-4000-8000-430000000001'::uuid
  );

  INSERT INTO public.conversation_participants (id, conversation_id, user_id, last_read_at, joined_at)
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-440000000001'::uuid, 'de000000-0000-4000-8000-430000000001'::uuid, v_super_id,   TIMESTAMPTZ '2025-07-06 10:00:00+05:45', TIMESTAMPTZ '2025-07-06 09:45:00+05:45'),
    ('de000000-0000-4000-8000-440000000002'::uuid, 'de000000-0000-4000-8000-430000000001'::uuid, v_student_id, TIMESTAMPTZ '2025-07-06 10:15:00+05:45', TIMESTAMPTZ '2025-07-06 09:45:00+05:45')
  ) AS v(id, conversation_id, user_id, last_read_at, joined_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.conversation_participants existing
    WHERE existing.id = v.id
       OR (existing.conversation_id = v.conversation_id AND existing.user_id = v.user_id)
  );

  INSERT INTO public.messages (id, institution_id, conversation_id, sender_user_id, body, created_at)
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-450000000001'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-430000000001'::uuid, v_student_id,
      'Namaste! Could you confirm whether graph paper and lab sheets will be provided for the First Term Exam?',
      TIMESTAMPTZ '2025-07-06 09:45:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-450000000002'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-430000000001'::uuid, v_super_id,
      'Namaste! Yes, graph paper is provided in Hall A. Please bring your geometry box and lab notebook.',
      TIMESTAMPTZ '2025-07-06 10:02:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-450000000003'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-430000000001'::uuid, v_student_id,
      'Thank you, noted! I have also submitted Exercise 1 in the Mathematics LMS course.',
      TIMESTAMPTZ '2025-07-06 10:15:00+05:45'
    )
  ) AS v(id, institution_id, conversation_id, sender_user_id, body, created_at)
  WHERE NOT EXISTS (SELECT 1 FROM public.messages existing WHERE existing.id = v.id);

  -- 13.9 Explicit Notifications for both Superadmin & Student (Prefix 46)
  INSERT INTO public.notifications (
    id, institution_id, recipient_user_id, category, title, body,
    action_url, dedupe_key, read_at, created_at
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-460000000001'::uuid,
      v_svms_id, v_student_id, 'result'::public.notification_category,
      'Final Term 2081 Results Published (Demo)',
      'Your Final Term Examination 2081 result is published (GPA 3.80, Grade A).',
      '/dashboard/exams', 'demo_p2_student_result_2081', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-05 10:00:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000002'::uuid,
      v_svms_id, v_student_id, 'fee'::public.notification_category,
      '[DEMO] Tuition Installment 2 Pending Verification',
      '[DEMO — NOT A REAL TRANSACTION] Bank voucher DEMO-VOUCHER-2082-003 (NPR 2,250) awaits review.',
      '/dashboard/finance', 'demo_p2_student_fee_inst2', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-06 14:25:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000003'::uuid,
      v_svms_id, v_super_id, 'assignment'::public.notification_category,
      'New LMS Assignment Submission (Demo)',
      'Deepak Karki submitted Exercise 1: Venn Diagram Survey Problems for review and grading.',
      '/dashboard/lms', 'demo_p2_admin_submission_ex1', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-06 16:42:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000004'::uuid,
      v_svms_id, v_super_id, 'fee'::public.notification_category,
      '[DEMO] Payment Voucher Awaiting Verification',
      '[DEMO — NOT A REAL TRANSACTION] Manual verification requested for DEMO-VOUCHER-2082-003 (NPR 2,250).',
      '/dashboard/finance', 'demo_p2_admin_fee_verify', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-06 14:26:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000005'::uuid,
      v_svms_id, v_student_id, 'announcement'::public.notification_category,
      'Welcome to Academic Session 2082 BS (Demo)',
      'Review your Grade 10 timetable, LMS courses, and published notices inside DEMO-SVMS-01.',
      '/dashboard/communication?tab=notices', 'demo_p2_student_welcome_2082',
      TIMESTAMPTZ '2025-07-01 12:00:00+05:45',
      TIMESTAMPTZ '2025-07-01 09:00:00+05:45'
    )
  ) AS v(id, institution_id, recipient_user_id, category, title, body, action_url, dedupe_key, read_at, created_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.notifications existing
    WHERE existing.id = v.id
       OR (existing.recipient_user_id = v.recipient_user_id AND existing.dedupe_key = v.dedupe_key)
  );
END;
$$;

-- =============================================================================
-- 14. Phase 3 Enterprise-Grade Institutional Expansion (Idempotent & Safe)
--     Enriches BOTH active institutions (DEMO-SVMS-01 and DEMO-ATC-02) with
--     additional realistic departments, programs/classes, sections, subjects,
--     non-conflicting Nepal timetable slots, published LMS courses, event &
--     deadline notices, and NPR fee structures (ALL clearly marked Demo).
--     IMPORTANT: Keeps DEMO-ATC-02 intentionally UN-ENROLLED for the live
--     student account so Browse -> Detail -> Confirm -> Submit -> Admin
--     Approve -> Active Membership works end-to-end during demonstrations.
-- =============================================================================

-- 14.1 Richer institutional profile descriptions (updates only untouched Phase 2 stubs).
UPDATE public.institutions
SET description = 'Sagarmatha Valley Model School is a fictional Bagmati Province higher secondary institution offering Science, Management, and Computing streams with bilingual Nepali/English delivery, laboratory practicals, and digital LMS tracking for MMC Education demonstrations.'
WHERE id = 'de000000-0000-4000-8000-010000000001'::uuid
  AND code = 'DEMO-SVMS-01'
  AND description = 'Fictional sample higher secondary school seeded for MMC Education testing.';

UPDATE public.institutions
SET description = 'Annapurna Technical Campus is a fictional Gandaki Province technical college in Pokhara offering Diploma programs in Information Technology, Civil Engineering, and Electronics with hands-on labs, industry workshops, and semester-based evaluation for MMC Education demonstrations.'
WHERE id = 'de000000-0000-4000-8000-010000000002'::uuid
  AND code = 'DEMO-ATC-02'
  AND description = 'Fictional sample technical campus seeded for MMC Education testing.';

-- 14.2 Additional Departments (Prefix 03: 06–08)
INSERT INTO public.departments (
  id, institution_id, name, code, head_user_id, description, is_active
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-030000000006'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Management & Commerce (Demo)', 'MGMT-DEMO', NULL::uuid,
    'Accountancy, business economics, finance fundamentals, and entrepreneurship.', true
  ),
  (
    'de000000-0000-4000-8000-030000000007'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Electronics & Communication (Demo)', 'ECE-DEMO', NULL::uuid,
    'Analog/digital circuits, microcontrollers, and embedded systems laboratories.', true
  ),
  (
    'de000000-0000-4000-8000-030000000008'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Applied Sciences & Humanities (Demo)', 'ASH-DEMO', NULL::uuid,
    'Engineering mathematics, technical English, and applied physics foundation.', true
  )
) AS v(id, institution_id, name, code, head_user_id, description, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.departments existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

-- 14.3 Additional Programs / Academic Classes (Prefix 04: 06–09) & Sections (Prefix 05: 08–11)
INSERT INTO public.academic_classes (
  id, institution_id, session_id, department_id, name, grade_level,
  section, class_teacher_id, capacity, education_level, room_number, is_active
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-040000000006'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-030000000001'::uuid,
    'Grade 12 Science', '12', 'A', NULL::uuid, 36, 'higher_secondary'::public.education_level, 'Room 202', true
  ),
  (
    'de000000-0000-4000-8000-040000000007'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'de000000-0000-4000-8000-030000000006'::uuid,
    'Grade 11 Management', '11', 'A', NULL::uuid, 42, 'higher_secondary'::public.education_level, 'Room 203', true
  ),
  (
    'de000000-0000-4000-8000-040000000008'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-030000000004'::uuid,
    'Diploma IT Sem 2', 'Semester 2', 'A', NULL::uuid, 48, 'college_university'::public.education_level, 'Lab 2', true
  ),
  (
    'de000000-0000-4000-8000-040000000009'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'de000000-0000-4000-8000-030000000007'::uuid,
    'Diploma Electronics Sem 1', 'Semester 1', 'A', NULL::uuid, 40, 'college_university'::public.education_level, 'Lab 3', true
  )
) AS v(
  id, institution_id, session_id, department_id, name, grade_level,
  section, class_teacher_id, capacity, education_level, room_number, is_active
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.academic_classes existing
  WHERE existing.id = v.id
     OR (
       existing.institution_id = v.institution_id
       AND existing.session_id IS NOT DISTINCT FROM v.session_id
       AND existing.name = v.name
       AND existing.section = v.section
     )
);

INSERT INTO public.class_sections (
  id, institution_id, class_id, name, room_number, capacity, class_teacher_id, is_active
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-050000000008'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000006'::uuid, 'A', 'Room 202', 36, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000009'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000007'::uuid, 'A', 'Room 203', 42, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000010'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000008'::uuid, 'A', 'Lab 2', 48, NULL::uuid, true),
  ('de000000-0000-4000-8000-050000000011'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000009'::uuid, 'A', 'Lab 3', 40, NULL::uuid, true)
) AS v(id, institution_id, class_id, name, room_number, capacity, class_teacher_id, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.class_sections existing
  WHERE existing.id = v.id
     OR (existing.class_id = v.class_id AND existing.name = v.name)
);

-- 14.4 Additional Subjects (Prefix 06: 09–14) & Class-Subjects (Prefix 07: 09–14)
INSERT INTO public.subjects (
  id, institution_id, department_id, name, code, education_level,
  credit_hours, subject_type, description, is_active
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-060000000009'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000006'::uuid, 'Accountancy Principles', 'ACC-11-D', 'higher_secondary'::public.education_level, 5.0, 'compulsory'::public.subject_type, 'Double-entry bookkeeping, trial balance, and financial statements.', true),
  ('de000000-0000-4000-8000-060000000010'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000006'::uuid, 'Business Economics', 'ECO-11-D', 'higher_secondary'::public.education_level, 4.0, 'compulsory'::public.subject_type, 'Microeconomics, market structures, and Nepal economic indicators.', true),
  ('de000000-0000-4000-8000-060000000011'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-030000000001'::uuid, 'Chemistry (Grade 12)', 'CHM-12-D', 'higher_secondary'::public.education_level, 5.0, 'compulsory'::public.subject_type, 'Physical, inorganic, and organic chemistry with lab titration.', true),
  ('de000000-0000-4000-8000-060000000012'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000004'::uuid, 'Web Technologies', 'IT-201-D', 'college_university'::public.education_level, 4.0, 'compulsory'::public.subject_type, 'Semantic HTML, responsive CSS, TypeScript, and REST APIs.', true),
  ('de000000-0000-4000-8000-060000000013'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000004'::uuid, 'Computer Networks', 'IT-202-D', 'college_university'::public.education_level, 3.0, 'compulsory'::public.subject_type, 'OSI model, TCP/IP subnetting, routing, and network security basics.', true),
  ('de000000-0000-4000-8000-060000000014'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-030000000007'::uuid, 'Circuit Analysis', 'ECE-101-D', 'college_university'::public.education_level, 4.0, 'compulsory'::public.subject_type, 'DC/AC network theorems, RLC resonance, and oscilloscope lab.', true)
) AS v(id, institution_id, department_id, name, code, education_level, credit_hours, subject_type, description, is_active)
WHERE NOT EXISTS (
  SELECT 1 FROM public.subjects existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

INSERT INTO public.class_subjects (
  id, institution_id, class_id, section_id, subject_id, teacher_user_id, weekly_periods
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-070000000009'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000007'::uuid, 'de000000-0000-4000-8000-050000000009'::uuid, 'de000000-0000-4000-8000-060000000009'::uuid, NULL::uuid, 5),
  ('de000000-0000-4000-8000-070000000010'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000007'::uuid, 'de000000-0000-4000-8000-050000000009'::uuid, 'de000000-0000-4000-8000-060000000010'::uuid, NULL::uuid, 4),
  ('de000000-0000-4000-8000-070000000011'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-040000000006'::uuid, 'de000000-0000-4000-8000-050000000008'::uuid, 'de000000-0000-4000-8000-060000000011'::uuid, NULL::uuid, 6),
  ('de000000-0000-4000-8000-070000000012'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000008'::uuid, 'de000000-0000-4000-8000-050000000010'::uuid, 'de000000-0000-4000-8000-060000000012'::uuid, NULL::uuid, 5),
  ('de000000-0000-4000-8000-070000000013'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000008'::uuid, 'de000000-0000-4000-8000-050000000010'::uuid, 'de000000-0000-4000-8000-060000000013'::uuid, NULL::uuid, 4),
  ('de000000-0000-4000-8000-070000000014'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-040000000009'::uuid, 'de000000-0000-4000-8000-050000000011'::uuid, 'de000000-0000-4000-8000-060000000014'::uuid, NULL::uuid, 5)
) AS v(id, institution_id, class_id, section_id, subject_id, teacher_user_id, weekly_periods)
WHERE NOT EXISTS (
  SELECT 1 FROM public.class_subjects existing
  WHERE existing.id = v.id
     OR (
       existing.class_id = v.class_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
       AND existing.subject_id = v.subject_id
     )
);

-- 14.5 Additional Non-Conflicting Timetable Slots (Prefix 10: 08–14)
--      teacher_user_id intentionally NULL to guarantee zero conflict with
--      trg_prevent_timetable_conflict across all demo installations.
INSERT INTO public.timetable_entries (
  id, institution_id, session_id, class_id, section_id,
  day_of_week, period_id, subject_id, teacher_user_id, room_number
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-100000000008'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 2, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000001'::uuid, NULL::uuid, 'Room 102'),
  ('de000000-0000-4000-8000-100000000009'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 3, 'de000000-0000-4000-8000-090000000002'::uuid, 'de000000-0000-4000-8000-060000000002'::uuid, NULL::uuid, 'Science Lab'),
  ('de000000-0000-4000-8000-100000000010'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'de000000-0000-4000-8000-050000000003'::uuid, 4, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000003'::uuid, NULL::uuid, 'Room 102'),
  ('de000000-0000-4000-8000-100000000011'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000007'::uuid, 'de000000-0000-4000-8000-050000000009'::uuid, 0, 'de000000-0000-4000-8000-090000000001'::uuid, 'de000000-0000-4000-8000-060000000009'::uuid, NULL::uuid, 'Room 203'),
  ('de000000-0000-4000-8000-100000000012'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000006'::uuid, 'de000000-0000-4000-8000-050000000008'::uuid, 1, 'de000000-0000-4000-8000-090000000002'::uuid, 'de000000-0000-4000-8000-060000000011'::uuid, NULL::uuid, 'Chemistry Lab'),
  ('de000000-0000-4000-8000-100000000013'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000008'::uuid, 'de000000-0000-4000-8000-050000000010'::uuid, 1, 'de000000-0000-4000-8000-090000000006'::uuid, 'de000000-0000-4000-8000-060000000012'::uuid, NULL::uuid, 'Lab 2'),
  ('de000000-0000-4000-8000-100000000014'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000009'::uuid, 'de000000-0000-4000-8000-050000000011'::uuid, 2, 'de000000-0000-4000-8000-090000000007'::uuid, 'de000000-0000-4000-8000-060000000014'::uuid, NULL::uuid, 'Lab 3')
) AS v(
  id, institution_id, session_id, class_id, section_id,
  day_of_week, period_id, subject_id, teacher_user_id, room_number
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.timetable_entries existing
  WHERE existing.id = v.id
     OR (
       existing.class_id = v.class_id
       AND existing.section_id IS NOT DISTINCT FROM v.section_id
       AND existing.day_of_week = v.day_of_week
       AND existing.period_id = v.period_id
     )
);

-- 14.6 Additional Published LMS Courses for DEMO-ATC-02 (so Institution Detail shows real courses!)
INSERT INTO public.lms_courses (
  id, institution_id, class_id, section_id, subject_id, instructor_id,
  title, code, description, status, available_from, available_until, discussions_enabled, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-110000000005'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-040000000004'::uuid,
    'de000000-0000-4000-8000-050000000006'::uuid,
    'de000000-0000-4000-8000-060000000007'::uuid,
    NULL::uuid,
    'Database Systems & SQL Lab (Demo)',
    'LMS-IT102-D',
    'Relational schema modeling, normalization, transactions, and PostgreSQL hands-on lab work.',
    'published'::public.course_status,
    DATE '2026-01-05', NULL::date, true, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-110000000006'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-040000000008'::uuid,
    'de000000-0000-4000-8000-050000000010'::uuid,
    'de000000-0000-4000-8000-060000000012'::uuid,
    NULL::uuid,
    'Web Technologies Foundations (Demo)',
    'LMS-IT201-D',
    'Accessible semantic HTML, responsive design, TypeScript fundamentals, and modern API integration.',
    'published'::public.course_status,
    DATE '2026-01-10', NULL::date, true, NULL::uuid
  )
) AS v(
  id, institution_id, class_id, section_id, subject_id, instructor_id,
  title, code, description, status, available_from, available_until, discussions_enabled, created_by
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.lms_courses existing
  WHERE existing.id = v.id
     OR (existing.institution_id = v.institution_id AND existing.code = v.code)
);

-- 14.7 Additional Notices: Academic Events, Workshops & Deadlines (Prefix 26: 06–10)
INSERT INTO public.notices (
  id, institution_id, title, body, audience, target_class_id,
  status, priority, scheduled_for, published_at, created_by
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-260000000006'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Annual Science & Robotics Exhibition 2082 (Demo)',
    'Teams from Grade 9 to Grade 12 are invited to register working prototypes with the Science & Technology department before Shrawan 15.',
    'students'::public.notice_audience, NULL::uuid,
    'published'::public.notice_status, 'normal',
    NULL::timestamptz, TIMESTAMPTZ '2025-07-04 09:30:00+05:45', NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000007'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Internal Assessment Deadline — Shrawan 20 (Demo)',
    'All Grade 10 learners must upload practical records and mathematics problem sets via the LMS Assignments tab prior to the deadline.',
    'class_specific'::public.notice_audience, 'de000000-0000-4000-8000-040000000002'::uuid,
    'published'::public.notice_status, 'high',
    NULL::timestamptz, TIMESTAMPTZ '2025-07-05 11:00:00+05:45', NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000008'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'Inter-House Sports Week Calendar (Demo)',
    'Athletic heats, football qualifiers, and table tennis finals run Sunday through Thursday during the final week of Bhadra.',
    'institution_all'::public.notice_audience, NULL::uuid,
    'scheduled'::public.notice_status, 'normal',
    TIMESTAMPTZ '2026-08-25 08:00:00+05:45', NULL::timestamptz, NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000009'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Diploma IT Hackathon & Industry Talk (Demo)',
    'Two-day Pokhara campus hackathon featuring guest mentors covering web accessibility, SQL performance, and cloud deployment.',
    'students'::public.notice_audience, NULL::uuid,
    'published'::public.notice_status, 'high',
    NULL::timestamptz, TIMESTAMPTZ '2026-02-10 09:00:00+05:45', NULL::uuid
  ),
  (
    'de000000-0000-4000-8000-260000000010'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'Semester 1 Scholarship Application Window (Demo)',
    'Eligible students may submit merit and community grant documentation to the administration desk before the semester billing cutoff.',
    'institution_all'::public.notice_audience, NULL::uuid,
    'published'::public.notice_status, 'normal',
    NULL::timestamptz, TIMESTAMPTZ '2026-01-20 10:00:00+05:45', NULL::uuid
  )
) AS v(
  id, institution_id, title, body, audience, target_class_id,
  status, priority, scheduled_for, published_at, created_by
)
WHERE NOT EXISTS (SELECT 1 FROM public.notices existing WHERE existing.id = v.id);

-- 14.8 Additional Demo Fee Structures (Prefix 23: 05–07 — NPR only, clearly marked Demo)
INSERT INTO public.fee_structures (
  id, institution_id, academic_session_id, class_id, name, category,
  frequency, amount_npr, currency, due_date, description, is_optional, is_active, created_by
)
SELECT v.*
FROM (VALUES
  ('de000000-0000-4000-8000-230000000005'::uuid, 'de000000-0000-4000-8000-010000000001'::uuid, 'de000000-0000-4000-8000-020000000002'::uuid, 'de000000-0000-4000-8000-040000000002'::uuid, 'Computer Lab & Library Fee (Demo)', 'laboratory'::public.fee_category, 'annual'::public.fee_billing_frequency, 3500.00, 'NPR', DATE '2025-08-01', '[DEMO — NOT A REAL TRANSACTION] Sample annual lab and library charge.', false, true, NULL::uuid),
  ('de000000-0000-4000-8000-230000000006'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000005'::uuid, 'Diploma Civil Semester 1 Tuition (Demo)', 'tuition'::public.fee_category, 'semester'::public.fee_billing_frequency, 30000.00, 'NPR', DATE '2026-02-15', '[DEMO — NOT A REAL TRANSACTION] Sample semester tuition for Civil Engineering.', false, true, NULL::uuid),
  ('de000000-0000-4000-8000-230000000007'::uuid, 'de000000-0000-4000-8000-010000000002'::uuid, 'de000000-0000-4000-8000-020000000004'::uuid, 'de000000-0000-4000-8000-040000000004'::uuid, 'IT Workshop & Lab Kit Fee (Demo)', 'laboratory'::public.fee_category, 'semester'::public.fee_billing_frequency, 4500.00, 'NPR', DATE '2026-02-20', '[DEMO — NOT A REAL TRANSACTION] Sample workshop and lab consumables charge.', false, true, NULL::uuid)
) AS v(id, institution_id, academic_session_id, class_id, name, category, frequency, amount_npr, currency, due_date, description, is_optional, is_active, created_by)
WHERE NOT EXISTS (SELECT 1 FROM public.fee_structures existing WHERE existing.id = v.id);

-- 14.9 Additional Admission Requests (Prefix 08: 07–08) for richer Admissions review queues
INSERT INTO public.admission_applications (
  id, institution_id, session_id, applicant_name, date_of_birth, gender,
  guardian_name, guardian_phone, guardian_email, target_class_id,
  previous_school, address, status, student_user_id, notes
)
SELECT v.*
FROM (VALUES
  (
    'de000000-0000-4000-8000-080000000007'::uuid,
    'de000000-0000-4000-8000-010000000001'::uuid,
    'de000000-0000-4000-8000-020000000002'::uuid,
    'Kiran Fictional Basnet', DATE '2009-04-12', 'male',
    'Narayan Fictional Basnet', '+977-9800000107', 'narayan.basnet.demo@example.invalid',
    'de000000-0000-4000-8000-040000000007'::uuid,
    'Demo Himalayan Secondary', 'Maitidevi, Kathmandu (Fictional)',
    'submitted'::public.admission_status, NULL::uuid,
    'Applying for Grade 11 Management stream; SEE marksheet attached at office.'
  ),
  (
    'de000000-0000-4000-8000-080000000008'::uuid,
    'de000000-0000-4000-8000-010000000002'::uuid,
    'de000000-0000-4000-8000-020000000004'::uuid,
    'Anjali Fictional Rana', DATE '2007-12-03', 'female',
    'Tek Fictional Rana', '+977-9800000108', 'tek.rana.demo@example.invalid',
    'de000000-0000-4000-8000-040000000009'::uuid,
    'Demo Seti Valley High School', 'Amarsingh Chowk, Pokhara (Fictional)',
    'under_review'::public.admission_status, NULL::uuid,
    'Diploma Electronics Semester 1 placement review in progress.'
  )
) AS v(
  id, institution_id, session_id, applicant_name, date_of_birth, gender,
  guardian_name, guardian_phone, guardian_email, target_class_id,
  previous_school, address, status, student_user_id, notes
)
WHERE NOT EXISTS (
  SELECT 1 FROM public.admission_applications existing WHERE existing.id = v.id
);

-- 14.10 Second User-Bound Demo Conversation Thread (Scholarship & Science Lab)
DO $$
DECLARE
  v_super_id   constant uuid := '02ec02ac-685f-487c-be89-ac7fd350807e'::uuid;
  v_student_id constant uuid := '663dd99d-ba99-4735-9c5c-7ec1b75ae5f8'::uuid;
  v_svms_id    constant uuid := 'de000000-0000-4000-8000-010000000001'::uuid;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_super_id AND lower(email) = 'deepakkarki691@gmail.com'
      AND primary_role = 'super_admin'::public.app_role AND account_status = 'active'::public.account_status
  ) OR NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_student_id AND lower(email) = 'deepak.k.xettri@gmail.com'
      AND primary_role = 'student'::public.app_role AND account_status = 'active'::public.account_status
  ) THEN
    RETURN;
  END IF;

  INSERT INTO public.conversations (
    id, institution_id, subject, conversation_type, created_by, last_message_at, is_archived
  )
  SELECT
    'de000000-0000-4000-8000-430000000002'::uuid,
    v_svms_id,
    'Science Lab Schedule & Scholarship Renewal (Demo)',
    'direct_teacher_student'::public.conversation_type,
    v_student_id,
    TIMESTAMPTZ '2025-07-07 14:20:00+05:45',
    false
  WHERE NOT EXISTS (
    SELECT 1 FROM public.conversations existing
    WHERE existing.id = 'de000000-0000-4000-8000-430000000002'::uuid
  );

  INSERT INTO public.conversation_participants (id, conversation_id, user_id, last_read_at, joined_at)
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-440000000003'::uuid, 'de000000-0000-4000-8000-430000000002'::uuid, v_super_id,   TIMESTAMPTZ '2025-07-07 14:20:00+05:45', TIMESTAMPTZ '2025-07-07 13:50:00+05:45'),
    ('de000000-0000-4000-8000-440000000004'::uuid, 'de000000-0000-4000-8000-430000000002'::uuid, v_student_id, TIMESTAMPTZ '2025-07-07 14:05:00+05:45', TIMESTAMPTZ '2025-07-07 13:50:00+05:45')
  ) AS v(id, conversation_id, user_id, last_read_at, joined_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.conversation_participants existing
    WHERE existing.id = v.id
       OR (existing.conversation_id = v.conversation_id AND existing.user_id = v.user_id)
  );

  INSERT INTO public.messages (id, institution_id, conversation_id, sender_user_id, body, created_at)
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-450000000004'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-430000000002'::uuid, v_student_id,
      'Namaste Admin! With my Final Term 2081 GPA 3.80 result published, is my Merit Scholarship renewed automatically for 2082 BS?',
      TIMESTAMPTZ '2025-07-07 13:55:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-450000000005'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-430000000002'::uuid, v_super_id,
      'Yes! Your 50% Academic Merit Scholarship (Demo) is active for 2082 BS. You can verify the adjusted tuition ledger under Finance & Fees.',
      TIMESTAMPTZ '2025-07-07 14:20:00+05:45'
    )
  ) AS v(id, institution_id, conversation_id, sender_user_id, body, created_at)
  WHERE NOT EXISTS (SELECT 1 FROM public.messages existing WHERE existing.id = v.id);
END;
$$;

-- =============================================================================
-- 15. Secondary Student Account Demo Data (cavyaaaa@gmail.com)
--     Looks up the live student UUID dynamically from public.profiles — NEVER
--     invents a UUID, NEVER touches auth.users, and NEVER modifies roles/status.
--     If cavyaaaa@gmail.com is not yet registered as an active student, this
--     section emits a NOTICE and skips cleanly.
--     Leaves DEMO-ATC-02 un-enrolled so this student can also test the live
--     Choose Institution -> Detail -> Confirm -> Admin Approve workflow.
-- =============================================================================
DO $$
DECLARE
  v_super_id    uuid;
  v_student2_id uuid;
  v_svms_id     constant uuid := 'de000000-0000-4000-8000-010000000001'::uuid;
  v_sess_2082   constant uuid := 'de000000-0000-4000-8000-020000000002'::uuid;
  v_cls_g10     constant uuid := 'de000000-0000-4000-8000-040000000002'::uuid;
  v_sec_g10a    constant uuid := 'de000000-0000-4000-8000-050000000003'::uuid;
  v_sub_math    constant uuid := 'de000000-0000-4000-8000-060000000001'::uuid;
  v_sub_sci     constant uuid := 'de000000-0000-4000-8000-060000000002'::uuid;
  v_course_m10  constant uuid := 'de000000-0000-4000-8000-110000000001'::uuid;
  v_course_s10  constant uuid := 'de000000-0000-4000-8000-110000000002'::uuid;
BEGIN
  SELECT id INTO v_student2_id
  FROM public.profiles
  WHERE lower(email) = 'cavyaaaa@gmail.com'
    AND primary_role = 'student'::public.app_role
    AND account_status = 'active'::public.account_status
  LIMIT 1;

  IF v_student2_id IS NULL THEN
    RAISE NOTICE
      'Skipping Section 15 demo records for cavyaaaa@gmail.com (no matching active student profile found).';
    RETURN;
  END IF;

  SELECT id INTO v_super_id
  FROM public.profiles
  WHERE lower(email) = 'deepakkarki691@gmail.com'
    AND primary_role = 'super_admin'::public.app_role
    AND account_status = 'active'::public.account_status
  LIMIT 1;

  -- 15.1 Active Student Membership in DEMO-SVMS-01 (keeps DEMO-ATC-02 un-enrolled)
  INSERT INTO public.institution_memberships (
    id, user_id, institution_id, role_key, status,
    student_id_number, class_name, section_name,
    subjects, admin_notes
  )
  SELECT
    'de000000-0000-4000-8000-280000000003'::uuid,
    v_student2_id,
    v_svms_id,
    'student'::public.app_role,
    'active'::public.membership_status,
    'DEMO-SVMS-G10-002',
    'Grade 10',
    'A',
    '{}'::text[],
    'Seeded by /supabase/demo/seed.sql for cavyaaaa@gmail.com. Safe to remove via cleanup.sql.'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.institution_memberships existing
    WHERE existing.id = 'de000000-0000-4000-8000-280000000003'::uuid
       OR (
         existing.user_id = v_student2_id
         AND existing.institution_id = v_svms_id
         AND existing.role_key = 'student'::public.app_role
       )
  );

  -- 15.2 Student Enrollment (Grade 10 Section A, Roll 2)
  INSERT INTO public.student_enrollments (
    id, institution_id, session_id, student_user_id, class_id, section_id,
    student_id_number, roll_number, enrollment_date, status, notes
  )
  SELECT
    'de000000-0000-4000-8000-290000000002'::uuid,
    v_svms_id,
    v_sess_2082,
    v_student2_id,
    v_cls_g10,
    v_sec_g10a,
    'DEMO-SVMS-G10-002',
    2,
    DATE '2025-04-14',
    'active'::public.enrollment_status,
    'Demo Grade 10 Section A enrollment for cavyaaaa@gmail.com.'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.student_enrollments existing
    WHERE existing.id = 'de000000-0000-4000-8000-290000000002'::uuid
       OR (existing.institution_id = v_svms_id AND existing.student_id_number = 'DEMO-SVMS-G10-002')
       OR (existing.institution_id = v_svms_id AND existing.session_id = v_sess_2082 AND existing.student_user_id = v_student2_id AND existing.status = 'active')
  );

  -- 15.3 Daily Attendance Records (Prefix 30: 08–12)
  INSERT INTO public.attendance_records (
    id, institution_id, session_id, class_id, section_id, subject_id,
    student_user_id, enrollment_id, attendance_date, bs_date_label,
    status, marked_by, remarks
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-300000000008'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student2_id, 'de000000-0000-4000-8000-290000000002'::uuid, DATE '2025-07-06', '2082-03-22 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000009'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student2_id, 'de000000-0000-4000-8000-290000000002'::uuid, DATE '2025-07-07', '2082-03-23 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000010'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student2_id, 'de000000-0000-4000-8000-290000000002'::uuid, DATE '2025-07-08', '2082-03-24 BS', 'present'::public.attendance_status, v_super_id, 'On time (Demo)'),
    ('de000000-0000-4000-8000-300000000011'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student2_id, 'de000000-0000-4000-8000-290000000002'::uuid, DATE '2025-07-09', '2082-03-25 BS', 'late'::public.attendance_status,    v_super_id, 'Arrived 5 minutes late (Demo)'),
    ('de000000-0000-4000-8000-300000000012'::uuid, v_svms_id, v_sess_2082, v_cls_g10, v_sec_g10a, NULL::uuid, v_student2_id, 'de000000-0000-4000-8000-290000000002'::uuid, DATE '2025-07-10', '2082-03-26 BS', 'excused'::public.attendance_status, v_super_id, 'Family event leave approved (Demo)')
  ) AS v(
    id, institution_id, session_id, class_id, section_id, subject_id,
    student_user_id, enrollment_id, attendance_date, bs_date_label,
    status, marked_by, remarks
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.attendance_records existing
    WHERE existing.id = v.id
       OR (
         existing.class_id = v.class_id
         AND existing.subject_id IS NULL
         AND existing.student_user_id = v.student_user_id
         AND existing.attendance_date = v.attendance_date
       )
  );

  -- 15.4 LMS Course Enrollments, Progress, Submission & Discussion Reply (Prefixes 31–34)
  INSERT INTO public.lms_course_enrollments (
    id, institution_id, course_id, student_user_id, enrolled_at, last_lesson_id
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-310000000003'::uuid, v_svms_id, v_course_m10, v_student2_id, TIMESTAMPTZ '2025-04-16 09:30:00+05:45', 'de000000-0000-4000-8000-140000000001'::uuid),
    ('de000000-0000-4000-8000-310000000004'::uuid, v_svms_id, v_course_s10, v_student2_id, TIMESTAMPTZ '2025-04-16 09:35:00+05:45', 'de000000-0000-4000-8000-140000000003'::uuid)
  ) AS v(id, institution_id, course_id, student_user_id, enrolled_at, last_lesson_id)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_course_enrollments existing
    WHERE existing.id = v.id
       OR (existing.course_id = v.course_id AND existing.student_user_id = v.student_user_id)
  );

  INSERT INTO public.lms_lesson_progress (
    id, institution_id, course_id, lesson_id, student_user_id,
    is_completed, completed_at, last_accessed_at
  )
  SELECT v.*
  FROM (VALUES
    ('de000000-0000-4000-8000-320000000004'::uuid, v_svms_id, v_course_m10, 'de000000-0000-4000-8000-140000000001'::uuid, v_student2_id, true,  TIMESTAMPTZ '2025-07-03 17:10:00+05:45', TIMESTAMPTZ '2025-07-03 17:10:00+05:45'),
    ('de000000-0000-4000-8000-320000000005'::uuid, v_svms_id, v_course_s10, 'de000000-0000-4000-8000-140000000003'::uuid, v_student2_id, false, NULL::timestamptz,                         TIMESTAMPTZ '2025-07-06 18:00:00+05:45')
  ) AS v(id, institution_id, course_id, lesson_id, student_user_id, is_completed, completed_at, last_accessed_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_lesson_progress existing
    WHERE existing.id = v.id
       OR (existing.lesson_id = v.lesson_id AND existing.student_user_id = v.student_user_id)
  );

  INSERT INTO public.lms_assignment_submissions (
    id, institution_id, course_id, assignment_id, student_user_id,
    answer_text, attempt_number, status, submitted_at
  )
  SELECT
    'de000000-0000-4000-8000-330000000002'::uuid,
    v_svms_id,
    v_course_m10,
    'de000000-0000-4000-8000-160000000001'::uuid,
    v_student2_id,
    '[DEMO SUBMISSION] Submitted Venn diagram exercise solutions with labeled set diagrams and complement checks for Exercise 1.',
    1,
    'submitted'::public.submission_status,
    TIMESTAMPTZ '2025-07-06 18:20:00+05:45'
  WHERE NOT EXISTS (
    SELECT 1 FROM public.lms_assignment_submissions existing
    WHERE existing.id = 'de000000-0000-4000-8000-330000000002'::uuid
       OR (existing.assignment_id = 'de000000-0000-4000-8000-160000000001'::uuid AND existing.student_user_id = v_student2_id)
  );

  IF EXISTS (
    SELECT 1 FROM public.lms_discussions
    WHERE id = 'de000000-0000-4000-8000-340000000001'::uuid
  ) THEN
    INSERT INTO public.lms_discussions (
      id, institution_id, course_id, parent_id, author_user_id, title, body, is_pinned, created_at
    )
    SELECT
      'de000000-0000-4000-8000-340000000003'::uuid,
      v_svms_id, v_course_m10, 'de000000-0000-4000-8000-340000000001'::uuid, v_student2_id,
      NULL::text,
      'Could we also share one extra practice problem on symmetric difference before Friday?',
      false, TIMESTAMPTZ '2025-07-04 19:15:00+05:45'
    WHERE NOT EXISTS (
      SELECT 1 FROM public.lms_discussions existing
      WHERE existing.id = 'de000000-0000-4000-8000-340000000003'::uuid
    );
  END IF;

  -- 15.5 Submitted Exam Marks for First Term 2082 (only while in marks_entry)
  IF EXISTS (
    SELECT 1 FROM public.examinations
    WHERE id = 'de000000-0000-4000-8000-190000000001'::uuid
      AND status = 'marks_entry'::public.exam_status
  ) THEN
    INSERT INTO public.student_exam_marks (
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    SELECT v.*
    FROM (VALUES
      ('de000000-0000-4000-8000-350000000005'::uuid, v_svms_id, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-210000000001'::uuid, v_cls_g10, v_sub_math, v_student2_id, 66.00, 23.00, false, 'Well-structured steps and neat graphs (Demo).', 'submitted'::public.marks_status, v_super_id),
      ('de000000-0000-4000-8000-350000000006'::uuid, v_svms_id, 'de000000-0000-4000-8000-190000000001'::uuid, 'de000000-0000-4000-8000-210000000002'::uuid, v_cls_g10, v_sub_sci,  v_student2_id, 63.00, 22.00, false, 'Clear lab observation notes (Demo).', 'submitted'::public.marks_status, v_super_id)
    ) AS v(
      id, institution_id, examination_id, exam_schedule_id, class_id, subject_id,
      student_user_id, theory_marks, practical_marks, is_absent, remarks, status, entered_by
    )
    WHERE NOT EXISTS (
      SELECT 1 FROM public.student_exam_marks existing
      WHERE existing.id = v.id
         OR (existing.exam_schedule_id = v.exam_schedule_id AND existing.student_user_id = v.student_user_id)
    );
  END IF;

  -- 15.6 Student Fee Accounts, Payments & Receipts (Prefixes 39, 41, 42 — ALL clearly Demo)
  INSERT INTO public.student_fee_accounts (
    id, institution_id, student_user_id, fee_structure_id, academic_session_id,
    class_id, title, category, base_amount_npr, discount_id, discount_amount_npr,
    scholarship_id, scholarship_amount_npr, net_amount_npr, paid_amount_npr,
    refunded_amount_npr, currency, due_date, status, notes, created_by
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-390000000004'::uuid,
      v_svms_id, v_student2_id, 'de000000-0000-4000-8000-230000000002'::uuid, v_sess_2082, v_cls_g10,
      '[DEMO — NOT A REAL TRANSACTION] Grade 10 First Term Exam Fee',
      'examination'::public.fee_category,
      1200.00, NULL::uuid, 0.00, NULL::uuid, 0.00,
      1200.00, 1200.00, 0.00, 'NPR', DATE '2025-07-05',
      'paid'::public.fee_account_status,
      '[DEMO — NOT A REAL TRANSACTION] Sample settled examination fee account.',
      v_super_id
    ),
    (
      'de000000-0000-4000-8000-390000000005'::uuid,
      v_svms_id, v_student2_id, 'de000000-0000-4000-8000-230000000001'::uuid, v_sess_2082, v_cls_g10,
      '[DEMO — NOT A REAL TRANSACTION] Grade 10 Monthly Tuition — Baisakh',
      'tuition'::public.fee_category,
      4500.00, NULL::uuid, 0.00, NULL::uuid, 0.00,
      4500.00, 2250.00, 0.00, 'NPR', DATE '2025-07-20',
      'partial'::public.fee_account_status,
      '[DEMO — NOT A REAL TRANSACTION] Sample partial tuition statement.',
      v_super_id
    )
  ) AS v(
    id, institution_id, student_user_id, fee_structure_id, academic_session_id,
    class_id, title, category, base_amount_npr, discount_id, discount_amount_npr,
    scholarship_id, scholarship_amount_npr, net_amount_npr, paid_amount_npr,
    refunded_amount_npr, currency, due_date, status, notes, created_by
  )
  WHERE NOT EXISTS (SELECT 1 FROM public.student_fee_accounts existing WHERE existing.id = v.id);

  INSERT INTO public.fee_payments (
    id, institution_id, fee_account_id, installment_id, student_user_id,
    amount_npr, currency, method, status, idempotency_key,
    transaction_reference, signature_verified, paid_at,
    recorded_by, verified_by, verified_at, notes
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-410000000004'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-390000000004'::uuid, NULL::uuid, v_student2_id,
      1200.00, 'NPR', 'cash'::public.payment_method, 'completed'::public.payment_status,
      'demo-p3-s2-exam-fee-0004', 'DEMO-CASH-2082-004', false,
      TIMESTAMPTZ '2025-07-03 10:15:00+05:45',
      v_super_id, v_super_id, TIMESTAMPTZ '2025-07-03 10:15:00+05:45',
      '[DEMO — NOT A REAL TRANSACTION] Sample counter cash exam fee payment.'
    ),
    (
      'de000000-0000-4000-8000-410000000005'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-390000000005'::uuid, NULL::uuid, v_student2_id,
      2250.00, 'NPR', 'cash'::public.payment_method, 'completed'::public.payment_status,
      'demo-p3-s2-tuition-0005', 'DEMO-CASH-2082-005', false,
      TIMESTAMPTZ '2025-07-04 12:30:00+05:45',
      v_super_id, v_super_id, TIMESTAMPTZ '2025-07-04 12:30:00+05:45',
      '[DEMO — NOT A REAL TRANSACTION] Sample partial tuition counter payment.'
    )
  ) AS v(
    id, institution_id, fee_account_id, installment_id, student_user_id,
    amount_npr, currency, method, status, idempotency_key,
    transaction_reference, signature_verified, paid_at,
    recorded_by, verified_by, verified_at, notes
  )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.fee_payments existing
    WHERE existing.id = v.id
       OR (existing.institution_id = v.institution_id AND existing.idempotency_key = v.idempotency_key)
  );

  INSERT INTO public.payment_receipts (
    id, institution_id, payment_id, student_user_id, receipt_number,
    amount_npr, currency, issued_at, issued_by, snapshot
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-420000000003'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-410000000004'::uuid, v_student2_id,
      'DEMO-RCPT-2082-0003', 1200.00, 'NPR',
      TIMESTAMPTZ '2025-07-03 10:16:00+05:45', v_super_id,
      jsonb_build_object(
        'demo', true,
        'disclaimer', '[DEMO — NOT A REAL TRANSACTION]',
        'title', 'Grade 10 First Term Exam Fee',
        'method', 'cash',
        'reference', 'DEMO-CASH-2082-004'
      )
    ),
    (
      'de000000-0000-4000-8000-420000000004'::uuid,
      v_svms_id, 'de000000-0000-4000-8000-410000000005'::uuid, v_student2_id,
      'DEMO-RCPT-2082-0004', 2250.00, 'NPR',
      TIMESTAMPTZ '2025-07-04 12:31:00+05:45', v_super_id,
      jsonb_build_object(
        'demo', true,
        'disclaimer', '[DEMO — NOT A REAL TRANSACTION]',
        'title', 'Grade 10 Monthly Tuition — Baisakh (Partial)',
        'method', 'cash',
        'reference', 'DEMO-CASH-2082-005'
      )
    )
  ) AS v(id, institution_id, payment_id, student_user_id, receipt_number, amount_npr, currency, issued_at, issued_by, snapshot)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.payment_receipts existing
    WHERE existing.id = v.id
       OR existing.payment_id = v.payment_id
       OR (existing.institution_id = v.institution_id AND existing.receipt_number = v.receipt_number)
  );

  -- 15.7 Direct Conversation Thread with Superadmin/Admin (Prefixes 43–45)
  IF v_super_id IS NOT NULL THEN
    INSERT INTO public.conversations (
      id, institution_id, subject, conversation_type, created_by, last_message_at, is_archived
    )
    SELECT
      'de000000-0000-4000-8000-430000000003'::uuid,
      v_svms_id,
      'Lab Notebook & Science Exhibition Registration (Demo)',
      'direct_teacher_student'::public.conversation_type,
      v_student2_id,
      TIMESTAMPTZ '2025-07-07 15:10:00+05:45',
      false
    WHERE NOT EXISTS (
      SELECT 1 FROM public.conversations existing
      WHERE existing.id = 'de000000-0000-4000-8000-430000000003'::uuid
    );

    INSERT INTO public.conversation_participants (id, conversation_id, user_id, last_read_at, joined_at)
    SELECT v.*
    FROM (VALUES
      ('de000000-0000-4000-8000-440000000005'::uuid, 'de000000-0000-4000-8000-430000000003'::uuid, v_super_id,    TIMESTAMPTZ '2025-07-07 15:10:00+05:45', TIMESTAMPTZ '2025-07-07 14:40:00+05:45'),
      ('de000000-0000-4000-8000-440000000006'::uuid, 'de000000-0000-4000-8000-430000000003'::uuid, v_student2_id, TIMESTAMPTZ '2025-07-07 14:45:00+05:45', TIMESTAMPTZ '2025-07-07 14:40:00+05:45')
    ) AS v(id, conversation_id, user_id, last_read_at, joined_at)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.conversation_participants existing
      WHERE existing.id = v.id
         OR (existing.conversation_id = v.conversation_id AND existing.user_id = v.user_id)
    );

    INSERT INTO public.messages (id, institution_id, conversation_id, sender_user_id, body, created_at)
    SELECT v.*
    FROM (VALUES
      (
        'de000000-0000-4000-8000-450000000006'::uuid,
        v_svms_id, 'de000000-0000-4000-8000-430000000003'::uuid, v_student2_id,
        'Namaste! Where should our Grade 10 team submit our prototype outline for the Science & Robotics Exhibition?',
        TIMESTAMPTZ '2025-07-07 14:45:00+05:45'
      ),
      (
        'de000000-0000-4000-8000-450000000007'::uuid,
        v_svms_id, 'de000000-0000-4000-8000-430000000003'::uuid, v_super_id,
        'Namaste! Please submit your outline to the Science & Technology desk or upload it with your LMS practical notes before Shrawan 15.',
        TIMESTAMPTZ '2025-07-07 15:10:00+05:45'
      )
    ) AS v(id, institution_id, conversation_id, sender_user_id, body, created_at)
    WHERE NOT EXISTS (SELECT 1 FROM public.messages existing WHERE existing.id = v.id);
  END IF;

  -- 15.8 Demo Notifications for cavyaaaa@gmail.com (Prefix 46: 06–10)
  INSERT INTO public.notifications (
    id, institution_id, recipient_user_id, category, title, body,
    action_url, dedupe_key, read_at, created_at
  )
  SELECT v.*
  FROM (VALUES
    (
      'de000000-0000-4000-8000-460000000006'::uuid,
      v_svms_id, v_student2_id, 'announcement'::public.notification_category,
      'Science & Robotics Exhibition Open (Demo)',
      'Register your working prototype with the Science & Technology department before Shrawan 15.',
      '/dashboard/communication?tab=notices', 'demo_p3_s2_exhibition', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-07 09:00:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000007'::uuid,
      v_svms_id, v_student2_id, 'assignment'::public.notification_category,
      'Exercise 1 Submission Received (Demo)',
      'Your Mathematics Exercise 1 submission is queued for instructor review.',
      '/dashboard/lms', 'demo_p3_s2_submission_ex1', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-06 18:25:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000008'::uuid,
      v_svms_id, v_student2_id, 'examination'::public.notification_category,
      'First Term 2082 Schedule Published (Demo)',
      'Review your Grade 10 exam dates, Hall A seating, and practical timings.',
      '/dashboard/exams', 'demo_p3_s2_exam_schedule', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-05 11:30:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000009'::uuid,
      v_svms_id, v_student2_id, 'fee'::public.notification_category,
      '[DEMO] Partial Tuition Payment Recorded',
      '[DEMO — NOT A REAL TRANSACTION] Receipt DEMO-RCPT-2082-0004 issued for NPR 2,250.',
      '/dashboard/finance', 'demo_p3_s2_fee_receipt', NULL::timestamptz,
      TIMESTAMPTZ '2025-07-04 12:35:00+05:45'
    ),
    (
      'de000000-0000-4000-8000-460000000010'::uuid,
      v_svms_id, v_student2_id, 'system'::public.notification_category,
      'Welcome to Sagarmatha Valley Model School (Demo)',
      'Your Grade 10 Section A access is active. Browse additional institutions from Profile > Choose Institution.',
      '/dashboard/profile#institution-selection', 'demo_p3_s2_welcome',
      TIMESTAMPTZ '2025-07-02 10:00:00+05:45',
      TIMESTAMPTZ '2025-07-01 09:00:00+05:45'
    )
  ) AS v(id, institution_id, recipient_user_id, category, title, body, action_url, dedupe_key, read_at, created_at)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.notifications existing
    WHERE existing.id = v.id
       OR (existing.recipient_user_id = v.recipient_user_id AND existing.dedupe_key = v.dedupe_key)
  );
END;
$$;

COMMIT;

-- -----------------------------------------------------------------------------
-- Verification summary (read-only)
-- -----------------------------------------------------------------------------
SELECT 'institutions' AS table_name, count(*) AS demo_row_count
  FROM public.institutions WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'institution_settings', count(*)
  FROM public.institution_settings WHERE institution_id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'institution_memberships', count(*)
  FROM public.institution_memberships WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'academic_sessions', count(*)
  FROM public.academic_sessions WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'departments', count(*)
  FROM public.departments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'academic_classes', count(*)
  FROM public.academic_classes WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'class_sections', count(*)
  FROM public.class_sections WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'subjects', count(*)
  FROM public.subjects WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'class_subjects', count(*)
  FROM public.class_subjects WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'admission_applications', count(*)
  FROM public.admission_applications WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'student_enrollments', count(*)
  FROM public.student_enrollments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'attendance_records', count(*)
  FROM public.attendance_records WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'timetable_periods', count(*)
  FROM public.timetable_periods WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'timetable_entries', count(*)
  FROM public.timetable_entries WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_courses', count(*)
  FROM public.lms_courses WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_course_enrollments', count(*)
  FROM public.lms_course_enrollments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_modules', count(*)
  FROM public.lms_modules WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_chapters', count(*)
  FROM public.lms_chapters WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_lessons', count(*)
  FROM public.lms_lessons WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_resources', count(*)
  FROM public.lms_resources WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_lesson_progress', count(*)
  FROM public.lms_lesson_progress WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_assignments', count(*)
  FROM public.lms_assignments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_assignment_submissions', count(*)
  FROM public.lms_assignment_submissions WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_discussions', count(*)
  FROM public.lms_discussions WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'grading_configs', count(*)
  FROM public.grading_configs WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'grade_boundaries', count(*)
  FROM public.grade_boundaries WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'examinations', count(*)
  FROM public.examinations WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'exam_classes', count(*)
  FROM public.exam_classes WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'exam_schedules', count(*)
  FROM public.exam_schedules WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'exam_assessment_components', count(*)
  FROM public.exam_assessment_components WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'student_exam_marks', count(*)
  FROM public.student_exam_marks WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'exam_results', count(*)
  FROM public.exam_results WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'result_publications', count(*)
  FROM public.result_publications WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'fee_structures', count(*)
  FROM public.fee_structures WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'fee_discounts', count(*)
  FROM public.fee_discounts WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'scholarships', count(*)
  FROM public.scholarships WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'student_scholarships', count(*)
  FROM public.student_scholarships WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'student_fee_accounts', count(*)
  FROM public.student_fee_accounts WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'fee_installments', count(*)
  FROM public.fee_installments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'fee_payments', count(*)
  FROM public.fee_payments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'payment_receipts', count(*)
  FROM public.payment_receipts WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'notices', count(*)
  FROM public.notices WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'conversations', count(*)
  FROM public.conversations WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'conversation_participants', count(*)
  FROM public.conversation_participants WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'messages', count(*)
  FROM public.messages WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'notifications (demo + msg-trigger)', count(*)
  FROM public.notifications
  WHERE id::text LIKE 'de000000-0000-4000-8000-%'
     OR dedupe_key LIKE 'msg_de000000-0000-4000-8000-%'
UNION ALL SELECT 'institution_inquiries', count(*)
  FROM public.institution_inquiries WHERE id::text LIKE 'de000000-0000-4000-8000-%'
ORDER BY table_name;
