/**
 * Unit tests for admin control guards, verification status transitions, and safe error mapping.
 */
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  canEditGlobalProfileRole,
  canEditInstitutionMembershipRole,
  canTransitionAdmissionStatus,
  isDuplicateAccountStatus,
  isDuplicateMembershipStatus,
  requiresRoleElevationConfirmation,
  requiresStatusConfirmation,
  sanitizeSupabaseActionError,
} from './adminControls';

test('enforces confirmation gates and global vs institution role scopes', () => {
  assert.equal(requiresStatusConfirmation('suspended'), true);
  assert.equal(requiresStatusConfirmation('disabled'), true);
  assert.equal(requiresStatusConfirmation('active'), false);

  assert.equal(requiresRoleElevationConfirmation('super_admin'), true);
  assert.equal(requiresRoleElevationConfirmation('institution_admin'), true);
  assert.equal(requiresRoleElevationConfirmation('principal'), true);
  assert.equal(requiresRoleElevationConfirmation('teacher'), false);

  assert.equal(canEditGlobalProfileRole('super_admin'), true);
  assert.equal(canEditGlobalProfileRole('institution_admin'), false);
  assert.equal(canEditGlobalProfileRole('principal'), false);

  assert.equal(canEditInstitutionMembershipRole('institution_admin', 'teacher'), true);
  assert.equal(canEditInstitutionMembershipRole('institution_admin', 'institution_admin'), false);
  assert.equal(canEditInstitutionMembershipRole('institution_admin', 'super_admin'), false);
  assert.equal(canEditInstitutionMembershipRole('principal', 'student'), true);
  assert.equal(canEditInstitutionMembershipRole('principal', 'institution_admin'), false);
  assert.equal(canEditInstitutionMembershipRole('principal', 'principal'), false);
  assert.equal(canEditInstitutionMembershipRole('teacher', 'student'), false);
});

test('prevents duplicate status updates and conflicting finalized admission decisions', () => {
  assert.equal(isDuplicateAccountStatus('active', 'active'), true);
  assert.equal(isDuplicateAccountStatus('pending', 'active'), false);

  assert.equal(isDuplicateMembershipStatus('invited', 'invited'), true);
  assert.equal(isDuplicateMembershipStatus('invited', 'active'), false);

  assert.equal(canTransitionAdmissionStatus('submitted', 'under_review'), true);
  assert.equal(canTransitionAdmissionStatus('under_review', 'accepted'), true);
  assert.equal(canTransitionAdmissionStatus('under_review', 'rejected'), true);
  assert.equal(canTransitionAdmissionStatus('accepted', 'enrolled'), true);
  assert.equal(canTransitionAdmissionStatus('accepted', 'rejected'), false);
  assert.equal(canTransitionAdmissionStatus('rejected', 'accepted'), false);
  assert.equal(canTransitionAdmissionStatus('enrolled', 'rejected'), false);
  assert.equal(canTransitionAdmissionStatus('submitted', 'submitted'), false);
});

test('sanitizes PostgreSQL and PostgREST errors without leaking SQL internals', () => {
  const triggerErr = sanitizeSupabaseActionError(
    { code: '42703', message: 'column im.created_at does not exist' },
    'en'
  );
  assert.match(triggerErr, /migrations? 0013/i);
  assert.doesNotMatch(triggerErr, /im\.created_at/i);

  const rlsErr = sanitizeSupabaseActionError(
    { code: '42501', message: 'new row violates row-level security policy' },
    'en'
  );
  assert.match(rlsErr, /permission/i);
  assert.doesNotMatch(rlsErr, /row-level security/i);

  const conflictErr = sanitizeSupabaseActionError(
    { message: 'Conflicting update: already decided' },
    'ne'
  );
  assert.ok(conflictErr.length > 0);
});
