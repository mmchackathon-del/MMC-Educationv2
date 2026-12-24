// Module imports and dependencies.
import type {
  AcademicClassRecord,
  AcademicSessionRecord,
  AppRole,
  CalendarSystem,
  DepartmentRecord,
  InstitutionDetailRecord,
  InstitutionFormPayload,
  InstitutionMemberRow,
  InstitutionSettingsRecord,
  InstitutionType,
  MembershipStatus,
  PaginatedResult,
  SessionStatus,
} from '../types';
import { toSupabaseActionError } from '../utils/adminControls';
import { supabase } from './supabase';

/**
 * Static institution columns configuration mapping.
 */
const INSTITUTION_COLUMNS =
  'id, name, code, logo_url, registration_number, institution_type, province, district, municipality, ward, address, email, phone, website, description, is_active, created_at, updated_at';

/**
 * Queries paginated educational institutions scoped strictly by PostgreSQL RLS policies.
 */
export async function fetchInstitutionsPage(params: {
  page: number;
  pageSize: number;
  search?: string;
  province?: string;
  type?: InstitutionType | 'all';
  status?: 'all' | 'active' | 'inactive';
}): Promise<PaginatedResult<InstitutionDetailRecord>> {
  if (!supabase) {
    return { items: [], totalCount: 0, page: params.page, pageSize: params.pageSize };
  }

  const from = Math.max(0, (params.page - 1) * params.pageSize);
  const to = from + params.pageSize - 1;

  let query = supabase
    .from('institutions')
    .select(INSTITUTION_COLUMNS, { count: 'exact' })
    .order('created_at', { ascending: false })
    .range(from, to);

  const trimmed = params.search?.trim();
  if (trimmed) {
    const safeTerm = trimmed.replace(/[%,()]/g, '');
    query = query.or(
      `name.ilike.%${safeTerm}%,code.ilike.%${safeTerm}%,district.ilike.%${safeTerm}%`
    );
  }
  if (params.province && params.province !== 'all') {
    query = query.eq('province', params.province);
  }
  if (params.type && params.type !== 'all') {
    query = query.eq('institution_type', params.type);
  }
  if (params.status === 'active') {
    query = query.eq('is_active', true);
  } else if (params.status === 'inactive') {
    query = query.eq('is_active', false);
  }

  const { data, error, count } = await query;
  if (error) {
    throw toSupabaseActionError(error, 'Failed to load institutions.');
  }

  return {
    items: (data ?? []) as InstitutionDetailRecord[],
    totalCount: count ?? 0,
    page: params.page,
    pageSize: params.pageSize,
  };
}

/**
 * Fetches a compact list of institutions accessible to the current user for switching.
 */
export async function fetchAccessibleInstitutionsList(): Promise<InstitutionDetailRecord[]> {
  if (!supabase) {
    return [];
  }
  const { data, error } = await supabase
    .from('institutions')
    .select(INSTITUTION_COLUMNS)
    .order('name', { ascending: true })
    .limit(100);
  if (error) {
    throw new Error('Failed to load accessible institutions.');
  }
  return (data ?? []) as InstitutionDetailRecord[];
}

/**
 * Fetches a single institution profile by ID under RLS enforcement.
 */
export async function fetchInstitutionById(
  institutionId: string
): Promise<InstitutionDetailRecord | null> {
  if (!supabase) {
    return null;
  }
  const { data, error } = await supabase
    .from('institutions')
    .select(INSTITUTION_COLUMNS)
    .eq('id', institutionId)
    .maybeSingle();
  if (error) {
    throw new Error('Failed to load institution record.');
  }
  return (data as InstitutionDetailRecord | null) ?? null;
}

/**
 * Registers a new institution record (restricted server-side to super_admin).
 */
