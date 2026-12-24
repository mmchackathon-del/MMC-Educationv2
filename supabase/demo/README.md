# MMC Education (Siksha Nepal) — Comprehensive Platform Guide

## 1. Executive Platform Overview

**MMC Education (Siksha Nepal)** is an enterprise-grade, bilingual (English / Nepali Unicode) Institutional Management and Learning Management Platform designed for schools, higher secondary institutions, colleges, and technical academies across Nepal. 

The platform bridges institutional governance with everyday learning, providing rigorous multi-tenant data isolation, strict role-based access control (RBAC), and real-time collaboration.

---

## 2. Key Working Features & Modules

### A. Admissions & Student Institution Selection
- **Public Institution Directory:** Secure, PII-free directory listing active institutions with province, district, municipality, registration number, contact info, and department/program/course counts.
- **Detailed Institution Profile:** Comprehensive view showcasing official addresses, contact details, academic departments, classes/programs, and published LMS courses.
- **Verification Request Workflow:** Students can select an active institution, submit verification information with guardian and academic history, and track status (`submitted`, `under_review`, `accepted`, `rejected`, `enrolled`) with localized guidance.
- **Atomic Admin Approvals:** Institutional administrators and superadmins review applications, record decision notes, and atomically activate student memberships and notify applicants.

### B. Learning Management System (LMS)
- **Course & Lesson Delivery:** Rich course catalogs structured into modules, chapters, and lessons with progress tracking and completion markers.
- **Assignments & Submissions:** Student assignment uploads with online grading and instructor feedback loops.
- **Discussions & Q&A:** Pinned faculty announcement threads and student-teacher Q&A discussions.

### C. Examinations & Results
- **Term Examination Schedules:** Configurable grading scales, assessment components (theory, practical, internal viva), and room assignments.
- **Marks Entry & Publishing:** Multi-stage workflow (`draft` → `scheduled` → `marks_entry` → `published`) ensuring secure moderation and automated GPA/grade boundary calculation.

### D. Financial Management & Fee Ledgers
- **Fee Structures & Accounts:** NPR-denominated fee templates categorized by tuition, admission, examination, laboratory, and transport.
- **Manual Counter & Voucher Verification:** Offline-first payment recording and accountant verification workflows with watermark-protected demo/institutional receipts.

### E. Communication & Floating Notification Center
- **Targeted Notices:** Audience-scoped announcements (`institution_all`, `teachers`, `students`, `parents`, `class_specific`) with draft, scheduled, published, and archived states.
- **Persistent Messaging:** Secure direct threads and group messaging with Supabase Realtime support.
- **Floating Notification Popover:** Header bell icon featuring a responsive floating alert popover displaying unread badges, quick **Mark Read** actions, and a pinned footer link to view all notifications.

---

## 3. Fields & Sectors Where MMC Education is Helpful

MMC Education is architected to streamline operations across several vital educational and administrative domains:

1. **K-12 Schools & Higher Secondary Academies:**
   - Managing multi-grade student enrollment, daily attendance (with BS/AD calendar support), timetable scheduling, and report card generation.
2. **Colleges & Technical Institutes:**
   - Handling semester-based diploma programs, technical workshop fee ledgers, department head assignments, and curriculum-aligned LMS course catalogs.
3. **Multi-Campus Educational Trusts:**
   - Centralizing governance across multiple institutional branches while maintaining strict Row-Level Security (RLS) data isolation and super_admin audit logging.
4. **Student & Parent Portals:**
   - Empowering learners and guardians to monitor academic progress, examination results, fee statements, and direct communication with educators.

---

## 4. How the Platform Works

- **Architecture:** Built as a single-page React 19 application with TypeScript and Tailwind CSS v4, backed by Supabase PostgreSQL with strict Row-Level Security (RLS) policies, security definer RPCs, and real-time event subscriptions.
- **Bilingual & Localized:** Native support for English and Nepali Unicode across all dashboards, forms, and notification banners.
- **Demo & Presentation Mode:** Includes controlled, idempotent SQL seed (`/supabase/demo/seed.sql`) and cleanup (`/supabase/demo/cleanup.sql`) scripts to populate a complete multi-institution dataset for testing and live demonstrations.
