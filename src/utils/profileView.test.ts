/**
 * Unit tests covering profile read-only/edit form state helpers.
 */
import test from 'node:test';
import assert from 'node:assert/strict';
import type { UserProfile } from '../types';
import { hasProfileFormChanges, profileToFormPayload } from './profileView';

const SAMPLE_PROFILE: UserProfile = {
  id: 'u-1',
  email: 'sita@school.edu.np',
  full_name: 'Sita Sharma',
  phone: '+977 9800000001',
  avatar_url: 'https://example.com/avatar.png',
  address: 'Patan, Lalitpur',
  date_of_birth: '2002-05-14',
  gender: 'female',
  primary_role: 'student',
  account_status: 'active',
  bio: 'Grade 12 Science student.',
  created_at: '2026-01-01T00:00:00Z',
  updated_at: '2026-01-02T00:00:00Z',
};

test('profileToFormPayload maps saved profile fields cleanly', () => {
  const form = profileToFormPayload(SAMPLE_PROFILE, null);
  assert.equal(form.full_name, 'Sita Sharma');
  assert.equal(form.phone, '+977 9800000001');
  assert.equal(form.avatar_url, 'https://example.com/avatar.png');
  assert.equal(form.address, 'Patan, Lalitpur');
  assert.equal(form.date_of_birth, '2002-05-14');
  assert.equal(form.gender, 'female');
  assert.equal(form.bio, 'Grade 12 Science student.');
});

test('hasProfileFormChanges ignores whitespace-only differences and detects actual edits', () => {
  const baseline = profileToFormPayload(SAMPLE_PROFILE, null);
  assert.equal(
    hasProfileFormChanges(baseline, {
      ...baseline,
      phone: ' +977 9800000001 ',
      address: 'Patan, Lalitpur  ',
    }),
    false
  );
  assert.equal(
    hasProfileFormChanges(baseline, {
      ...baseline,
      bio: 'Updated bio note.',
    }),
    true
  );
  assert.equal(
    hasProfileFormChanges(baseline, {
      ...baseline,
      gender: 'prefer_not_to_say',
    }),
    true
  );
});