export async function createInstitution(
  payload: InstitutionFormPayload
): Promise<InstitutionDetailRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data, error } = await supabase
    .from('institutions')
    .insert({
      name: payload.name.trim(),
      code: payload.code.trim().toUpperCase(),
      logo_url: payload.logo_url?.trim() || null,
      registration_number: payload.registration_number?.trim() || null,
      institution_type: payload.institution_type,
      province: payload.province,
      district: payload.district.trim(),
      municipality: payload.municipality?.trim() || null,
      ward: payload.ward?.trim() || null,
      address: payload.address?.trim() || null,
      email: payload.email?.trim().toLowerCase() || null,
      phone: payload.phone?.trim() || null,
      website: payload.website?.trim() || null,
      description: payload.description?.trim() || null,
    })
    .select(INSTITUTION_COLUMNS)
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to register institution.');
  }
  return data as InstitutionDetailRecord;
}

/**
 * Updates editable profile and location metadata for an authorized institution.
 */
export async function updateInstitutionProfile(
  institutionId: string,
  payload: Partial<InstitutionFormPayload>
): Promise<InstitutionDetailRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const updateBody: Record<string, string | null | undefined> = {};
  if (payload.name !== undefined) updateBody.name = payload.name.trim();
  if (payload.logo_url !== undefined) updateBody.logo_url = payload.logo_url?.trim() || null;
  if (payload.registration_number !== undefined) {
    updateBody.registration_number = payload.registration_number?.trim() || null;
  }
  if (payload.institution_type !== undefined) updateBody.institution_type = payload.institution_type;
  if (payload.province !== undefined) updateBody.province = payload.province;
  if (payload.district !== undefined) updateBody.district = payload.district.trim();
  if (payload.municipality !== undefined) updateBody.municipality = payload.municipality?.trim() || null;
  if (payload.ward !== undefined) updateBody.ward = payload.ward?.trim() || null;
  if (payload.address !== undefined) updateBody.address = payload.address?.trim() || null;
  if (payload.email !== undefined) updateBody.email = payload.email?.trim().toLowerCase() || null;
  if (payload.phone !== undefined) updateBody.phone = payload.phone?.trim() || null;
  if (payload.website !== undefined) updateBody.website = payload.website?.trim() || null;
  if (payload.description !== undefined) updateBody.description = payload.description?.trim() || null;

  const { data, error } = await supabase
    .from('institutions')
    .update(updateBody)
    .eq('id', institutionId)
    .select(INSTITUTION_COLUMNS)
    .single();

  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to update institution profile.');
  }
  return data as InstitutionDetailRecord;
}

/**
 * Activates or deactivates an institution globally (super_admin enforced by trigger and RLS).
 */
export async function setInstitutionActiveStatus(
  institutionId: string,
  isActive: boolean
): Promise<void> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { error } = await supabase
    .from('institutions')
    .update({ is_active: isActive })
    .eq('id', institutionId);
  if (error) {
    throw toSupabaseActionError(error, 'Failed to update institution status.');
  }
}

/**
 * Loads configuration settings for a given institution.
 */
export async function fetchInstitutionSettings(
  institutionId: string
): Promise<InstitutionSettingsRecord | null> {
  if (!supabase) {
    return null;
  }
  const { data, error } = await supabase
    .from('institution_settings')
    .select('*')
    .eq('institution_id', institutionId)
    .maybeSingle();
  if (error) {
    throw new Error('Failed to load institution settings.');
  }
  return (data as InstitutionSettingsRecord | null) ?? null;
}

/**
 * Saves configuration settings for an authorized institution.
 */
export async function upsertInstitutionSettings(
  settings: InstitutionSettingsRecord
): Promise<InstitutionSettingsRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data, error } = await supabase
    .from('institution_settings')
    .upsert({
      institution_id: settings.institution_id,
      calendar_system: settings.calendar_system,
      default_language: settings.default_language,
      academic_year_start_month: settings.academic_year_start_month,
      grading_scale: settings.grading_scale,
      attendance_mode: settings.attendance_mode,
      timezone: settings.timezone.trim() || 'Asia/Kathmandu',
      allow_self_registration: settings.allow_self_registration,
      notification_email: settings.notification_email?.trim().toLowerCase() || null,
    })
    .select('*')
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to save institution settings.');
  }
  return data as InstitutionSettingsRecord;
}

/**
 * Loads academic sessions belonging to an institution.
 */
