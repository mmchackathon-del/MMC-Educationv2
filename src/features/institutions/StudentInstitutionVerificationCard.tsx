// Module imports and dependencies.
import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import {
  ArrowLeft,
  BookOpen,
  Building2,
  CheckCircle2,
  Clock,
  ExternalLink,
  GraduationCap,
  Layers,
  Mail,
  MapPin,
  Phone,
  Search,
  ShieldCheck,
  Users,
  XCircle,
} from 'lucide-react';
import {
  AlertBanner,
  Button,
  SurfaceCard,
  TextAreaInput,
  TextInput,
} from '../../components';
import { getInstitutionTypeLabel, getProvinceLabel } from '../../config/nepal';
import { useAuth } from '../../hooks/useAuth';
import { useActiveInstitution } from '../../hooks/useActiveInstitution';
import { useLanguage } from '../../hooks/useLanguage';
import {
  fetchMyAdmissionApplications,
  fetchPublicInstitutionDetail,
  fetchPublicInstitutionDirectory,
  submitOwnInstitutionVerification,
  type OwnAdmissionRequest,
  type PublicInstitutionDetail,
  type PublicInstitutionDirectoryItem,
} from '../../services/institution';
import { sanitizeSupabaseActionError } from '../../utils/adminControls';
import {
  evaluateInstitutionRequestEligibility,
  extractUniqueInstitutionTypes,
  extractUniqueProvinces,
  filterInstitutionDirectory,
  getVerificationStatusGuidance,
  isSafeHttpsUrl,
} from '../../utils/institutionDirectory';

/**
 * Props contract for StudentInstitutionVerificationCard.
 */
interface StudentInstitutionVerificationCardProps {
  configured: boolean;
  userId: string;
  defaultFullName: string;
  defaultPhone: string;
}

type ViewStep = 'directory' | 'detail' | 'form' | 'confirm';

const STATUS_BADGE_CLASSES = {
  info: 'border-[var(--color-info-border)] bg-[var(--color-info-bg)] text-[var(--color-info)]',
  success: 'border-[var(--color-success-border)] bg-[var(--color-success-bg)] text-[var(--color-success)]',
  warning: 'border-[var(--color-warning-border)] bg-[var(--color-warning-bg)] text-[var(--color-warning)]',
  error: 'border-[var(--color-error-border)] bg-[var(--color-error-bg)] text-[var(--color-error)]',
} as const;

/**
 * Complete self-service student institution selection experience:
 * browse/search/filter active institutions, inspect detailed institution profiles
 * (departments, programs, courses), confirm and submit verification requests to
 * Supabase, and track active memberships and review decision history.
 */
