// Module imports and dependencies.
import type { ProfileUpdatePayload, UserProfile } from '../types';
import type { DisplayIdentity } from './authIdentity';

/**
 * Builds an editable ProfileUpdatePayload strictly from the user's saved profile
 * (with verified auth metadata fallbacks only when DB fields are empty).
 */
export function profileToFormPayload(
  profile: UserProfile | null | undefined,
  identity: DisplayIdentity | null | undefined
): ProfileUpdatePayload {
  if (profile) {
    return {
      full_name: profile.full_name || identity?.fullName || '',
      phone: profile.phone ?? '',
      avatar_url: profile.avatar_url ?? identity?.avatarUrl ?? '',
      address: profile.address ?? '',
      date_of_birth: profile.date_of_birth ?? '',
      gender: profile.gender ?? null,
      bio: profile.bio ?? '',
    };
  }
  return {
    full_name: identity?.fullName || '',
    phone: '',
    avatar_url: identity?.avatarUrl ?? '',
    address: '',
    date_of_birth: '',
    gender: null,
    bio: '',
  };
}

/**
 * Normalizes nullable string fields consistently for dirty-state comparison.
 */
function normText(value: string | null | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

/**
 * Returns true when the draft form differs from the saved baseline values.
 * Used to avoid discarding unsaved user edits silently.
 */
export function hasProfileFormChanges(
  baseline: ProfileUpdatePayload,
  draft: ProfileUpdatePayload
): boolean {
  return (
    normText(baseline.full_name) !== normText(draft.full_name) ||
    normText(baseline.phone) !== normText(draft.phone) ||
    normText(baseline.avatar_url) !== normText(draft.avatar_url) ||
    normText(baseline.address) !== normText(draft.address) ||
    normText(baseline.date_of_birth) !== normText(draft.date_of_birth) ||
    (baseline.gender ?? null) !== (draft.gender ?? null) ||
    normText(baseline.bio) !== normText(draft.bio)
  );
}