export async function fetchAcademicSessions(
  institutionId: string
): Promise<AcademicSessionRecord[]> {
  if (!supabase) {
    return [];
  }
  const { data, error } = await supabase
    .from('academic_sessions')
    .select('id, institution_id, name, calendar_system, start_date, end_date, is_current, status, created_at')
    .eq('institution_id', institutionId)
    .order('start_date', { ascending: false })
    .limit(50);
  if (error) {
    throw new Error('Failed to load academic sessions.');
  }
  return (data ?? []) as AcademicSessionRecord[];
}

/**
 * Creates a new academic session for an institution.
 */
export async function createAcademicSession(input: {
  institution_id: string;
  name: string;
  calendar_system: CalendarSystem;
  start_date: string;
  end_date: string;
  is_current: boolean;
  status: SessionStatus;
}): Promise<AcademicSessionRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data, error } = await supabase
    .from('academic_sessions')
    .insert({
      institution_id: input.institution_id,
      name: input.name.trim(),
      calendar_system: input.calendar_system,
      start_date: input.start_date,
      end_date: input.end_date,
      is_current: input.is_current,
      status: input.status,
    })
    .select('*')
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to create academic session.');
  }
  return data as AcademicSessionRecord;
}

/**
 * Marks a chosen academic session as the current session for its institution.
 */
export async function setCurrentAcademicSession(sessionId: string): Promise<void> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { error } = await supabase
    .from('academic_sessions')
    .update({ is_current: true, status: 'active' })
    .eq('id', sessionId);
  if (error) {
    throw toSupabaseActionError(error, 'Failed to update current session.');
  }
}

/**
 * Loads departments configured for an institution.
 */
export async function fetchDepartments(institutionId: string): Promise<DepartmentRecord[]> {
  if (!supabase) {
    return [];
  }
  const { data, error } = await supabase
    .from('departments')
    .select('id, institution_id, name, code, head_user_id, description, is_active, created_at')
    .eq('institution_id', institutionId)
    .order('name', { ascending: true })
    .limit(100);
  if (error) {
    throw new Error('Failed to load departments.');
  }
  return (data ?? []) as DepartmentRecord[];
}

/**
 * Creates a department under an institution.
 */
export async function createDepartment(input: {
  institution_id: string;
  name: string;
  code: string;
  description: string | null;
}): Promise<DepartmentRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data, error } = await supabase
    .from('departments')
    .insert({
      institution_id: input.institution_id,
      name: input.name.trim(),
      code: input.code.trim().toUpperCase(),
      description: input.description?.trim() || null,
    })
    .select('*')
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to create department.');
  }
  return data as DepartmentRecord;
}

/**
 * Loads academic classes and sections for an institution.
 */
export async function fetchAcademicClasses(institutionId: string): Promise<AcademicClassRecord[]> {
  if (!supabase) {
    return [];
  }
  const { data, error } = await supabase
    .from('academic_classes')
    .select('id, institution_id, session_id, department_id, name, grade_level, section, class_teacher_id, capacity, is_active, created_at')
    .eq('institution_id', institutionId)
    .order('grade_level', { ascending: true })
    .order('section', { ascending: true })
    .limit(200);
  if (error) {
    throw new Error('Failed to load classes.');
  }
  return (data ?? []) as AcademicClassRecord[];
}

/**
 * Creates a class/section definition inside an institution.
 */
export async function createAcademicClass(input: {
  institution_id: string;
  session_id: string | null;
  department_id: string | null;
  name: string;
  grade_level: string;
  section: string;
  capacity: number;
}): Promise<AcademicClassRecord> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data, error } = await supabase
    .from('academic_classes')
    .insert({
      institution_id: input.institution_id,
      session_id: input.session_id || null,
      department_id: input.department_id || null,
      name: input.name.trim(),
      grade_level: input.grade_level.trim(),
      section: input.section.trim() || 'A',
      capacity: input.capacity,
    })
    .select('*')
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to create class.');
  }
  return data as AcademicClassRecord;
}

/**
 * Loads paginated staff and member records belonging to an institution.
 */