export function StudentInstitutionVerificationCard({
  configured,
  userId,
  defaultFullName,
  defaultPhone,
}: StudentInstitutionVerificationCardProps) {
  const { language } = useLanguage();
  const isNe = language === 'ne';
  const { memberships, refreshProfile } = useAuth();
  const { refreshInstitutions } = useActiveInstitution();

  const [institutions, setInstitutions] = useState<PublicInstitutionDirectoryItem[]>([]);
  const [requests, setRequests] = useState<OwnAdmissionRequest[]>([]);
  const [search, setSearch] = useState('');
  const [provinceFilter, setProvinceFilter] = useState('');
  const [typeFilter, setTypeFilter] = useState('');

  const [step, setStep] = useState<ViewStep>('directory');
  const [selectedInstitution, setSelectedInstitution] =
    useState<PublicInstitutionDirectoryItem | null>(null);
  const [detail, setDetail] = useState<PublicInstitutionDetail | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);

  const [applicantName, setApplicantName] = useState(defaultFullName);
  const [guardianName, setGuardianName] = useState('');
  const [guardianPhone, setGuardianPhone] = useState(defaultPhone);
  const [previousSchool, setPreviousSchool] = useState('');
  const [notes, setNotes] = useState('');

  const [loading, setLoading] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'error' | 'info'; text: string } | null>(
    null
  );

  const loadData = useCallback(async () => {
    if (!configured || !userId) return;
    setLoading(true);
    try {
      const [instList, myReqs] = await Promise.all([
        fetchPublicInstitutionDirectory(),
        fetchMyAdmissionApplications(userId),
      ]);
      setInstitutions(instList);
      setRequests(myReqs);
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setLoading(false);
    }
  }, [configured, userId, language]);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  useEffect(() => {
    if (!applicantName && defaultFullName) {
      setApplicantName(defaultFullName);
    }
  }, [applicantName, defaultFullName]);

  useEffect(() => {
    if (!guardianPhone && defaultPhone) {
      setGuardianPhone(defaultPhone);
    }
  }, [guardianPhone, defaultPhone]);

  const provinces = useMemo(() => extractUniqueProvinces(institutions), [institutions]);
  const institutionTypes = useMemo(
    () => extractUniqueInstitutionTypes(institutions),
    [institutions]
  );

  const filteredInstitutions = useMemo(
    () =>
      filterInstitutionDirectory(institutions, {
        search,
        province: provinceFilter,
        institutionType: typeFilter,
      }),
    [institutions, search, provinceFilter, typeFilter]
  );

  const institutionById = useMemo(
    () => new Map(institutions.map((i) => [i.id, i])),
    [institutions]
  );

  const activeStudentMemberships = useMemo(
    () => memberships.filter((m) => m.role_key === 'student' && m.status === 'active'),
    [memberships]
  );

  const openInstitutionDetail = async (inst: PublicInstitutionDirectoryItem) => {
    setSelectedInstitution(inst);
    setDetail(null);
    setFeedback(null);
    setStep('detail');
    if (!configured) return;
    setDetailLoading(true);
    try {
      const loaded = await fetchPublicInstitutionDetail(inst.id);
      setDetail(loaded);
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setDetailLoading(false);
    }
  };

  const handleProceedToForm = () => {
    if (!selectedInstitution) return;
    const check = evaluateInstitutionRequestEligibility(
      selectedInstitution.id,
      memberships,
      requests
    );
    if (!check.allowed) {
      setFeedback({
        tone: 'info',
        text:
          check.reason === 'already_active_member'
            ? isNe
              ? 'तपाईं पहिले नै यस संस्थाको सक्रिय सदस्य हुनुहुन्छ।'
              : 'You already have an active verified membership at this institution.'
            : check.reason === 'pending_request_exists'
              ? isNe
                ? 'यस संस्थाको लागि तपाईंको प्रमाणीकरण अनुरोध पहिले नै विचाराधीन छ।'
                : 'You already have a pending verification request for this institution.'
              : isNe
                ? 'यस संस्थामा तपाईंको सदस्यता हाल निलम्बित छ। कृपया संस्था प्रशासनसँग सम्पर्क गर्नुहोस्।'
                : 'Your membership at this institution is suspended. Contact the institution administrator.',
      });
      return;
    }
    setFeedback(null);
    setStep('form');
  };

  const handleValidateBeforeConfirm = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!selectedInstitution) return;
    if (
      applicantName.trim().length < 2 ||
      guardianName.trim().length < 2 ||
      guardianPhone.trim().length < 7
    ) {
      setFeedback({
        tone: 'error',
        text: isNe
          ? 'कृपया विद्यार्थीको नाम, अभिभावकको नाम र मान्य फोन नम्बर (कम्तीमा ७ अंक) भर्नुहोस्।'
          : 'Please enter applicant name, guardian name, and a valid phone number (at least 7 digits).',
      });
      return;
    }
    setFeedback(null);
    setStep('confirm');
  };

  const handleConfirmSubmit = async () => {
    if (!configured || !selectedInstitution) return;
    const check = evaluateInstitutionRequestEligibility(
      selectedInstitution.id,
      memberships,
      requests
    );
    if (!check.allowed) {
      setFeedback({
        tone: 'error',
        text: isNe
          ? 'यस संस्थामा हाल अर्को अनुरोध पेश गर्न मिल्दैन।'
          : 'A new request cannot be submitted for this institution right now.',
      });
      setStep('detail');
      return;
    }

    setSubmitting(true);
    setFeedback(null);
    try {
      await submitOwnInstitutionVerification({
        institution_id: selectedInstitution.id,
        student_user_id: userId,
        applicant_name: applicantName,
        guardian_name: guardianName,
        guardian_phone: guardianPhone,
        previous_school: previousSchool || null,
        notes: notes || null,
      });
      setGuardianName('');
      setPreviousSchool('');
      setNotes('');
      setStep('directory');
      setSelectedInstitution(null);
      setDetail(null);
      setFeedback({
        tone: 'success',
        text: isNe
          ? 'तपाईंको संस्था प्रमाणीकरण अनुरोध सफलतापूर्वक पेश गरियो। प्रशासनको निर्णयपछि सूचना प्राप्त हुनेछ।'
          : 'Your institution verification request has been submitted. You will be notified as soon as the institution reviews it.',
      });
      await Promise.all([loadData(), refreshProfile(), refreshInstitutions()]);
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
      setStep('form');
    } finally {
      setSubmitting(false);
    }
  };

  const selectedEligibility = selectedInstitution
    ? evaluateInstitutionRequestEligibility(selectedInstitution.id, memberships, requests)
    : null;

  const clearFilters = () => {
    setSearch('');
    setProvinceFilter('');
    setTypeFilter('');
  };

  return (
    <section id="institution-selection" className="scroll-mt-24">
      <SurfaceCard className="space-y-6">
        <div className="flex flex-wrap items-start justify-between gap-3 border-b border-[var(--color-border)] pb-4">
          <div className="flex items-start gap-3">
            <Building2
              className="mt-0.5 h-5 w-5 shrink-0 text-[var(--color-primary)]"
              aria-hidden="true"
            />
            <div>
              <h2 className="text-lg font-bold text-[var(--color-text)]">
                {isNe ? 'संस्था छनोट तथा प्रमाणीकरण' : 'Choose Your Institution & Verification'}
              </h2>
              <p className="text-sm text-[var(--color-text-secondary)]">
                {isNe
                  ? 'सक्रिय संस्थाहरू खोज्नुहोस्, विभाग र कार्यक्रमहरू हेर्नुहोस्, प्रमाणीकरण अनुरोध पेश गर्नुहोस् र स्थिति ट्र्याक गर्नुहोस्।'
                  : 'Browse active institutions, inspect departments and programs, submit a verification request, and track approval status.'}
              </p>
            </div>
          </div>
          {step !== 'directory' ? (
            <Button
              type="button"
              variant="outline"
              size="sm"
              onClick={() => {
                setStep('directory');
                setSelectedInstitution(null);
                setDetail(null);
                setFeedback(null);
              }}
            >
              <ArrowLeft className="mr-1.5 h-4 w-4" aria-hidden="true" />
              {isNe ? 'सबै संस्थामा फर्कनुहोस्' : 'Back to Directory'}
            </Button>
          ) : null}
        </div>

        {feedback ? <AlertBanner tone={feedback.tone}>{feedback.text}</AlertBanner> : null}

        {/* Active Verified Memberships Summary */}
        {activeStudentMemberships.length > 0 ? (
          <div className="space-y-2.5">
            <h3 className="text-sm font-semibold text-[var(--color-text)]">
              {isNe ? 'तपाईंको सक्रिय प्रमाणित संस्थाहरू' : 'Your Active Verified Institutions'}
            </h3>
            <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
              {activeStudentMemberships.map((m) => {
                const inst = institutionById.get(m.institution_id);
                return (
                  <div
                    key={m.id}
                    className="flex items-start justify-between gap-3 rounded-[var(--radius-md)] border border-[var(--color-success-border)] bg-[var(--color-success-bg)] px-4 py-3 text-sm"
                  >
                    <div className="min-w-0 space-y-0.5">
                      <p className="font-semibold text-[var(--color-text)] truncate">
                        {inst?.name ?? m.institution?.name ?? m.institution_id}
                      </p>
                      <p className="text-xs text-[var(--color-text-secondary)]">
                        {[
                          inst?.code ?? m.institution?.code,
                          m.class_name ? `${m.class_name}${m.section_name ? ` · ${m.section_name}` : ''}` : null,
                          m.student_id_number ? `ID: ${m.student_id_number}` : null,
                        ]
                          .filter(Boolean)
                          .join(' · ')}
                      </p>
                    </div>
                    <span className="inline-flex shrink-0 items-center gap-1 rounded-[var(--radius-sm)] border border-[var(--color-success-border)] bg-[var(--color-surface)] px-2 py-0.5 text-xs font-semibold text-[var(--color-success)]">
                      <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
                      {isNe ? 'प्रमाणित' : 'Verified'}
                    </span>
                  </div>
                );
              })}
            </div>
            <p className="text-xs text-[var(--color-text-muted)]">
              {isNe
                ? 'अर्को सक्रिय संस्थामा जोडिन तलको सूचीबाट चयन गरी प्रमाणीकरण अनुरोध पेश गर्नुहोस्। अवस्थित सक्रिय सदस्यता प्रशासनिक स्वीकृति बिना परिवर्तन हुँदैन।'
                : 'To join an additional active institution, select it below and submit a verification request. Existing active memberships are changed only by institution administrators.'}
            </p>
          </div>
        ) : null}

        {/* Verification Request Tracker & Decision History */}
        {requests.length > 0 ? (
          <div className="space-y-2.5">
            <h3 className="text-sm font-semibold text-[var(--color-text)]">
              {isNe ? 'तपाईंको प्रमाणीकरण अनुरोधहरू र निर्णय इतिहास' : 'Your Verification Requests & History'}
            </h3>
            <ul className="divide-y divide-[var(--color-border)] rounded-[var(--radius-md)] border border-[var(--color-border)]">
              {requests.map((req) => {
                const inst = institutionById.get(req.institution_id);
                const meta = getVerificationStatusGuidance(req.status, language);
                return (
                  <li key={req.id} className="space-y-2 px-4 py-3.5 text-sm">
                    <div className="flex flex-wrap items-start justify-between gap-2">
                      <div className="min-w-0">
                        <p className="font-semibold text-[var(--color-text)]">
                          {inst ? `${inst.name} (${inst.code})` : req.institution_id}
                        </p>
                        <p className="text-xs text-[var(--color-text-muted)]">
                          {isNe ? 'पेश मिति:' : 'Submitted:'}{' '}
                          {new Date(req.created_at).toLocaleDateString()}
                          {req.reviewed_at
                            ? ` · ${isNe ? 'निर्णय मिति:' : 'Reviewed:'} ${new Date(req.reviewed_at).toLocaleDateString()}`
                            : ''}
                        </p>
                      </div>
                      <span
                        className={`inline-flex items-center gap-1 rounded-[var(--radius-sm)] border px-2 py-0.5 text-xs font-semibold ${STATUS_BADGE_CLASSES[meta.tone]}`}
                      >
                        {req.status === 'accepted' || req.status === 'enrolled' ? (
                          <CheckCircle2 className="h-3.5 w-3.5" aria-hidden="true" />
                        ) : req.status === 'rejected' ? (
                          <XCircle className="h-3.5 w-3.5" aria-hidden="true" />
                        ) : (
                          <Clock className="h-3.5 w-3.5" aria-hidden="true" />
                        )}
                        {meta.label}
                      </span>
                    </div>
                    <p className="text-xs text-[var(--color-text-secondary)] leading-relaxed">
                      {meta.guidance}
                    </p>
                    {req.decision_notes ? (
                      <div className="rounded-[var(--radius-sm)] border border-[var(--color-border)] bg-[var(--color-surface-muted)] px-3 py-2 text-xs text-[var(--color-text)]">
                        <span className="font-semibold">
                          {isNe ? 'प्रशासनको टिप्पणी:' : 'Admin decision note:'}
                        </span>{' '}
                        {req.decision_notes}
                      </div>
                    ) : null}
                  </li>
                );
              })}
            </ul>
          </div>
        ) : null}

        {/* STEP 1: Active Institution Directory Browser */}
        {configured && step === 'directory' ? (
          <div className="space-y-4">
            <div className="grid grid-cols-1 gap-3 md:grid-cols-12">
              <div className="relative md:col-span-5">
                <Search
                  className="pointer-events-none absolute left-3 top-[38px] h-4 w-4 text-[var(--color-text-muted)]"
                  aria-hidden="true"
                />
                <TextInput
                  id="student-inst-search"
                  label={isNe ? 'संस्था खोज्नुहोस्' : 'Search institutions'}
                  placeholder={isNe ? 'नाम, कोड, जिल्ला वा कार्यक्रम...' : 'Name, code, district, or description...'}
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                  className="pl-9"
                />
              </div>
              <div className="flex flex-col gap-1.5 md:col-span-3">
                <label
                  htmlFor="student-inst-province"
                  className="text-sm font-medium text-[var(--color-text)]"
                >
                  {isNe ? 'प्रदेश' : 'Province'}
                </label>
                <select
                  id="student-inst-province"
                  value={provinceFilter}
                  onChange={(e) => setProvinceFilter(e.target.value)}
                  className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
                >
                  <option value="">{isNe ? 'सबै प्रदेश' : 'All provinces'}</option>
                  {provinces.map((p) => (
                    <option key={p} value={p}>
                      {getProvinceLabel(p, language)}
                    </option>
                  ))}
                </select>
              </div>
              <div className="flex flex-col gap-1.5 md:col-span-3">
                <label
                  htmlFor="student-inst-type"
                  className="text-sm font-medium text-[var(--color-text)]"
                >
                  {isNe ? 'संस्थाको प्रकार' : 'Institution type'}
                </label>
                <select
                  id="student-inst-type"
                  value={typeFilter}
                  onChange={(e) => setTypeFilter(e.target.value)}
                  className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
                >
                  <option value="">{isNe ? 'सबै प्रकार' : 'All types'}</option>
                  {institutionTypes.map((t) => (
                    <option key={t} value={t}>
                      {getInstitutionTypeLabel(t, language)}
                    </option>
                  ))}
                </select>
              </div>
              <div className="flex items-end md:col-span-1">
                <Button
                  type="button"
                  variant="ghost"
                  size="sm"
                  disabled={!search && !provinceFilter && !typeFilter}
                  onClick={clearFilters}
                  className="w-full min-h-[44px]"
                >
                  {isNe ? 'हटाउ' : 'Clear'}
                </Button>
              </div>
            </div>

            {loading ? (
              <p className="py-8 text-center text-sm text-[var(--color-text-muted)]">
                {isNe ? 'सक्रिय संस्थाहरू लोड हुँदैछन्...' : 'Loading active institutions...'}
              </p>
            ) : filteredInstitutions.length === 0 ? (
              <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface-muted)] px-4 py-8 text-center text-sm text-[var(--color-text-secondary)]">
                {institutions.length === 0
                  ? isNe
                    ? 'हाल कुनै सक्रिय संस्था उपलब्ध छैन।'
                    : 'No active institutions are currently open for student verification.'
                  : isNe
                    ? 'तपाईंको खोजीसँग मिल्ने संस्था फेला परेन। फिल्टर हटाएर पुनः हेर्नुहोस्।'
                    : 'No institutions matched your search filters. Try clearing filters.'}
              </div>
            ) : (
              <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
                {filteredInstitutions.map((inst) => {
                  const eligibility = evaluateInstitutionRequestEligibility(
                    inst.id,
                    memberships,
                    requests
                  );
                  const safeLogo = isSafeHttpsUrl(inst.logo_url) ? inst.logo_url : null;
                  return (
                    <article
                      key={inst.id}
                      className="flex flex-col justify-between gap-4 rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface)] p-4 transition-colors hover:border-[var(--color-border-strong)]"
                    >
                      <div className="space-y-3">
                        <div className="flex items-start gap-3">
                          {safeLogo ? (
                            <img
                              src={safeLogo}
                              alt={`${inst.name} logo`}
                              className="h-11 w-11 shrink-0 rounded-[var(--radius-md)] border border-[var(--color-border)] object-cover"
                            />
                          ) : (
                            <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface-muted)] text-[var(--color-primary)]">
                              <Building2 className="h-5 w-5" aria-hidden="true" />
                            </div>
                          )}
                          <div className="min-w-0 flex-1">
                            <div className="flex flex-wrap items-start justify-between gap-2">
                              <h3 className="text-base font-bold text-[var(--color-text)] leading-snug">
                                {inst.name}
                              </h3>
                              {eligibility.reason === 'already_active_member' ? (
                                <span className="shrink-0 rounded-[var(--radius-sm)] border border-[var(--color-success-border)] bg-[var(--color-success-bg)] px-2 py-0.5 text-[11px] font-semibold text-[var(--color-success)]">
                                  {isNe ? 'सक्रिय सदस्य' : 'Active Member'}
                                </span>
                              ) : eligibility.reason === 'pending_request_exists' ? (
                                <span className="shrink-0 rounded-[var(--radius-sm)] border border-[var(--color-info-border)] bg-[var(--color-info-bg)] px-2 py-0.5 text-[11px] font-semibold text-[var(--color-info)]">
                                  {isNe ? 'अनुरोध विचाराधीन' : 'Pending Review'}
                                </span>
                              ) : null}
                            </div>
                            <p className="mt-0.5 text-xs text-[var(--color-text-muted)]">
                              <span className="font-mono">{inst.code}</span> ·{' '}
                              {getInstitutionTypeLabel(inst.institution_type, language)}
                            </p>
                          </div>
                        </div>

                        <p className="flex items-center gap-1.5 text-xs text-[var(--color-text-secondary)]">
                          <MapPin className="h-3.5 w-3.5 shrink-0 text-[var(--color-text-muted)]" aria-hidden="true" />
                          <span>
                            {[inst.municipality, inst.district, getProvinceLabel(inst.province, language)]
                              .filter(Boolean)
                              .join(', ')}
                          </span>
                        </p>

                        {inst.description ? (
                          <p className="line-clamp-2 text-xs text-[var(--color-text-secondary)] leading-relaxed">
                            {inst.description}
                          </p>
                        ) : null}

                        <div className="flex flex-wrap gap-x-4 gap-y-1 border-t border-[var(--color-border)] pt-2.5 text-xs text-[var(--color-text-muted)]">
                          <span className="inline-flex items-center gap-1">
                            <Layers className="h-3.5 w-3.5" aria-hidden="true" />
                            {inst.department_count} {isNe ? 'विभाग' : 'depts'}
                          </span>
                          <span className="inline-flex items-center gap-1">
                            <GraduationCap className="h-3.5 w-3.5" aria-hidden="true" />
                            {inst.program_count} {isNe ? 'कार्यक्रम' : 'programs'}
                          </span>
                          <span className="inline-flex items-center gap-1">
                            <BookOpen className="h-3.5 w-3.5" aria-hidden="true" />
                            {inst.published_course_count} {isNe ? 'पाठ्यक्रम' : 'courses'}
                          </span>
                          <span className="inline-flex items-center gap-1">
                            <Users className="h-3.5 w-3.5" aria-hidden="true" />
                            {inst.active_student_count} {isNe ? 'विद्यार्थी' : 'students'}
                          </span>
                        </div>
                      </div>

                      <div className="flex flex-wrap items-center justify-end gap-2">
                        <Button
                          type="button"
                          variant={eligibility.allowed ? 'primary' : 'outline'}
                          size="sm"
                          onClick={() => void openInstitutionDetail(inst)}
                        >
                          {eligibility.allowed
                            ? isNe
                              ? 'विवरण हेर्नुहोस् र छान्नुहोस्'
                              : 'View Details & Select'
                            : isNe
                              ? 'प्रोफाइल हेर्नुहोस्'
                              : 'View Profile'}
                        </Button>
                      </div>
                    </article>
                  );
                })}
              </div>
            )}
          </div>
        ) : null}

        {/* STEP 2: Detailed Institution Profile View */}
        {configured && step === 'detail' && selectedInstitution ? (
          <div className="space-y-5">
            <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface-muted)] p-5 space-y-4">
              <div className="flex flex-wrap items-start justify-between gap-4">
                <div className="flex items-start gap-3.5">
                  {isSafeHttpsUrl(selectedInstitution.logo_url) ? (
                    <img
                      src={selectedInstitution.logo_url!}
                      alt={`${selectedInstitution.name} logo`}
                      className="h-14 w-14 rounded-[var(--radius-md)] border border-[var(--color-border)] object-cover"
                    />
                  ) : (
                    <div className="flex h-14 w-14 items-center justify-center rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface)] text-[var(--color-primary)]">
                      <Building2 className="h-7 w-7" aria-hidden="true" />
                    </div>
                  )}
                  <div className="space-y-1">
                    <h3 className="text-xl font-bold text-[var(--color-text)]">
                      {selectedInstitution.name}
                    </h3>
                    <p className="text-xs text-[var(--color-text-secondary)]">
                      <span className="font-mono">{selectedInstitution.code}</span> ·{' '}
                      {getInstitutionTypeLabel(selectedInstitution.institution_type, language)}
                      {selectedInstitution.registration_number
                        ? ` · ${isNe ? 'दर्ता नं:' : 'Reg:'} ${selectedInstitution.registration_number}`
                        : ''}
                    </p>
                  </div>
                </div>
                <Button
                  type="button"
                  disabled={!selectedEligibility?.allowed}
                  onClick={handleProceedToForm}
                >
                  {selectedEligibility?.reason === 'already_active_member'
                    ? isNe
                      ? 'पहिले नै सक्रिय सदस्य'
                      : 'Already Verified Member'
                    : selectedEligibility?.reason === 'pending_request_exists'
                      ? isNe
                        ? 'अनुरोध विचाराधीन'
                        : 'Request Pending Review'
                      : isNe
                        ? 'यो संस्था छनोट गर्नुहोस्'
                        : 'Select This Institution'}
                </Button>
              </div>

              {selectedInstitution.description ? (
                <p className="text-sm text-[var(--color-text-secondary)] leading-relaxed">
                  {selectedInstitution.description}
                </p>
              ) : null}

              <div className="grid grid-cols-1 gap-3 border-t border-[var(--color-border)] pt-3 text-sm sm:grid-cols-2 lg:grid-cols-4">
                <div className="flex items-start gap-2 text-xs text-[var(--color-text-secondary)]">
                  <MapPin className="mt-0.5 h-4 w-4 shrink-0 text-[var(--color-primary)]" aria-hidden="true" />
                  <span>
                    {[
                      selectedInstitution.address,
                      selectedInstitution.municipality
                        ? `${selectedInstitution.municipality}${selectedInstitution.ward ? `-${selectedInstitution.ward}` : ''}`
                        : null,
                      selectedInstitution.district,
                      getProvinceLabel(selectedInstitution.province, language),
                    ]
                      .filter(Boolean)
                      .join(', ')}
                  </span>
                </div>
                {selectedInstitution.email ? (
                  <div className="flex items-center gap-2 text-xs text-[var(--color-text-secondary)]">
                    <Mail className="h-4 w-4 shrink-0 text-[var(--color-primary)]" aria-hidden="true" />
                    <span className="truncate">{selectedInstitution.email}</span>
                  </div>
                ) : null}
                {selectedInstitution.phone ? (
                  <div className="flex items-center gap-2 text-xs text-[var(--color-text-secondary)]">
                    <Phone className="h-4 w-4 shrink-0 text-[var(--color-primary)]" aria-hidden="true" />
                    <span>{selectedInstitution.phone}</span>
                  </div>
                ) : null}
                {isSafeHttpsUrl(selectedInstitution.website) ? (
                  <div className="flex items-center gap-2 text-xs">
                    <ExternalLink className="h-4 w-4 shrink-0 text-[var(--color-primary)]" aria-hidden="true" />
                    <a
                      href={selectedInstitution.website!}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="font-medium text-[var(--color-primary)] hover:underline truncate"
                    >
                      {selectedInstitution.website!.replace(/^https:\/\//, '')}
                    </a>
                  </div>
                ) : null}
              </div>
            </div>

            {detailLoading ? (
              <p className="py-6 text-center text-sm text-[var(--color-text-muted)]">
                {isNe ? 'संस्थाको विभाग र कार्यक्रम लोड हुँदैछ...' : 'Loading departments and programs...'}
              </p>
            ) : (
              <div className="grid grid-cols-1 gap-4 lg:grid-cols-3">
                <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] p-4 space-y-2.5">
                  <h4 className="flex items-center gap-2 text-sm font-bold text-[var(--color-text)]">
                    <Layers className="h-4 w-4 text-[var(--color-primary)]" aria-hidden="true" />
                    {isNe ? 'विभागहरू' : 'Departments'} ({detail?.departments.length ?? selectedInstitution.department_count})
                  </h4>
                  {detail && detail.departments.length > 0 ? (
                    <ul className="space-y-2 text-xs">
                      {detail.departments.map((d) => (
                        <li key={d.id} className="border-t border-[var(--color-border)] pt-2 first:border-t-0 first:pt-0">
                          <p className="font-semibold text-[var(--color-text)]">
                            {d.name} <span className="font-mono text-[var(--color-text-muted)]">({d.code})</span>
                          </p>
                          {d.description ? (
                            <p className="text-[var(--color-text-secondary)]">{d.description}</p>
                          ) : null}
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-xs text-[var(--color-text-muted)]">
                      {isNe ? 'विभाग विवरण उपलब्ध छैन।' : 'No department listings published yet.'}
                    </p>
                  )}
                </div>

                <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] p-4 space-y-2.5">
                  <h4 className="flex items-center gap-2 text-sm font-bold text-[var(--color-text)]">
                    <GraduationCap className="h-4 w-4 text-[var(--color-primary)]" aria-hidden="true" />
                    {isNe ? 'उपलब्ध कार्यक्रम / कक्षाहरू' : 'Available Programs & Classes'} ({detail?.programs.length ?? selectedInstitution.program_count})
                  </h4>
                  {detail && detail.programs.length > 0 ? (
                    <ul className="space-y-2 text-xs">
                      {detail.programs.map((p) => (
                        <li key={p.id} className="flex items-start justify-between gap-2 border-t border-[var(--color-border)] pt-2 first:border-t-0 first:pt-0">
                          <div>
                            <p className="font-semibold text-[var(--color-text)]">
                              {p.name} ({p.section})
                            </p>
                            <p className="text-[var(--color-text-muted)]">
                              {p.grade_level} · {p.education_level.replace('_', ' ')}
                            </p>
                          </div>
                          <span className="shrink-0 text-[var(--color-text-secondary)]">
                            {p.capacity} {isNe ? 'सिट' : 'seats'}
                          </span>
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-xs text-[var(--color-text-muted)]">
                      {isNe ? 'कार्यक्रम सूची उपलब्ध छैन।' : 'No active program listings published yet.'}
                    </p>
                  )}
                </div>

                <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] p-4 space-y-2.5">
                  <h4 className="flex items-center gap-2 text-sm font-bold text-[var(--color-text)]">
                    <BookOpen className="h-4 w-4 text-[var(--color-primary)]" aria-hidden="true" />
                    {isNe ? 'प्रकाशित पाठ्यक्रमहरू' : 'Published LMS Courses'} ({detail?.published_courses.length ?? selectedInstitution.published_course_count})
                  </h4>
                  {detail && detail.published_courses.length > 0 ? (
                    <ul className="space-y-2 text-xs">
                      {detail.published_courses.map((c) => (
                        <li key={c.id} className="border-t border-[var(--color-border)] pt-2 first:border-t-0 first:pt-0">
                          <p className="font-semibold text-[var(--color-text)]">{c.title}</p>
                          <p className="font-mono text-[var(--color-text-muted)]">{c.code}</p>
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-xs text-[var(--color-text-muted)]">
                      {isNe ? 'पाठ्यक्रम सूची उपलब्ध छैन।' : 'No published LMS courses listed yet.'}
                    </p>
                  )}
                </div>
              </div>
            )}

            {selectedEligibility && !selectedEligibility.allowed ? (
              <AlertBanner tone="info">
                {selectedEligibility.reason === 'already_active_member'
                  ? isNe
                    ? 'तपाईं पहिले नै यस संस्थामा प्रमाणित हुनुहुन्छ। ड्यासबोर्डबाट यो संस्था चयन गरी सबै सुविधा प्रयोग गर्नुहोस्।'
                    : 'You are already verified at this institution. Switch to it from your workspace header or dashboard to access courses, exams, and fees.'
                  : selectedEligibility.reason === 'pending_request_exists'
                    ? isNe
                      ? 'तपाईंको प्रमाणीकरण अनुरोध पहिले नै समीक्षाधीन छ। प्रशासनको निर्णयपछि तपाईंलाई सूचना आउनेछ।'
                      : 'Your verification request is already pending review. You will be notified once an administrator approves or declines it.'
                    : isNe
                      ? 'तपाईंको सदस्यता हाल निलम्बित छ। थप जानकारीका लागि प्रशासनसँग सम्पर्क गर्नुहोस्।'
                      : 'Your membership is currently suspended. Contact the institution administrator for assistance.'}
              </AlertBanner>
            ) : null}
          </div>
        ) : null}

        {/* STEP 3: Verification Request Form */}
        {configured && step === 'form' && selectedInstitution ? (
          <form onSubmit={handleValidateBeforeConfirm} className="space-y-4">
            <div className="rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface-muted)] px-4 py-3 text-sm">
              <p className="text-xs font-medium text-[var(--color-text-muted)]">
                {isNe ? 'चयन गरिएको संस्था' : 'Selected Institution'}
              </p>
              <p className="font-bold text-[var(--color-text)]">
                {selectedInstitution.name} ({selectedInstitution.code})
              </p>
              <p className="text-xs text-[var(--color-text-secondary)]">
                {selectedInstitution.district}, {getProvinceLabel(selectedInstitution.province, language)}
              </p>
            </div>

            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <TextInput
                id="student-verify-name"
                label={isNe ? 'विद्यार्थीको पूरा नाम' : 'Student full name'}
                value={applicantName}
                onChange={(e) => setApplicantName(e.target.value)}
                required
              />
              <TextInput
                id="student-verify-guardian"
                label={isNe ? 'अभिभावकको नाम' : 'Guardian name'}
                value={guardianName}
                onChange={(e) => setGuardianName(e.target.value)}
                required
              />
            </div>

            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <TextInput
                id="student-verify-phone"
                type="tel"
                label={isNe ? 'अभिभावकको फोन नम्बर' : 'Guardian phone number'}
                value={guardianPhone}
                onChange={(e) => setGuardianPhone(e.target.value)}
                required
              />
              <TextInput
                id="student-verify-prev"
                label={isNe ? 'अघिल्लो विद्यालय / कलेज (ऐच्छिक)' : 'Previous school / college (optional)'}
                value={previousSchool}
                onChange={(e) => setPreviousSchool(e.target.value)}
              />
            </div>

            <TextAreaInput
              id="student-verify-notes"
              label={isNe ? 'कार्यक्रम रुचि वा थप विवरण (ऐच्छिक)' : 'Preferred program or notes (optional)'}
              rows={3}
              value={notes}
              onChange={(e) => setNotes(e.target.value)}
            />

            <div className="flex flex-wrap gap-3">
              <Button type="submit">
                {isNe ? 'विवरण जाँच गरी पुष्टि गर्नुहोस्' : 'Review & Confirm Request'}
              </Button>
              <Button type="button" variant="outline" onClick={() => setStep('detail')}>
                {isNe ? 'पछाडि जानुहोस्' : 'Back to Details'}
              </Button>
            </div>
          </form>
        ) : null}

        {/* STEP 4: Explicit Confirmation Before Persisting to Supabase */}
        {configured && step === 'confirm' && selectedInstitution ? (
          <div className="space-y-4 rounded-[var(--radius-md)] border border-[var(--color-info-border)] bg-[var(--color-info-bg)] p-5">
            <h3 className="text-base font-bold text-[var(--color-text)]">
              {isNe ? 'संस्था प्रमाणीकरण अनुरोध पुष्टि गर्नुहोस्' : 'Confirm Your Institution Selection Request'}
            </h3>
            <p className="text-sm text-[var(--color-text-secondary)]">
              {isNe
                ? 'पेश गरेपछि संस्थाको प्रशासनले तपाईंको विवरण समीक्षा गर्नेछ। स्वीकृति भएपछि मात्र यो संस्थाको कक्षा, पाठ्यक्रम र शुल्क ड्यासबोर्डमा खुल्नेछ।'
                : 'Submitting sends this verification request to the institution administration. Once approved, your student membership activates automatically and unlocks courses, schedules, exams, and fees.'}
            </p>
            <dl className="grid grid-cols-1 gap-2 rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface)] p-4 text-sm sm:grid-cols-2">
              <div>
                <dt className="text-xs text-[var(--color-text-muted)]">{isNe ? 'संस्था' : 'Institution'}</dt>
                <dd className="font-semibold text-[var(--color-text)]">
                  {selectedInstitution.name} ({selectedInstitution.code})
                </dd>
              </div>
              <div>
                <dt className="text-xs text-[var(--color-text-muted)]">{isNe ? 'विद्यार्थी' : 'Applicant'}</dt>
                <dd className="font-semibold text-[var(--color-text)]">{applicantName.trim()}</dd>
              </div>
              <div>
                <dt className="text-xs text-[var(--color-text-muted)]">{isNe ? 'अभिभावक' : 'Guardian'}</dt>
                <dd className="font-medium text-[var(--color-text)]">{guardianName.trim()}</dd>
              </div>
              <div>
                <dt className="text-xs text-[var(--color-text-muted)]">{isNe ? 'सम्पर्क फोन' : 'Phone'}</dt>
                <dd className="font-medium text-[var(--color-text)]">{guardianPhone.trim()}</dd>
              </div>
              {previousSchool.trim() ? (
                <div>
                  <dt className="text-xs text-[var(--color-text-muted)]">
                    {isNe ? 'अघिल्लो विद्यालय' : 'Previous School'}
                  </dt>
                  <dd className="text-[var(--color-text)]">{previousSchool.trim()}</dd>
                </div>
              ) : null}
              {notes.trim() ? (
                <div className="sm:col-span-2">
                  <dt className="text-xs text-[var(--color-text-muted)]">{isNe ? 'टिप्पणी' : 'Notes'}</dt>
                  <dd className="text-[var(--color-text)]">{notes.trim()}</dd>
                </div>
              ) : null}
            </dl>
            <div className="flex flex-wrap gap-3">
              <Button type="button" disabled={submitting} onClick={() => void handleConfirmSubmit()}>
                {submitting
                  ? isNe
                    ? 'पेश हुँदैछ...'
                    : 'Submitting...'
                  : isNe
                    ? 'पुष्टि गरी अनुरोध पेश गर्नुहोस्'
                    : 'Confirm & Submit Request'}
              </Button>
              <Button
                type="button"
                variant="outline"
                disabled={submitting}
                onClick={() => setStep('form')}
              >
                {isNe ? 'विवरण सच्याउनुहोस्' : 'Edit Details'}
              </Button>
            </div>
          </div>
        ) : null}
      </SurfaceCard>
    </section>
  );
}
