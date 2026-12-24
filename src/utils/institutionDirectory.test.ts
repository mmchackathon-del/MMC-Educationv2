/**
 * Unit tests for institution directory filtering, safe URL validation,
 * student verification eligibility rules, and localized status guidance.
 */
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  evaluateInstitutionRequestEligibility,
  extractUniqueInstitutionTypes,
  extractUniqueProvinces,
  filterInstitutionDirectory,
  getVerificationStatusGuidance,
  isSafeHttpsUrl,
  type FilterableInstitution,
} from './institutionDirectory';

const SAMPLE_INSTITUTIONS: FilterableInstitution[] = [
  {
    id: 'inst-1',
    name: 'Sagarmatha Valley Model School (Demo)',
    code: 'DEMO-SVMS-01',
    province: 'Bagmati',
    district: 'Kathmandu',
    municipality: 'Kathmandu Metropolitan City',
    institution_type: 'school',
    description: 'Secondary school offering NEB science and management programs.',
  },
  {
    id: 'inst-2',
    name: 'Annapurna Technical College (Demo)',
    code: 'DEMO-ATC-02',
    province: 'Gandaki',
    district: 'Kaski',
    municipality: 'Pokhara Metropolitan City',
    institution_type: 'college',
    description: 'Diploma programs in information technology and electronics.',
  },
  {
    id: 'inst-3',
    name: 'Birat Management Institute (Demo)',
    code: 'DEMO-BMI-03',
    province: 'Koshi',
    district: 'Morang',
    municipality: null,
    institution_type: 'technical',
    description: null,
  },
];

test('filters institution directory by search query, province, and type', () => {
  assert.equal(filterInstitutionDirectory(SAMPLE_INSTITUTIONS, {}).length, 3);
  assert.deepEqual(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, { search: 'pokhara' }).map((i) => i.code),
    ['DEMO-ATC-02']
  );
  assert.deepEqual(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, { search: 'DEMO-SVMS' }).map((i) => i.code),
    ['DEMO-SVMS-01']
  );
  assert.deepEqual(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, { province: 'gandaki' }).map((i) => i.code),
    ['DEMO-ATC-02']
  );
  assert.deepEqual(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, { institutionType: 'technical' }).map(
      (i) => i.code
    ),
    ['DEMO-BMI-03']
  );
  assert.deepEqual(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, {
      search: 'electronics',
      province: 'Gandaki',
      institutionType: 'college',
    }).map((i) => i.code),
    ['DEMO-ATC-02']
  );
  assert.equal(
    filterInstitutionDirectory(SAMPLE_INSTITUTIONS, { search: 'nonexistent' }).length,
    0
  );
});

test('validates external URLs strictly to https protocol', () => {
  assert.equal(isSafeHttpsUrl('https://example.invalid/logo.png'), true);
  assert.equal(isSafeHttpsUrl('  https://sikshanepal.edu.np  '), true);
  assert.equal(isSafeHttpsUrl('http://example.invalid/logo.png'), false);
  assert.equal(isSafeHttpsUrl('javascript:alert(1)'), false);
  assert.equal(isSafeHttpsUrl('data:image/svg+xml,<svg/>'), false);
  assert.equal(isSafeHttpsUrl('not-a-url'), false);
  assert.equal(isSafeHttpsUrl(''), false);
  assert.equal(isSafeHttpsUrl(null), false);
  assert.equal(isSafeHttpsUrl(undefined), false);
});

test('evaluates student verification request eligibility accurately', () => {
  assert.deepEqual(evaluateInstitutionRequestEligibility('inst-2', [], []), {
    allowed: true,
    reason: 'ok',
  });

  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-1',
      [{ institution_id: 'inst-1', role_key: 'student', status: 'active' }],
      []
    ),
    { allowed: false, reason: 'already_active_member' }
  );

  // Non-student memberships (e.g. teacher) do not block a student check as already_active_member
  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-1',
      [{ institution_id: 'inst-1', role_key: 'teacher', status: 'active' }],
      []
    ),
    { allowed: true, reason: 'ok' }
  );

  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-2',
      [{ institution_id: 'inst-2', role_key: 'student', status: 'inactive' }],
      []
    ),
    { allowed: false, reason: 'inactive_membership' }
  );

  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-2',
      [],
      [{ institution_id: 'inst-2', status: 'submitted' }]
    ),
    { allowed: false, reason: 'pending_request_exists' }
  );

  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-2',
      [],
      [{ institution_id: 'inst-2', status: 'under_review' }]
    ),
    { allowed: false, reason: 'pending_request_exists' }
  );

  // Rejected prior request permits re-submission with corrected details
  assert.deepEqual(
    evaluateInstitutionRequestEligibility(
      'inst-2',
      [],
      [{ institution_id: 'inst-2', status: 'rejected' }]
    ),
    { allowed: true, reason: 'ok' }
  );
});

test('returns localized verification status guidance for all admission statuses', () => {
  const statuses = ['submitted', 'under_review', 'accepted', 'enrolled', 'rejected'] as const;
  for (const status of statuses) {
    const en = getVerificationStatusGuidance(status, 'en');
    const ne = getVerificationStatusGuidance(status, 'ne');
    assert.ok(en.label.length > 0);
    assert.ok(en.guidance.length > 0);
    assert.ok(ne.label.length > 0);
    assert.ok(ne.guidance.length > 0);
    assert.equal(en.tone, ne.tone);
  }
  assert.equal(getVerificationStatusGuidance('accepted', 'en').tone, 'success');
  assert.equal(getVerificationStatusGuidance('rejected', 'en').tone, 'error');
  assert.equal(getVerificationStatusGuidance('under_review', 'en').tone, 'warning');
});

test('extracts unique sorted provinces and institution types', () => {
  assert.deepEqual(extractUniqueProvinces(SAMPLE_INSTITUTIONS), ['Bagmati', 'Gandaki', 'Koshi']);
  assert.deepEqual(extractUniqueInstitutionTypes(SAMPLE_INSTITUTIONS), [
    'college',
    'school',
    'technical',
  ]);
});