export async function fetchInstitutionMembersPage(params: {
  institutionId: string;
  page: number;
  pageSize: number;
}): Promise<PaginatedResult<InstitutionMemberRow>> {
  if (!supabase) {
    return { items: [], totalCount: 0, page: params.page, pageSize: params.pageSize };
  }
  const from = Math.max(0, (params.page - 1) * params.pageSize);
  const to = from + params.pageSize - 1;

  const { data, error, count } = await supabase
    .from('institution_memberships')
    .select(
      'id, user_id, institution_id, role_key, status, class_name, section_name, employee_id, student_id_number, subjects, joined_at, profile:profiles(id, full_name, email, primary_role, account_status)',
      { count: 'exact' }
    )
    .eq('institution_id', params.institutionId)
    .order('joined_at', { ascending: false })
    .range(from, to);

  if (error) {
    throw toSupabaseActionError(error, 'Failed to load institution members.');
  }
  return {
    items: ((data ?? []) as unknown as InstitutionMemberRow[]).map((row) => ({
      ...row,
      subjects: Array.isArray(row.subjects) ? row.subjects : [],
    })),
    totalCount: count ?? 0,
    page: params.page,
    pageSize: params.pageSize,
  };
}

/**
 * Assigns an existing registered user account to an institution with a permitted role.
 */
export async function assignInstitutionMemberByEmail(input: {
  institutionId: string;
  email: string;
  roleKey: AppRole;
}): Promise<void> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { data: userRow, error: userErr } = await supabase
    .from('profiles')
    .select('id')
    .eq('email', input.email.trim().toLowerCase())
    .maybeSingle();
  if (userErr) {
    throw toSupabaseActionError(userErr, 'Failed to look up user account.');
  }
  if (!userRow) {
    throw toSupabaseActionError(
      { code: '23503', message: 'No user account found with that email.' },
      'Could not find a user account with that email.'
    );
  }
  const { data: existing } = await supabase
    .from('institution_memberships')
    .select('id')
    .eq('institution_id', input.institutionId)
    .eq('user_id', userRow.id)
    .maybeSingle();
  if (existing) {
    throw toSupabaseActionError(
      { code: '23505', message: 'Member already exists in this institution.' },
      'This user already belongs to the institution.'
    );
  }
  const { error } = await supabase.from('institution_memberships').insert({
    institution_id: input.institutionId,
    user_id: userRow.id,
    role_key: input.roleKey,
    status: 'active',
  });
  if (error) {
    throw toSupabaseActionError(error, 'Failed to assign member to institution.');
  }
}

/**
 * Updates the active/invited/inactive status of an institution membership record.
 */
export async function updateMembershipStatus(
  membershipId: string,
  status: MembershipStatus
): Promise<void> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { error } = await supabase
    .from('institution_memberships')
    .update({ status })
    .eq('id', membershipId);
  if (error) {
    throw toSupabaseActionError(error, 'Failed to update membership status.');
  }
}

/**
 * Updates the institution-scoped role of an institution membership record (enforced by RLS).
 */
export async function updateInstitutionMemberRole(
  membershipId: string,
  roleKey: AppRole
): Promise<void> {
  if (!supabase) {
    throw new Error('not_configured');
  }
  const { error } = await supabase
    .from('institution_memberships')
    .update({ role_key: roleKey })
    .eq('id', membershipId);
  if (error) {
    throw toSupabaseActionError(error, 'Failed to update institution member role.');
  }
}

/**
 * Non-sensitive public institution directory entry returned by list_public_active_institutions() (migration 0015).
 */
export interface PublicInstitutionSummary {
  id: string;
  name: string;
  code: string;
  institution_type: InstitutionType;
  province: string;
  district: string;
  municipality: string | null;
  logo_url: string | null;
  description: string | null;
  website: string | null;
}

/**
 * Enriched non-sensitive institution directory entry returned by list_public_institution_directory() (migration 0016).
 */
export interface PublicInstitutionDirectoryItem extends PublicInstitutionSummary {
  registration_number: string | null;
  ward: string | null;
  address: string | null;
  email: string | null;
  phone: string | null;
  department_count: number;
  program_count: number;
  published_course_count: number;
  active_student_count: number;
}

