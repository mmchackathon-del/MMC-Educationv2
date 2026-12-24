# MMC Education (Siksha Nepal) — Demo Data & Presentation Environment

This directory contains controlled, idempotent SQL scripts to populate and later remove a complete fictional presentation environment for **MMC Education** inside Supabase.

**Neither script is executed automatically.** Both files live outside `/supabase/migrations/` and must be run manually inside the **Supabase SQL Editor**.

---

## Files

| File | Purpose |
| --- | --- |
| `seed.sql` | Inserts fictional structural demo records (`01`–`27`) and, when both verified live accounts exist, interconnected user-bound presentation records (`28`–`46`). |
| `cleanup.sql` | Safely removes **only** records inserted by `seed.sql` and trigger/RPC companion rows tied strictly to those demo UUIDs. Preserves all real records and aborts on ambiguity. |
| `README.md` | Setup, permissions, inventory, limitations, and verification guide. |

---

## Prerequisites & Required Permissions

1. **Apply migrations `0001` through `0016`** in order (or run the updated consolidated `/supabase/complete_schema.sql`). Migration `0016_phase16_institution_selection_directory.sql` is required for the rich institution directory, program/course detail view, decision history (`reviewed_by`, `reviewed_at`, `decision_notes`), and atomic student approval RPC (`decide_student_institution_request`).
2. **Run inside the Supabase SQL Editor** using the trusted `postgres`/project-owner role.
   - Do **not** execute these scripts via `anon` or `authenticated` client APIs.
   - Do **not** disable Row Level Security (RLS).
   - Never commit or paste service-role keys into frontend code.
3. **Verified accounts targeted by Sections 13, 14.10, and 15 of `seed.sql`:**
   - **Superadmin:** `deepakkarki691@gmail.com` (`02ec02ac-685f-487c-be89-ac7fd350807e`, `primary_role = 'super_admin'`, `account_status = 'active'`)
   - **Student 1:** `deepak.k.xettri@gmail.com` (`663dd99d-ba99-4735-9c5c-7ec1b75ae5f8`, `primary_role = 'student'`, `account_status = 'active'`)
   - **Student 2 (dynamic lookup):** `cavyaaaa@gmail.com` (looked up by `lower(email) = 'cavyaaaa@gmail.com'`, `primary_role = 'student'`, `account_status = 'active'` — never hardcoded)
   - `seed.sql` **never** modifies `auth.users` or `profiles` (`primary_role`, `account_status`, `full_name`, `email`).
   - If any account is absent or inactive, its guarded section emits a `NOTICE` and skips cleanly while still seeding the structural catalog (`01`–`27`).

---

## How to Run (Supabase SQL Editor)

### 1. Seed Demo Data
1. Open **Supabase Dashboard → SQL Editor → New query**.
2. Paste the full contents of `/supabase/demo/seed.sql`.
3. Click **Run**.
4. Confirm the trailing read-only verification query returns expected counts for every table (see inventory below).
5. *(Optional idempotency check)* Re-run `seed.sql` a second time and verify every `demo_row_count` remains identical.

### 2. Clean Up Demo Data
1. Open **Supabase Dashboard → SQL Editor → New query**.
2. Paste the full contents of `/supabase/demo/cleanup.sql`.
3. Click **Run**.
4. Confirm the trailing read-only verification query shows **`demo_remaining = 0`** across every row and your real `non_demo_preserved` counts remain unchanged.
5. *(Important)* If you created live test data inside a demo institution during your presentation (for example, submitting a new verification application for `DEMO-ATC-02`, posting a new chat message, or creating a new fee account), `cleanup.sql` intentionally **aborts before deleting anything** so you can review and remove those custom rows manually first.

---

## Deterministic UUID Namespace Map

All explicitly seeded rows use RFC 4122 v4 UUIDs matching `de000000-0000-4000-8000-<prefix><10-hex-suffix>`:

