// Module imports and dependencies.
import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import { Building2, Search } from 'lucide-react';
import {
  AlertBanner,
  Button,
  SurfaceCard,
  TextAreaInput,
  TextInput,
} from '../../components';
import { useLanguage } from '../../hooks/useLanguage';
import {
  fetchMyAdmissionApplications,
  fetchPublicActiveInstitutions,
  submitOwnInstitutionVerification,
  type OwnAdmissionRequest,
  type PublicInstitutionSummary,
} from '../../services/institution';
import { sanitizeSupabaseActionError } from '../../utils/adminControls';

/**
 * Props contract for StudentInstitutionVerificationCard.
 */
interface StudentInstitutionVerificationCardProps {
  configured: boolean;
  userId: string;
  defaultFullName: string;
  defaultPhone: string;
}

const STATUS_LABELS = {
  en: {
    submitted: 'Submitted (pending review)',
    under_review: 'Under review',
    accepted: 'Approved',
    rejected: 'Rejected',
    enrolled: 'Enrolled',
  },
  ne: {
    submitted: 'पेश गरिएको (समीक्षाधीन)',
    under_review: 'समीक्षा अन्तर्गत',
    accepted: 'स्वीकृत',
    rejected: 'अस्वीकृत',
    enrolled: 'भर्ना भएको',
  },
} as const;

/**
 * Minimal self-service card allowing students to browse active institutions,
 * submit an institution verification request, and track its status.
 */