/**
 * Detailed non-PII public institution profile returned by get_public_institution_detail(uuid) (migration 0016).
 */
export interface PublicInstitutionDetail {
  institution: {
    id: string;
    name: string;
    code: string;
    registration_number: string | null;
    institution_type: InstitutionType;
    province: string;
    district: string;
    municipality: string | null;
    ward: string | null;
    address: string | null;
    email: string | null;
    phone: string | null;
    website: string | null;
    logo_url: string | null;
    description: string | null;
  };
  departments: Array<{
    id: string;
    name: string;
    code: string;
    description: string | null;
  }>;
  programs: Array<{
    id: string;
    name: string;
    grade_level: string;
    section: string;
    education_level: string;
    capacity: number;
  }>;
  published_courses: Array<{
    id: string;
    title: string;
    code: string;
    description: string | null;
  }>;
  counts: {
    departments: number;
    programs: number;
    courses: number;
    students: number;
  };
}

/**
 * Student-scoped view of their own institution verification / admission application.
 */
export interface OwnAdmissionRequest {
  id: string;
  institution_id: string;
  applicant_name: string;
  guardian_name: string;
  guardian_phone: string;
  previous_school: string | null;
  status: 'submitted' | 'under_review' | 'accepted' | 'rejected' | 'enrolled';
  notes: string | null;
  reviewed_at?: string | null;
  decision_notes?: string | null;
  created_at: string;
  updated_at: string;
}

/**
 * Browses active institutions using the non-sensitive public directory RPC (migration 0015).
 */
export async function fetchPublicActiveInstitutions(): Promise<PublicInstitutionSummary[]> {
  if (!supabase) return [];
  const { data, error } = await supabase.rpc('list_public_active_institutions');
  if (error) {
    throw toSupabaseActionError(error, 'Failed to load institutions directory.');
  }
  return (data ?? []) as PublicInstitutionSummary[];
}

/**
 * Browses enriched active institutions via migration 0016 RPC, falling back strictly to the real
 * migration 0015 directory RPC if 0016 has not been applied yet (no mock data).
 */
export async function fetchPublicInstitutionDirectory(): Promise<PublicInstitutionDirectoryItem[]> {
  if (!supabase) return [];
  const { data, error } = await supabase.rpc('list_public_institution_directory');
  if (!error) {
    return ((data ?? []) as Array<Record<string, unknown>>).map((row) => ({
      id: String(row.id),
      name: String(row.name ?? ''),
      code: String(row.code ?? ''),
      registration_number: (row.registration_number as string | null) ?? null,
      institution_type: row.institution_type as InstitutionType,
      province: String(row.province ?? ''),
      district: String(row.district ?? ''),
      municipality: (row.municipality as string | null) ?? null,
      ward: (row.ward as string | null) ?? null,
      address: (row.address as string | null) ?? null,
      email: (row.email as string | null) ?? null,
      phone: (row.phone as string | null) ?? null,
      website: (row.website as string | null) ?? null,
      logo_url: (row.logo_url as string | null) ?? null,
      description: (row.description as string | null) ?? null,
      department_count: Number(row.department_count ?? 0),
      program_count: Number(row.program_count ?? 0),
      published_course_count: Number(row.published_course_count ?? 0),
      active_student_count: Number(row.active_student_count ?? 0),
    }));
  }
  const code = String((error as { code?: string }).code ?? '').toUpperCase();
  if (code === 'PGRST202' || code === '42883') {
    const basic = await fetchPublicActiveInstitutions();
    return basic.map((item) => ({
      ...item,
      registration_number: null,
      ward: null,
      address: null,
      email: null,
      phone: null,
      department_count: 0,
      program_count: 0,
      published_course_count: 0,
      active_student_count: 0,
    }));
  }
  throw toSupabaseActionError(error, 'Failed to load institutions directory.');
}

/**
 * Fetches detailed non-PII profile information (departments, active classes, published courses)
 * for a single active institution via migration 0016 RPC.
 */
