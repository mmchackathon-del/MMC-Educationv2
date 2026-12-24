// Module imports and dependencies.
import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react';
import { CheckCircle2, Clock, Pencil, RefreshCw, User as UserIcon } from 'lucide-react';
import {
  AlertBanner,
  Button,
  SectionHeading,
  SelectInput,
  SurfaceCard,
  TextAreaInput,
  TextInput,
} from '../components';
import { StudentInstitutionVerificationCard } from '../features/institutions/StudentInstitutionVerificationCard';
import { useAuth } from '../hooks/useAuth';
import { useLanguage } from '../hooks/useLanguage';
import { useRouter } from '../hooks/useRouter';
import { getAuthTranslations } from '../locales/auth';
import { updateOwnProfile } from '../services/profile';
import type { ProfileUpdatePayload } from '../types';
import { resolveProfileErrorFeedback } from '../utils/authIdentity';
import { validateProfileUpdate } from '../utils/authValidation';
import { hasProfileFormChanges, profileToFormPayload } from '../utils/profileView';
import { getRoleLabel } from '../utils/rbac';

/**
 * Authenticated profile management view displaying verified Supabase Auth identity
 * alongside a read-only personal details summary and toggleable edit form.
 */
export function ProfilePage() {
  // Shared hooks for language, auth.
  const { language } = useLanguage();
  const {
    status,
    profileStatus,
    profileSyncReason,
    profileError,
    user,
    profile,
    identity,
    memberships,
    linkedStudents,
    emailVerified,
    refreshProfile,
    applyUpdatedProfile,
    signOut,
    configured,
  } = useAuth();
  const { hash } = useRouter();
  const authT = getAuthTranslations(language);

  useEffect(() => {
    if (hash === 'institution-selection' && profile && typeof document !== 'undefined') {
      const target = document.getElementById('institution-selection');
      if (target) {
        target.scrollIntoView({ behavior: 'smooth', block: 'start' });
      }
    }
  }, [hash, profile]);

  const savedFormValues = useMemo(
    () => profileToFormPayload(profile, identity),
    [profile, identity]
  );

  // Component state for form & edit disclosure.
  const [form, setForm] = useState<ProfileUpdatePayload>(savedFormValues);
  const [isEditing, setIsEditing] = useState(false);
  const [confirmDiscardOpen, setConfirmDiscardOpen] = useState(false);
  // Component state for errors, saving, syncing, feedback.
  const [errors, setErrors] = useState<Partial<Record<keyof ProfileUpdatePayload, string>>>({});
  const [saving, setSaving] = useState(false);
  const [syncing, setSyncing] = useState(false);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'error'; text: string } | null>(null);
  const syncedUidRef = useRef<string | null>(null);
  const isDirtyRef = useRef(false);

  const hasUnsavedChanges = useMemo(
    () => isEditing && hasProfileFormChanges(savedFormValues, form),
    [isEditing, savedFormValues, form]
  );

  // Synchronize form fields from DB profile (or verified Google identity while loading/missing)
  // without clobbering unsaved user edits during background auth refreshes.
  useEffect(() => {
    if (profile) {
      const uidChanged = syncedUidRef.current !== profile.id;
      if (uidChanged) {
        syncedUidRef.current = profile.id;
        isDirtyRef.current = false;
        setIsEditing(false);
        setConfirmDiscardOpen(false);
        setErrors({});
        setForm(savedFormValues);
        return;
      }
      if (!isDirtyRef.current && !isEditing) {
        setForm(savedFormValues);
      }
      return;
    }

    if (user && !isDirtyRef.current) {
      setForm(savedFormValues);
    }
  }, [profile, user, savedFormValues, isEditing]);

  // Warn before unloading browser tab when unsaved profile edits are open.
  useEffect(() => {
    if (!hasUnsavedChanges || saving) {
      return undefined;
    }
    const handleBeforeUnload = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = '';
    };
    window.addEventListener('beforeunload', handleBeforeUnload);
    return () => {
      window.removeEventListener('beforeunload', handleBeforeUnload);
    };
  }, [hasUnsavedChanges, saving]);

  const updateFormField = <K extends keyof ProfileUpdatePayload>(
    key: K,
    value: ProfileUpdatePayload[K]
  ) => {
    isDirtyRef.current = true;
    setConfirmDiscardOpen(false);
    setForm((prev) => ({ ...prev, [key]: value }));
  };

  const handleStartEditing = () => {
    if (!configured || !profile) {
      return;
    }
    setFeedback(null);
    setErrors({});
    setConfirmDiscardOpen(false);
    isDirtyRef.current = false;
    setForm(savedFormValues);
    setIsEditing(true);
    window.requestAnimationFrame(() => {
      document.getElementById('profile-name')?.focus();
    });
  };

  const closeWithoutSaving = () => {
    isDirtyRef.current = false;
    setForm(savedFormValues);
    setErrors({});
    setConfirmDiscardOpen(false);
    setIsEditing(false);
    window.requestAnimationFrame(() => {
      document.getElementById('profile-edit-button')?.focus();
    });
  };

  const handleCancelClick = () => {
    if (saving) {
      return;
    }
    if (hasUnsavedChanges) {
      setConfirmDiscardOpen(true);
      return;
    }
    closeWithoutSaving();
  };

  const handleSyncOrRetry = async () => {
    setSyncing(true);
    setFeedback(null);
    try {
      await refreshProfile();
    } finally {
      setSyncing(false);
    }
  };

  // Async handler for handle submit.
  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setFeedback(null);
    const nextErrors = validateProfileUpdate(form);
    setErrors(nextErrors);
    if (Object.keys(nextErrors).length > 0 || !profile || !user || user.id !== profile.id) {
      return;
    }

    setSaving(true);
    try {
      const updated = await updateOwnProfile(profile.id, form);
      isDirtyRef.current = false;
      setConfirmDiscardOpen(false);
      setErrors({});
      applyUpdatedProfile(updated);
      setForm(profileToFormPayload(updated, identity));
      setIsEditing(false);
      setFeedback({ tone: 'success', text: authT.profile.savedSuccess });
      window.requestAnimationFrame(() => {
        document.getElementById('profile-edit-button')?.focus();
      });
    } catch {
      setFeedback({ tone: 'error', text: authT.profile.saveError });
    } finally {
      setSaving(false);
    }
  };

  const getFieldError = (field: keyof ProfileUpdatePayload) => {
    const key = errors[field];
    return key ? authT.profile.errors[key as keyof typeof authT.profile.errors] : undefined;
  };

  const displayName =
    identity?.fullName ||
    identity?.email ||
    (configured ? authT.guards.loadingProfile : authT.auth.unconfiguredTitle);
  const displayEmail =
    identity?.email || (configured ? '—' : authT.auth.unconfiguredTitle);
  const displayAvatar = identity?.avatarUrl ?? null;

  const savedGenderLabel = profile?.gender
    ? authT.profile.genderOptions[profile.gender]
    : authT.profile.genderOptions.unspecified;

  return (
    <div className="space-y-8">
      <SectionHeading as="h1" title={authT.profile.title} subtitle={authT.profile.subtitle} />

      {configured && status === 'authenticated' && profileStatus === 'loading' && !profile ? (
        <AlertBanner tone="info" title={authT.guards.loadingProfile}>
          <p>{displayEmail !== '—' ? displayEmail : displayName}</p>
        </AlertBanner>
      ) : null}

      {configured && status === 'authenticated' && !profile && (profileStatus === 'missing' || profileStatus === 'error')
        ? (() => {
            const diag = resolveProfileErrorFeedback(
              profileError ?? {
                kind:
                  profileStatus === 'missing'
                    ? profileSyncReason === 'missing_rpc'
                      ? 'missing_rpc'
                      : 'profile_not_found'
                    : profileSyncReason === 'permission_denied'
                      ? 'permission_denied'
                      : 'unknown',
              },
              authT
            );
            return (
              <AlertBanner tone={diag.tone} title={diag.title}>
                <div className="space-y-3">
                  <p>{diag.body}</p>
                  {diag.hint ? <p className="text-xs opacity-90">{diag.hint}</p> : null}
                  {diag.refCode ? <p className="font-mono text-xs opacity-80">{diag.refCode}</p> : null}
                  <div className="flex flex-wrap gap-2">
                    {!diag.requiresReauth ? (
                      <Button
                        type="button"
                        size="sm"
                        disabled={syncing}
                        onClick={() => void handleSyncOrRetry()}
                      >
                        <RefreshCw className="mr-1.5 h-4 w-4" aria-hidden="true" />
                        {profileStatus === 'missing'
                          ? authT.guards.syncProfileButton
                          : authT.guards.retryButton}
                      </Button>
                    ) : null}
                    {diag.requiresReauth ? (
                      <Button type="button" size="sm" onClick={() => void signOut()}>
                        {authT.guards.signOutButton}
                      </Button>
                    ) : null}
                  </div>
                </div>
              </AlertBanner>
            );
          })()
        : null}

      {/* Read-only authorization summary protecting privileged fields */}
      <SurfaceCard className="space-y-5">
        <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between border-b border-[var(--color-border)] pb-5">
          <div className="flex items-center gap-4 min-w-0">
            <div className="flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-full border border-[var(--color-border)] bg-[var(--color-surface-muted)]">
              {displayAvatar ? (
                <img
                  src={displayAvatar}
                  alt={displayName}
                  referrerPolicy="no-referrer"
                  className="h-full w-full object-cover"
                />
              ) : (
                <UserIcon className="h-6 w-6 text-[var(--color-text-muted)]" aria-hidden="true" />
              )}
            </div>
            <div className="min-w-0">
              <h2 className="text-lg font-bold text-[var(--color-text)] truncate">
                {displayName}
              </h2>
              <p className="text-sm text-[var(--color-text-muted)] truncate">
                {displayEmail}
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2 text-xs font-semibold">
            {emailVerified ? (
              <span className="inline-flex items-center gap-1.5 text-[var(--color-success)]">
                <CheckCircle2 className="h-4 w-4" aria-hidden="true" />
                {authT.profile.verifiedYes}
              </span>
            ) : (
              <span className="inline-flex items-center gap-1.5 text-[var(--color-warning)]">
                <Clock className="h-4 w-4" aria-hidden="true" />
                {authT.profile.verifiedNo}
              </span>
            )}
          </div>
        </div>

        <dl className="grid grid-cols-1 gap-4 sm:grid-cols-3 text-sm">
          <div>
            <dt className="text-xs text-[var(--color-text-muted)]">{authT.profile.roleLabel}</dt>
            <dd className="font-semibold text-[var(--color-text)] mt-0.5">
              {profile ? getRoleLabel(profile.primary_role, language) : '—'}
            </dd>
          </div>
          <div>
            <dt className="text-xs text-[var(--color-text-muted)]">{authT.profile.statusLabel}</dt>
            <dd className="font-semibold text-[var(--color-text)] mt-0.5">
              {profile ? authT.statusLabels[profile.account_status] ?? profile.account_status : '—'}
            </dd>
          </div>
          <div>
            <dt className="text-xs text-[var(--color-text-muted)]">{authT.profile.emailLabel}</dt>
            <dd className="font-medium text-[var(--color-text)] mt-0.5 truncate">
              {displayEmail}
            </dd>
          </div>
        </dl>
        <p className="text-xs text-[var(--color-text-muted)]">{authT.profile.immutableHint}</p>
      </SurfaceCard>

      {profile && profile.account_status === 'pending' ? (
        <AlertBanner tone="warning" title={authT.profile.verificationPendingTitle}>
          <p>{authT.profile.verificationPendingBody}</p>
        </AlertBanner>
      ) : null}

      {memberships.some((m) => m.status === 'invited') ? (
        <AlertBanner tone="info">{authT.profile.membershipInvitedNotice}</AlertBanner>
      ) : null}

      {memberships.length > 0 && memberships.every((m) => m.status === 'inactive') ? (
        <AlertBanner tone="warning">{authT.profile.membershipInactiveNotice}</AlertBanner>
      ) : null}

      {/* Personal information: clean read-only view by default with Edit Profile toggle */}
      <SurfaceCard className="space-y-5">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-[var(--color-border)] pb-4">
          <div className="flex flex-wrap items-center gap-2 min-w-0">
            <h2 className="text-lg font-bold text-[var(--color-text)]">
              {authT.profile.editableSectionTitle}
            </h2>
            {hasUnsavedChanges ? (
              <span className="text-xs font-medium text-[var(--color-warning)]">
                · {authT.profile.unsavedBadge}
              </span>
            ) : null}
          </div>

          {!isEditing && profile ? (
            <Button
              id="profile-edit-button"
              type="button"
              variant="outline"
              size="sm"
              disabled={!configured || !profile}
              onClick={handleStartEditing}
              aria-expanded={false}
              aria-controls="profile-personal-form"
            >
              <Pencil className="h-4 w-4 shrink-0" aria-hidden="true" />
              <span>{authT.profile.editButton}</span>
            </Button>
          ) : null}
        </div>

        {feedback ? (
          <AlertBanner tone={feedback.tone}>{feedback.text}</AlertBanner>
        ) : null}

        {isEditing ? (
          <form
            id="profile-personal-form"
            onSubmit={handleSubmit}
            noValidate
            className="space-y-4"
          >
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <TextInput
                id="profile-name"
                label={authT.profile.fullNameLabel}
                value={form.full_name}
                onChange={(e) => updateFormField('full_name', e.target.value)}
                error={getFieldError('full_name')}
                disabled={!configured || !profile || saving}
                required
              />
              <TextInput
                id="profile-phone"
                type="tel"
                label={authT.profile.phoneLabel}
                value={form.phone ?? ''}
                onChange={(e) => updateFormField('phone', e.target.value)}
                error={getFieldError('phone')}
                disabled={!configured || !profile || saving}
              />
            </div>

            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <TextInput
                id="profile-dob"
                type="date"
                label={authT.profile.dobLabel}
                value={form.date_of_birth ?? ''}
                onChange={(e) => updateFormField('date_of_birth', e.target.value)}
                error={getFieldError('date_of_birth')}
                disabled={!configured || !profile || saving}
              />
              <SelectInput
                id="profile-gender"
                label={authT.profile.genderLabel}
                value={form.gender ?? ''}
                onChange={(e) =>
                  updateFormField(
                    'gender',
                    (e.target.value || null) as ProfileUpdatePayload['gender']
                  )
                }
                disabled={!configured || !profile || saving}
                options={[
                  { value: '', label: authT.profile.genderOptions.unspecified },
                  { value: 'female', label: authT.profile.genderOptions.female },
                  { value: 'male', label: authT.profile.genderOptions.male },
                  { value: 'other', label: authT.profile.genderOptions.other },
                  { value: 'prefer_not_to_say', label: authT.profile.genderOptions.prefer_not_to_say },
                ]}
              />
            </div>

            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <TextInput
                id="profile-address"
                label={authT.profile.addressLabel}
                value={form.address ?? ''}
                onChange={(e) => updateFormField('address', e.target.value)}
                disabled={!configured || !profile || saving}
              />
              <TextInput
                id="profile-avatar"
                type="url"
                label={authT.profile.avatarUrlLabel}
                helperText={authT.profile.avatarHelper}
                value={form.avatar_url ?? ''}
                onChange={(e) => updateFormField('avatar_url', e.target.value)}
                error={getFieldError('avatar_url')}
                disabled={!configured || !profile || saving}
              />
            </div>

            <TextAreaInput
              id="profile-bio"
              label={authT.profile.bioLabel}
              value={form.bio ?? ''}
              onChange={(e) => updateFormField('bio', e.target.value)}
              error={getFieldError('bio')}
              disabled={!configured || !profile || saving}
              rows={3}
            />

            {confirmDiscardOpen ? (
              <AlertBanner tone="warning" title={authT.profile.unsavedTitle}>
                <div className="space-y-3">
                  <p>{authT.profile.unsavedBody}</p>
                  <div className="flex flex-wrap gap-2">
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      onClick={() => setConfirmDiscardOpen(false)}
                    >
                      {authT.profile.keepEditingButton}
                    </Button>
                    <Button
                      type="button"
                      variant="primary"
                      size="sm"
                      onClick={closeWithoutSaving}
                    >
                      {authT.profile.discardChangesButton}
                    </Button>
                  </div>
                </div>
              </AlertBanner>
            ) : null}

            <div className="flex flex-wrap items-center gap-3 pt-2">
              <Button type="submit" disabled={!configured || !profile || saving}>
                {saving ? authT.profile.saving : authT.profile.saveButton}
              </Button>
              <Button
                type="button"
                variant="outline"
                disabled={saving}
                onClick={handleCancelClick}
              >
                {authT.profile.cancelButton}
              </Button>
            </div>
          </form>
        ) : (
          <dl className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 text-sm">
            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.fullNameLabel}
              </dt>
              <dd className="mt-0.5 font-semibold text-[var(--color-text)] break-words">
                {profile?.full_name?.trim() || displayName}
              </dd>
            </div>

            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.phoneLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)] break-words">
                {profile?.phone?.trim() || authT.profile.notProvided}
              </dd>
            </div>

            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.dobLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)]">
                {profile?.date_of_birth?.trim() || authT.profile.notProvided}
              </dd>
            </div>

            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.genderLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)]">
                {savedGenderLabel}
              </dd>
            </div>

            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.addressLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)] break-words">
                {profile?.address?.trim() || authT.profile.notProvided}
              </dd>
            </div>

            <div className="min-w-0">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.avatarUrlLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)] break-all">
                {profile?.avatar_url?.trim() || displayAvatar || authT.profile.notProvided}
              </dd>
            </div>

            <div className="min-w-0 sm:col-span-2 lg:col-span-3">
              <dt className="text-xs text-[var(--color-text-muted)]">
                {authT.profile.bioLabel}
              </dt>
              <dd className="mt-0.5 font-medium text-[var(--color-text)] whitespace-pre-line break-words">
                {profile?.bio?.trim() || authT.profile.notProvided}
              </dd>
            </div>
          </dl>
        )}
      </SurfaceCard>

      {/* Institution membership details adapting to Student / Teacher / Admin attributes */}
      <SurfaceCard className="space-y-4">
        <h2 className="text-lg font-bold text-[var(--color-text)]">
          {authT.profile.membershipsTitle}
        </h2>

        {memberships.length === 0 ? (
          <p className="text-sm text-[var(--color-text-secondary)]">
            {authT.profile.membershipsEmpty}
          </p>
        ) : (
          <div className="divide-y divide-[var(--color-border)]">
            {memberships.map((m) => (
              <div key={m.id} className="py-4 space-y-2 text-sm">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <p className="font-semibold text-[var(--color-text)]">
                    {m.institution?.name ?? m.institution_id}
                  </p>
                  <p className="text-xs text-[var(--color-text-muted)]">
                    {getRoleLabel(m.role_key, language)} ·{' '}
                    {authT.statusLabels[m.status] ?? m.status}
                  </p>
                </div>
                <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3 text-xs text-[var(--color-text-secondary)]">
                  {m.student_id_number ? (
                    <p>
                      {authT.profile.studentIdLabel}: {m.student_id_number}
                    </p>
                  ) : null}
                  {m.class_name ? (
                    <p>
                      {authT.profile.classSectionLabel}: {m.class_name}
                      {m.section_name ? ` - ${m.section_name}` : ''}
                    </p>
                  ) : null}
                  {m.employee_id ? (
                    <p>
                      {authT.profile.employeeIdLabel}: {m.employee_id}
                    </p>
                  ) : null}
                  {m.qualifications ? (
                    <p>
                      {authT.profile.qualificationsLabel}: {m.qualifications}
                    </p>
                  ) : null}
                  {Array.isArray(m.subjects) && m.subjects.length > 0 ? (
                    <p>
                      {authT.profile.subjectsLabel}: {m.subjects.join(', ')}
                    </p>
                  ) : null}
                  {m.employment_info ? (
                    <p>
                      {authT.profile.employmentLabel}: {m.employment_info}
                    </p>
                  ) : null}
                </div>
              </div>
            ))}
          </div>
        )}
      </SurfaceCard>

      {/* Self-service institution browse & verification request for students */}
      {profile && profile.primary_role === 'student' && user?.id ? (
        <StudentInstitutionVerificationCard
          configured={configured}
          userId={user.id}
          defaultFullName={profile.full_name || displayName}
          defaultPhone={profile.phone ?? ''}
        />
      ) : null}

      {/* Parent-specific verified student links */}
      {profile?.primary_role === 'parent' || linkedStudents.length > 0 ? (
        <SurfaceCard className="space-y-4">
          <h2 className="text-lg font-bold text-[var(--color-text)]">
            {authT.profile.linkedStudentsTitle}
          </h2>
          {linkedStudents.length === 0 ? (
            <p className="text-sm text-[var(--color-text-secondary)]">
              {authT.profile.linkedStudentsEmpty}
            </p>
          ) : (
            <ul className="divide-y divide-[var(--color-border)] text-sm">
              {linkedStudents.map((link) => (
                <li key={link.id} className="py-3 flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <p className="font-semibold text-[var(--color-text)]">
                      {link.student?.full_name ?? link.student_user_id}
                    </p>
                    <p className="text-xs text-[var(--color-text-muted)]">
                      {link.student?.email}
                    </p>
                  </div>
                  <p className="text-xs font-medium text-[var(--color-text-secondary)]">
                    {authT.profile.relationshipLabel}: {link.relationship}
                  </p>
                </li>
              ))}
            </ul>
          )}
        </SurfaceCard>
      ) : null}
    </div>
  );
}

// Default export for direct or lazy route imports.
export default ProfilePage;