| Prefix | Table | Demo Count | Notes |
| --- | --- | ---: | --- |
| `01` | `institutions` | 3 | `DEMO-SVMS-01` (active, enriched), `DEMO-ATC-02` (active, enriched, un-enrolled for live selection demo), `DEMO-LCA-03` (inactive) |
| `02` | `academic_sessions` | 4 | BS (`2081`, `2082` current) & AD (`2025`, `2026` current) |
| `03` | `departments` | 8 | 5 core + 3 Phase 3 (`MGMT-DEMO`, `ECE-DEMO`, `ASH-DEMO`) |
| `04` | `academic_classes` | 9 | Grade 9–12 Science/Management & Diploma IT/Civil/Electronics |
| `05` | `class_sections` | 11 | Sections A/B across demo classes |
| `06` | `subjects` | 14 | Core school & technical diploma subjects |
| `07` | `class_subjects` | 14 | Subject-class-teacher mappings |
| `08` | `admission_applications` | 8 | Covers all 5 statuses (`submitted`, `under_review`, `accepted`, `rejected`, `enrolled`) |
| `09` | `timetable_periods` | 9 | Teaching periods + breaks |
| `10` | `timetable_entries` | 14 | Nepal week (Sunday = `0` .. Thursday = `4`), zero room/teacher conflicts |
| `11` | `lms_courses` | 6 | 5 published (`available_until = NULL`, including 2 on `DEMO-ATC-02`), 1 draft |
| `12` | `lms_modules` | 3 | Module hierarchy |
| `13` | `lms_chapters` | 3 | Chapter hierarchy |
| `14` | `lms_lessons` | 4 | Published text lessons |
| `15` | `lms_resources` | 2 | Placeholder `@example.invalid` external links |
| `16` | `lms_assignments` | 3 | Course assignments |
| `17` | `grading_configs` | 2 | 4.0 GPA scale & percentage scale |
| `18` | `grade_boundaries` | 10 | NEB-style A+..NG & Distinction..Fail |
| `19` | `examinations` | 4 | `draft`, `scheduled`, `marks_entry`, and `published` (2081 Final) |
| `20` | `exam_classes` | 4 | Examination-class assignments |
| `21` | `exam_schedules` | 5 | Math, Science, and SQL schedules with theory/practical marks |
| `22` | `exam_assessment_components` | 3 | Written theory, lab practical, internal project/viva |
| `23` | `fee_structures` | 7 | NPR-only fee templates (Phase 3 adds lab, library, and civil diploma fees) |
| `24` | `fee_discounts` | 2 | Sibling concession & early admission rebate |
| `25` | `scholarships` | 2 | Merit scholarship & community grant |
| `26` | `notices` | 10 | Core notices + Phase 3 events, workshops, sports week & deadlines |
| `27` | `institution_inquiries` | 4 | All 4 statuses (`new`, `reviewed`, `contacted`, `archived`), `@example.invalid` |
| `28` | `institution_memberships` | 2 | Superadmin as `institution_admin` + student as `student` in `DEMO-SVMS-01` |
| `29` | `student_enrollments` | 1 | Student enrolled in `DEMO-SVMS-01` Grade 10 Section A |
| `30` | `attendance_records` | 7 | Covers `present`, `late`, `excused`, `absent` |
| `31` | `lms_course_enrollments` | 2 | Student enrolled in `DEMO-M10` and `DEMO-S10` |
| `32` | `lms_lesson_progress` | 3 | 2 completed lessons, 1 in progress |
| `33` | `lms_assignment_submissions` | 1 | `submitted` status ready for live grading |
| `34` | `lms_discussions` | 2 | Pinned faculty thread + student reply |
| `35` | `student_exam_marks` | 4 | Submitted marks for `2081 Final` (published) and `2082 First Term` (marks_entry) |
| `36` | `exam_results` | 1 | Published result (`179/200`, `89.50%`, GPA `3.80`, Grade `A`, `pass`) |
| `37` | `result_publications` | 1 | Publication record for `Final Term Examination 2081 — Published (Demo)` |
| `38` | `student_scholarships` | 1 | Approved 50% academic merit concession (`[DEMO — NOT A REAL TRANSACTION]`) |
| `39` | `student_fee_accounts` | 3 | 1 `paid`, 1 `partial`, 1 `pending` (`[DEMO — NOT A REAL TRANSACTION]`) |
| `40` | `fee_installments` | 2 | 1 `paid`, 1 `pending` on the partial tuition account |
| `41` | `fee_payments` | 3 | 2 `completed` cash payments, 1 `awaiting_verification` bank voucher |
| `42` | `payment_receipts` | 2 | Matches completed demo cash payments (`DEMO-RCPT-2082-0001/0002`) |
| `43` | `conversations` | 2 | Exam prep Q&A + scholarship renewal thread in `DEMO-SVMS-01` |
| `44` | `conversation_participants` | 4 | Superadmin & student across both threads |
| `45` | `messages` | 5 | Realistic Q&A exchanges across both threads |
| `46` | `notifications` | 5 | Explicit demo notifications for both accounts (plus trigger/RPC companion rows with `msg_` and `adm_decision_` prefixes) |

---

## Presentation Walkthrough Guide

### End-to-End Student Institution Selection Demo (Priority Workflow)
1. **Sign in as Student (`deepak.k.xettri@gmail.com`).**
   - On the **Student Dashboard**, click **Choose Institution** (top institution card or quick action → `/dashboard/profile#institution-selection`).
   - Browse active institutions with search, **Province**, and **Type** filters.
   - Click **Annapurna Technical Campus (Demo) (`DEMO-ATC-02`)** to open its detailed profile showing official contact details, address, departments (`ECE-DEMO`, `ASH-DEMO`, etc.), available programs/classes, and published LMS courses (`LMS-IT102-D`, `LMS-IT201-D`).
   - Complete the verification form, review the **confirmation summary**, and submit.
   - Confirm the request appears in **Verification Requests & Decision History** with status **Submitted — Pending Review** and next-step guidance.