export async function fetchPublicInstitutionDetail(
  institutionId: string
): Promise<PublicInstitutionDetail | null> {
  if (!supabase || !institutionId) return null;
  const { data, error } = await supabase.rpc('get_public_institution_detail', {
    p_institution_id: institutionId,
  });
  if (error) {
    const code = String((error as { code?: string }).code ?? '').toUpperCase();
    if (code === 'PGRST202' || code === '42883') {
      return null;
    }
    throw toSupabaseActionError(error, 'Failed to load institution details.');
  }
  return (data as PublicInstitutionDetail | null) ?? null;
}

/**
 * Fetches the signed-in student's own submitted institution verification / admission requests.
 */
export async function fetchMyAdmissionApplications(
  studentUserId: string
): Promise<OwnAdmissionRequest[]> {
  if (!supabase) return [];
  const fullSelect =
    'id, institution_id, applicant_name, guardian_name, guardian_phone, previous_school, status, notes, reviewed_at, decision_notes, created_at, updated_at';
  const res = await supabase
    .from('admission_applications')
    .select(fullSelect)
    .eq('student_user_id', studentUserId)
    .order('created_at', { ascending: false })
    .limit(20);
  if (!res.error) {
    return (res.data ?? []) as OwnAdmissionRequest[];
  }
  const code = String((res.error as { code?: string }).code ?? '').toUpperCase();
  if (code === '42703' || code === 'PGRST204') {
    const legacy = await supabase
      .from('admission_applications')
      .select(
        'id, institution_id, applicant_name, guardian_name, guardian_phone, previous_school, status, notes, created_at, updated_at'
      )
      .eq('student_user_id', studentUserId)
      .order('created_at', { ascending: false })
      .limit(20);
    if (legacy.error) {
      throw toSupabaseActionError(legacy.error, 'Failed to load verification requests.');
    }
    return (legacy.data ?? []) as OwnAdmissionRequest[];
  }
  throw toSupabaseActionError(res.error, 'Failed to load verification requests.');
}

/**
 * Submits a student's own institution verification / admission request strictly as 'submitted'.
 */
export async function submitOwnInstitutionVerification(input: {
  institution_id: string;
  student_user_id: string;
  applicant_name: string;
  guardian_name: string;
  guardian_phone: string;
  previous_school?: string | null;
  notes?: string | null;
}): Promise<OwnAdmissionRequest> {
  if (!supabase) throw new Error('not_configured');
  const { data, error } = await supabase
    .from('admission_applications')
    .insert({
      institution_id: input.institution_id,
      student_user_id: input.student_user_id,
      applicant_name: input.applicant_name.trim(),
      guardian_name: input.guardian_name.trim(),
      guardian_phone: input.guardian_phone.trim(),
      previous_school: input.previous_school?.trim() || null,
      notes: input.notes?.trim() || null,
      status: 'submitted',
    })
    .select(
      'id, institution_id, applicant_name, guardian_name, guardian_phone, previous_school, status, notes, created_at, updated_at'
    )
    .single();
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to submit verification request.');
  }
  return data as OwnAdmissionRequest;
}

/**
 * Atomically reviews/decides a student institution verification or admission application via
 * migration 0016 RPC, activating the student's institution membership when approved or enrolled.
 */
export async function decideStudentInstitutionRequest(params: {
  applicationId: string;
  decision: 'under_review' | 'accepted' | 'rejected' | 'enrolled';
  decisionNotes?: string | null;
}): Promise<{
  application_id: string;
  institution_id: string;
  previous_status: string;
  status: string;
  membership_activated: boolean;
}> {
  if (!supabase) throw new Error('not_configured');
  const { data, error } = await supabase.rpc('decide_student_institution_request', {
    p_application_id: params.applicationId,
    p_decision: params.decision,
    p_notes: params.decisionNotes?.trim() || null,
  });
  if (error || !data) {
    throw toSupabaseActionError(error, 'Failed to record admission decision.');
  }
  return data as {
    application_id: string;
    institution_id: string;
    previous_status: string;
    status: string;
    membership_activated: boolean;
  };
}