export function StudentInstitutionVerificationCard({
  configured,
  userId,
  defaultFullName,
  defaultPhone,
}: StudentInstitutionVerificationCardProps) {
  const { language } = useLanguage();
  const isNe = language === 'ne';

  const [institutions, setInstitutions] = useState<PublicInstitutionSummary[]>([]);
  const [requests, setRequests] = useState<OwnAdmissionRequest[]>([]);
  const [search, setSearch] = useState('');
  const [selectedInstitutionId, setSelectedInstitutionId] = useState('');
  const [applicantName, setApplicantName] = useState(defaultFullName);
  const [guardianName, setGuardianName] = useState('');
  const [guardianPhone, setGuardianPhone] = useState(defaultPhone);
  const [previousSchool, setPreviousSchool] = useState('');
  const [notes, setNotes] = useState('');
  const [loading, setLoading] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'error'; text: string } | null>(
    null
  );

  const loadData = useCallback(async () => {
    if (!configured || !userId) return;
    setLoading(true);
    try {
      const [instList, myReqs] = await Promise.all([
        fetchPublicActiveInstitutions(),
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

  const filteredInstitutions = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return institutions;
    return institutions.filter(
      (i) =>
        i.name.toLowerCase().includes(q) ||
        i.code.toLowerCase().includes(q) ||
        i.district.toLowerCase().includes(q) ||
        i.province.toLowerCase().includes(q)
    );
  }, [institutions, search]);

  const institutionNameById = useMemo(
    () => new Map(institutions.map((i) => [i.id, `${i.name} (${i.code})`])),
    [institutions]
  );

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!configured || !selectedInstitutionId) return;
    if (applicantName.trim().length < 2 || guardianName.trim().length < 2 || guardianPhone.trim().length < 7) {
      setFeedback({
        tone: 'error',
        text: isNe
          ? 'कृपया विद्यार्थीको नाम, अभिभावकको नाम र मान्य फोन नम्बर भर्नुहोस्।'
          : 'Please enter applicant name, guardian name, and a valid phone number.',
      });
      return;
    }
    const alreadyPending = requests.some(
      (r) =>
        r.institution_id === selectedInstitutionId &&
        (r.status === 'submitted' || r.status === 'under_review')
    );
    if (alreadyPending) {
      setFeedback({
        tone: 'error',
        text: isNe
          ? 'यस संस्थाको लागि तपाईंको प्रमाणीकरण अनुरोध पहिले नै विचाराधीन छ।'
          : 'You already have a pending verification request for this institution.',
      });
      return;
    }

    setSubmitting(true);
    setFeedback(null);
    try {
      await submitOwnInstitutionVerification({
        institution_id: selectedInstitutionId,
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
      setFeedback({
        tone: 'success',
        text: isNe
          ? 'तपाईंको संस्था प्रमाणीकरण अनुरोध सफलतापूर्वक पेश गरियो।'
          : 'Your institution verification request has been submitted.',
      });
      await loadData();
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setSubmitting(false);
    }
  };

  const statusLabels = STATUS_LABELS[isNe ? 'ne' : 'en'];

  return (
    <SurfaceCard className="space-y-5">
      <div className="flex items-start gap-3">
        <Building2 className="mt-0.5 h-5 w-5 shrink-0 text-[var(--color-primary)]" aria-hidden="true" />
        <div>
          <h2 className="text-lg font-bold text-[var(--color-text)]">
            {isNe ? 'संस्था छनोट तथा प्रमाणीकरण' : 'Institution Selection & Verification'}
          </h2>
          <p className="text-sm text-[var(--color-text-secondary)]">
            {isNe
              ? 'सक्रिय संस्थाहरू खोज्नुहोस्, प्रमाणीकरण अनुरोध पेश गर्नुहोस् र स्थिति हेर्नुहोस्।'
              : 'Browse active institutions, submit a verification request, and track your status.'}
          </p>
        </div>
      </div>

      {feedback ? <AlertBanner tone={feedback.tone}>{feedback.text}</AlertBanner> : null}

      {requests.length > 0 ? (
        <div className="space-y-2">
          <h3 className="text-sm font-semibold text-[var(--color-text)]">
            {isNe ? 'तपाईंको अनुरोधहरूको स्थिति' : 'Your Verification Requests'}
          </h3>
          <ul className="divide-y divide-[var(--color-border)] rounded-[var(--radius-md)] border border-[var(--color-border)]">
            {requests.map((req) => (
              <li key={req.id} className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 text-sm">
                <div className="min-w-0">
                  <p className="font-semibold text-[var(--color-text)] truncate">
                    {institutionNameById.get(req.institution_id) ?? req.institution_id}
                  </p>
                  <p className="text-xs text-[var(--color-text-muted)]">
                    {new Date(req.created_at).toLocaleDateString()}
                  </p>
                </div>
                <span className="text-xs font-semibold text-[var(--color-text-secondary)]">
                  {statusLabels[req.status] ?? req.status}
                </span>
              </li>
            ))}
          </ul>
        </div>
      ) : null}

      {configured ? (
        <form onSubmit={handleSubmit} className="space-y-4">
          <div className="relative">
            <Search
              className="pointer-events-none absolute left-3 top-[38px] h-4 w-4 text-[var(--color-text-muted)]"
              aria-hidden="true"
            />
            <TextInput
              id="student-inst-search"
              label={isNe ? 'संस्था खोज्नुहोस्' : 'Search institutions'}
              placeholder={isNe ? 'नाम, कोड वा जिल्ला...' : 'Name, code, or district...'}
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              className="pl-9"
            />
          </div>

          <div className="flex flex-col gap-1.5">
            <label htmlFor="student-inst-select" className="text-sm font-medium text-[var(--color-text)]">
              {isNe ? 'संस्था चयन गर्नुहोस्' : 'Select institution'}
            </label>
            <select
              id="student-inst-select"
              value={selectedInstitutionId}
              onChange={(e) => setSelectedInstitutionId(e.target.value)}
              disabled={loading || submitting}
              required
              className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
            >
              <option value="">
                {loading
                  ? isNe
                    ? 'लोड हुँदैछ...'
                    : 'Loading...'
                  : isNe
                    ? 'संस्था छान्नुहोस्'
                    : 'Choose an institution'}
              </option>
              {filteredInstitutions.map((inst) => (
                <option key={inst.id} value={inst.id}>
                  {inst.name} ({inst.code}) — {inst.district}
                </option>
              ))}
            </select>
          </div>

          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            <TextInput
              id="student-verify-name"
              label={isNe ? 'विद्यार्थीको नाम' : 'Applicant name'}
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
              label={isNe ? 'अभिभावकको फोन नम्बर' : 'Guardian phone'}
              value={guardianPhone}
              onChange={(e) => setGuardianPhone(e.target.value)}
              required
            />
            <TextInput
              id="student-verify-prev"
              label={isNe ? 'अघिल्लो विद्यालय (ऐच्छिक)' : 'Previous school (optional)'}
              value={previousSchool}
              onChange={(e) => setPreviousSchool(e.target.value)}
            />
          </div>

          <TextAreaInput
            id="student-verify-notes"
            label={isNe ? 'थप विवरण (ऐच्छिक)' : 'Notes (optional)'}
            rows={2}
            value={notes}
            onChange={(e) => setNotes(e.target.value)}
          />

          <Button type="submit" disabled={submitting || !selectedInstitutionId}>
            {submitting
              ? isNe
                ? 'पेश हुँदैछ...'
                : 'Submitting...'
              : isNe
                ? 'प्रमाणीकरण अनुरोध पेश गर्नुहोस्'
                : 'Submit Verification Request'}
          </Button>
        </form>
      ) : null}
    </SurfaceCard>
  );
}