2. **Sign in as Superadmin (`deepakkarki691@gmail.com`).**
   - Click **Student Requests** on the dashboard (opens `/dashboard/academics?tab=enrollments`).
   - Filter by **Student Requests** or **Pending Review**, add optional **Decision Notes**, and confirm **Accept** (or **Enroll** / **Reject**).
   - Behind the scenes, `decide_student_institution_request()` atomically records `reviewed_by`, `reviewed_at`, and `decision_notes`, activates the student's `institution_memberships` row, sends a student notification, and writes an audit log entry.
3. **Return as Student (`deepak.k.xettri@gmail.com`).**
   - Refresh the dashboard or profile to verify **DEMO-ATC-02** now appears as an **Active Verified Membership**, with decision notes visible and the approval notification in the bell menu.

### Additional Module Walkthroughs
- **As Superadmin (`deepakkarki691@gmail.com`):**
  - **Institutions / Admin Controls:** Inspect active/inactive demo institutions and the 4 `institution_inquiries` across all statuses.
  - **Academics:** Review 8 departments, 9 classes, 11 sections, 14 subjects, 14 non-conflicting timetable entries, 8 admission/verification requests, and attendance records.
  - **LMS:** Open `Grade 10 Mathematics (Demo)` to review the student's `submitted` Exercise 1 and grade it live, plus reply in the pinned Q&A thread.
  - **Examinations:** View the published `Final Term Examination 2081 — Published (Demo)` result (`GPA 3.80 / A`) or moderate/approve `First Term Examination 2082 (Demo)`.
  - **Finance:** Review the `[DEMO — NOT A REAL TRANSACTION]` ledger, completed receipts, and verify pending bank voucher `DEMO-VOUCHER-2082-003` (`NPR 2,250`) live to settle Installment 2.
  - **Communication:** View 10 notices (including events, workshops, sports week, and deadlines), reply in both direct message threads, and inspect unread notifications.
- **As Student (`deepak.k.xettri@gmail.com`):**
  - **LMS:** Access `DEMO-M10` and `DEMO-S10`, inspect lesson progress (2 completed, 1 in progress), view the submitted assignment, and post in discussions.
  - **Examinations:** View published Grade 10 result (`179/200`, `89.50%`, GPA `3.80`, Grade `A`).
  - **Finance:** View paid/partial/pending `[DEMO — NOT A REAL TRANSACTION]` fee statements and receipts.
  - **Communication:** Read published notices, message the faculty/admin contact in both threads, and check notifications.

---

## Important Limitations & Design Notes

- **No fake users or profiles:** Only your two existing verified Supabase Auth accounts are referenced. No `auth.users` or `profiles` rows are inserted, modified, or deleted.
- **No standalone `employees` or `events` tables:** This schema does not define separate `employees` or `events` tables. Staff relationships live in `institution_memberships`, `departments.head_user_id`, `academic_classes.class_teacher_id`, `class_sections.class_teacher_id`, `class_subjects.teacher_user_id`, and `timetable_entries.teacher_user_id`. Events are represented via `notices`, `academic_sessions`, and `examinations`.
- **SQL Editor trigger behavior (`auth.uid()` is `NULL`):**
  - `lms_assignment_submissions` uses `status = 'submitted'` because `trg_protect_submission_grading` strips grades when `auth.uid()` is `NULL`. Grading happens live in the UI as the superadmin.
  - `student_exam_marks` are inserted with `status = 'submitted'` while `Final Term Examination 2081 — Published (Demo)` is temporarily in `'marks_entry'` status, before the script publishes the result and updates the exam to `'published'`.
- **Messaging role rule (migration `0013`):** The verified `super_admin` is given an institutional membership in `DEMO-SVMS-01` with `role_key = 'institution_admin'` (strictly narrower than global `super_admin`) so the student can discover and message them cleanly inside the Communication tab.
- **Finance disclaimer:** Every seeded scholarship award, fee account, installment, payment, receipt, and fee notification is labeled **`[DEMO — NOT A REAL TRANSACTION]`**. External payment gateway configs (`payment_gateway_configs`) remain permanently revoked and untouched.
- **Never-seeded tables:** `student_parent_links`, `fee_refunds`, and `payment_gateway_configs` are not seeded.
- **Storage files:** External LMS resource links use non-resolving `@example.invalid` placeholder URLs; no binary files are uploaded to Supabase Storage.

---

## Verification Queries

After running `seed.sql` or `cleanup.sql`, both scripts automatically run a read-only summary query at the end. You can also verify the two real accounts were left completely unchanged:

```sql
SELECT id, email, full_name, primary_role, account_status
FROM public.profiles
WHERE lower(email) IN ('deepakkarki691@gmail.com', 'deepak.k.xettri@gmail.com', 'cavyaaaa@gmail.com')
ORDER BY email;
```

Expected:
- `cavyaaaa@gmail.com` → `primary_role = student`, `account_status = active`
- `deepakkarki691@gmail.com` → `primary_role = super_admin`, `account_status = active`
- `deepak.k.xettri@gmail.com` → `primary_role = student`, `account_status = active`
