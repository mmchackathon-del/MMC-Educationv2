// Module imports and dependencies.
import type {
  AccountStatus,
  AdmissionStatus,
  AppRole,
  MembershipStatus,
} from '../types';
import type { Language } from '../types/i18n';
import { canAssignRole } from './rbac';

/**
 * High-impact admin actions requiring explicit confirmation before execution.
 */
export function requiresStatusConfirmation(nextStatus: AccountStatus): boolean {
  return nextStatus === 'suspended' || nextStatus === 'disabled';
}

/**
 * Returns true when assigning a privileged administrative role requires confirmation.
 */
export function requiresRoleElevationConfirmation(nextRole: AppRole): boolean {
  return nextRole === 'super_admin' || nextRole === 'institution_admin' || nextRole === 'principal';
}

/**
 * Only Super Administrators may mutate global profiles.primary_role per PostgreSQL trigger.
 */
export function canEditGlobalProfileRole(actorRole: AppRole): boolean {
  return actorRole === 'super_admin';
}

/**
 * Institution admins and principals can manage strictly lower non-super_admin roles on institution_memberships.
 */
export function canEditInstitutionMembershipRole(
  actorRole: AppRole,
  targetMembershipRole: AppRole
): boolean {
  if (actorRole === 'super_admin') {
    return true;
  }
  if (targetMembershipRole === 'super_admin') {
    return false;
  }
  return canAssignRole(actorRole, targetMembershipRole);
}

/**
 * Prevents redundant or conflicting account status transitions.
 */
export function isDuplicateAccountStatus(
  currentStatus: AccountStatus,
  nextStatus: AccountStatus
): boolean {
  return currentStatus === nextStatus;
}

/**
 * Prevents redundant or conflicting institution membership status transitions.
 */
export function isDuplicateMembershipStatus(
  currentStatus: MembershipStatus,
  nextStatus: MembershipStatus
): boolean {
  return currentStatus === nextStatus;
}

/**
 * Validates allowed admission review transitions so finalized decisions cannot be silently overwritten.
 */
export function canTransitionAdmissionStatus(
  currentStatus: AdmissionStatus,
  nextStatus: AdmissionStatus
): boolean {
  if (currentStatus === nextStatus) {
    return false;
  }
  if (currentStatus === 'enrolled' || currentStatus === 'rejected') {
    return false;
  }
  if (currentStatus === 'accepted') {
    return nextStatus === 'enrolled';
  }
  return true;
}

/**
 * Returns localized, non-sensitive error messages for Supabase/PostgREST failures in admin & workspace actions.
 */
export function sanitizeSupabaseActionError(error: unknown, language: Language = 'en'): string {
  const err = (error ?? {}) as { code?: unknown; message?: unknown; details?: unknown };
  const code = typeof err.code === 'string' ? err.code.trim().toUpperCase() : '';
  const msg = [err.message, err.details]
    .filter((v): v is string => typeof v === 'string' && v.length > 0)
    .join(' ')
    .toLowerCase();

  if (code === '42703' || msg.includes('does not exist') || code === 'PGRST202' || code === 'PGRST204') {
    return language === 'ne'
      ? 'डेटाबेस माइग्रेसन अद्यावधिक छैन। कृपया सुपाबेस एसक्यूएल एडिटरमा नवीनतम माइग्रेसनहरू (0013–0016) लागू गर्नुहोस्।'
      : 'Database schema or RPC update is required. Please apply migrations 0013–0016 in Supabase SQL Editor.';
  }

  if (
    code === '42501' ||
    msg.includes('permission denied') ||
    msg.includes('row-level security') ||
    msg.includes('only a super administrator') ||
    msg.includes('not authorized') ||
    msg.includes('forbidden')
  ) {
    return language === 'ne'
      ? 'यो कार्य गर्न तपाईंसँग आवश्यक अनुमति छैन वा तपाईंको खाता सक्रिय छैन।'
      : 'You do not have permission to perform this action, or your account is not yet active.';
  }

  if (code === '23505' || msg.includes('duplicate key') || msg.includes('already exists')) {
    return language === 'ne'
      ? 'यो अभिलेख पहिले नै अवस्थित छ (दोहोरिएको मान अनुमति छैन)।'
      : 'This record already exists. Duplicate entries are not allowed.';
  }

  if (code === '23503' || msg.includes('not found') || msg.includes('no user account')) {
    return language === 'ne'
      ? 'सन्दर्भित प्रयोगकर्ता वा अभिलेख फेला परेन।'
      : 'The referenced user account or record could not be found.';
  }

  if (code === '23514' || code === '22P02' || msg.includes('check constraint')) {
    return language === 'ne'
      ? 'प्रविष्ट गरिएको डेटा मान्य ढाँचामा छैन।'
      : 'Submitted values did not pass validation checks.';
  }

  if (msg.includes('conflicting') || msg.includes('already decided')) {
    return language === 'ne'
      ? 'यो निर्णय पहिले नै भइसकेको छ वा द्वन्द्व उत्पन्न भयो। पृष्ठ ताजा पारेर जाँच गर्नुहोस्।'
      : 'This record has already been decided or updated elsewhere. Refresh to view the latest state.';
  }

  return language === 'ne'
    ? 'कार्य सम्पन्न गर्न सकिएन। कृपया पुनः प्रयास गर्नुहोस्।'
    : 'Unable to complete action right now. Please try again.';
}

/**
 * Wraps a Supabase/PostgREST error in a standard Error instance while preserving
 * non-sensitive metadata (`code`, `details`) for localized UI error mapping.
 */
export function toSupabaseActionError(error: unknown, fallbackMessage: string): Error {
  const err = (error ?? {}) as { code?: unknown; message?: unknown; details?: unknown };
  const message =
    typeof err.message === 'string' && err.message.trim().length > 0
      ? err.message
      : fallbackMessage;
  const wrapped = new Error(message) as Error & { code?: string; details?: string };
  if (typeof err.code === 'string') {
    wrapped.code = err.code;
  }
  if (typeof err.details === 'string') {
    wrapped.details = err.details;
  }
  return wrapped;
}
