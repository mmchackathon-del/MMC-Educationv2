-- =============================================================================
-- MMC Education (Siksha Nepal) — Controlled Demo Data Seed Script
-- File: /supabase/demo/seed.sql
-- =============================================================================
-- PURPOSE:
--   Inserts realistic, clearly fictional Nepal education demo records so
--   administrators can test Institutions, Academic Structure, Admissions,
--   Timetables, LMS Courses/Assignments, Examinations Setup, Finance Catalog,
--   Notices, and Superadmin Institution Inquiries.
--
-- EXECUTION CONTEXT (IMPORTANT):
--   - Run MANUALLY inside the Supabase SQL Editor (trusted postgres/admin role).
--   - Do NOT run through anon/authenticated client APIs and do NOT disable RLS.
--   - Keep this file outside /supabase/migrations/ (never auto-run on deploy).
--   - Requires migrations 0001 through 0009 (and recommended 0010–0014) applied.
--
-- DEMO RECORD IDENTIFICATION & OWNERSHIP:
--   - Every explicitly inserted row uses a reserved deterministic UUID in the
--     RFC 4122 v4 namespace: de000000-0000-4000-8000-<12-hex-suffix>.
--   - Institution codes use unique prefixes: DEMO-SVMS-01, DEMO-ATC-02, DEMO-LCA-03.
--   - All emails use the RFC 2606 reserved domain @example.invalid.
--   - All phones use fictional placeholder ranges (+977-01-55501xx / +977-9800000xxx).
--   - Trigger-created companion rows (public.institution_settings,
--     public.activity_logs) are linked directly to the demo institution UUIDs.
--
-- IDEMPOTENCY & SAFETY:
--   - Wrapped in a single transaction (BEGIN ... COMMIT).
--   - Uses INSERT ... SELECT ... WHERE NOT EXISTS (...) so re-running never
--     creates duplicates, never overwrites existing rows, and never re-fires
--     BEFORE/AFTER INSERT audit triggers on already-seeded records.
--   - Never inserts into auth.users, never creates fake superadmin privileges,
--     never modifies real users, profiles, roles, or permissions, and never
--     touches existing non-demo institutions or records.
--
-- FEATURES NOT SEEDED (REQUIRE REAL SUPABASE AUTH USERS):
--   Because public.profiles.id REFERENCES auth.users(id) ON DELETE CASCADE and
--   direct inserts into auth.users are unsupported/unsafe, this script does NOT
--   seed rows requiring NOT NULL references to public.profiles(id):
--     - profiles, institution_memberships, student_parent_links
--     - student_enrollments, attendance_records
--     - lms_course_enrollments, lms_lesson_progress, lms_assignment_submissions,
--       lms_discussions
--     - student_exam_marks, exam_results, result_publications
--     - student_scholarships, student_fee_accounts, fee_payments,
--       payment_receipts, fee_refunds
--     - conversations, conversation_participants, messages, notifications
--   To test user-bound workflows (messaging, notifications, LMS discussions,
--   enrollments, marks, manual fee ledger), create dedicated test accounts via
--   the normal /register flow or Supabase Auth UI and assign them to DEMO-SVMS-01
--   or DEMO-ATC-02 from /dashboard/users.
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
    'published'::public.course_status, DATE '2025-04-14', DATE '2026-04-13',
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
    'published'::public.course_status, DATE '2025-04-14', DATE '2026-04-13',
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
    'draft'::public.course_status, DATE '2025-05-01', DATE '2026-04-13',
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
    'published'::public.course_status, DATE '2026-01-01', DATE '2026-12-31',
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
--     Does NOT seed student_fee_accounts, fee_payments, receipts, or refunds
--     because those require real student profiles and live manual verification.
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

COMMIT;

-- -----------------------------------------------------------------------------
-- Verification summary (read-only)
-- -----------------------------------------------------------------------------
SELECT 'institutions' AS table_name, count(*) AS demo_row_count
  FROM public.institutions WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'institution_settings', count(*)
  FROM public.institution_settings WHERE institution_id::text LIKE 'de000000-0000-4000-8000-%'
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
UNION ALL SELECT 'timetable_periods', count(*)
  FROM public.timetable_periods WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'timetable_entries', count(*)
  FROM public.timetable_entries WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_courses', count(*)
  FROM public.lms_courses WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_modules', count(*)
  FROM public.lms_modules WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_chapters', count(*)
  FROM public.lms_chapters WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_lessons', count(*)
  FROM public.lms_lessons WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_resources', count(*)
  FROM public.lms_resources WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'lms_assignments', count(*)
  FROM public.lms_assignments WHERE id::text LIKE 'de000000-0000-4000-8000-%'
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
UNION ALL SELECT 'fee_structures', count(*)
  FROM public.fee_structures WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'fee_discounts', count(*)
  FROM public.fee_discounts WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'scholarships', count(*)
  FROM public.scholarships WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'notices', count(*)
  FROM public.notices WHERE id::text LIKE 'de000000-0000-4000-8000-%'
UNION ALL SELECT 'institution_inquiries', count(*)
  FROM public.institution_inquiries WHERE id::text LIKE 'de000000-0000-4000-8000-%'
ORDER BY table_name;
