// Module imports and dependencies.
import { useEffect, useState } from 'react';
import {
  ArrowRight,
  BookOpen,
  Building2,
  Calendar,
  ClipboardList,
  Clock,
  GraduationCap,
  ShieldCheck,
} from 'lucide-react';
import { AlertBanner, AppLink, SurfaceCard } from '../../components';
import { MetricStatCard } from '../../components/dashboard';
import { useActiveInstitution } from '../../hooks/useActiveInstitution';
import { useAuth } from '../../hooks/useAuth';
import { useLanguage } from '../../hooks/useLanguage';
import { getAuthTranslations } from '../../locales/auth';
import { getWorkspaceTranslations } from '../../locales/workspace';
import {
  fetchDashboardRoleHighlights,
  type DashboardRoleHighlights,
} from '../../services/dashboard';
import {
  fetchMyAdmissionApplications,
  type OwnAdmissionRequest,
} from '../../services/institution';
import { QuickActionLinks } from './QuickActionLinks';

/**
 * Student dashboard summarizing selected institution, verification status, enrolled class,
 * subjects, live attendance, exams, results, and notices.
 */
export function StudentDashboard() {
  // Shared hooks for language, auth, active institution.
  const { language } = useLanguage();
  const isNe = language === 'ne';
  const { configured, memberships, status, profile } = useAuth();
  const { activeInstitutionId, activeInstitution } = useActiveInstitution();
  const authT = getAuthTranslations(language);
  const workspaceT = getWorkspaceTranslations(language);

  const studentMemberships = memberships.filter((m) => m.role_key === 'student' && m.status === 'active');
  const enrolledClasses = studentMemberships
    .map((m) => [m.class_name, m.section_name].filter(Boolean).join(' '))
    .filter(Boolean);
  const subjects = Array.from(new Set(studentMemberships.flatMap((m) => m.subjects)));
  const isLive = configured && status === 'authenticated' && Boolean(profile);

  const [highlights, setHighlights] = useState<DashboardRoleHighlights | null>(null);
  const [myRequests, setMyRequests] = useState<OwnAdmissionRequest[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!isLive || !profile) {
      setHighlights(null);
      setMyRequests([]);
      return;
    }
    let active = true;
    setLoading(true);
    Promise.all([
      fetchDashboardRoleHighlights({
        institutionId: activeInstitutionId,
        studentUserIds: [profile.id],
      }).catch(() => null),
      fetchMyAdmissionApplications(profile.id).catch(() => []),
    ])
      .then(([res, reqs]) => {
        if (!active) return;
        setHighlights(res);
        setMyRequests(reqs);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [isLive, profile, activeInstitutionId]);

  const pendingRequests = myRequests.filter(
    (r) => r.status === 'submitted' || r.status === 'under_review'
  );
  const rejectedRequests = myRequests.filter((r) => r.status === 'rejected');

  const attendanceValue =
    highlights?.attendanceRatePercent !== null && highlights?.attendanceRatePercent !== undefined
      ? `${highlights.attendanceRatePercent}%`
      : '—';

  return (
    <div className="space-y-6">
      {isLive && profile?.account_status === 'pending' ? (
        <AlertBanner tone="warning" title={authT.profile.verificationPendingTitle}>
          <p>{authT.profile.verificationPendingBody}</p>
        </AlertBanner>
      ) : null}

      {isLive && memberships.some((m) => m.status === 'invited') ? (
        <AlertBanner tone="info">{authT.profile.membershipInvitedNotice}</AlertBanner>
      ) : null}

      {/* Mandatory prominent Choose / Active Institution entry */}
      {isLive ? (
        activeInstitution ? (
          <SurfaceCard className="flex flex-col gap-4 border-[var(--color-border-strong)] sm:flex-row sm:items-center sm:justify-between">
            <div className="flex items-start gap-3">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-[var(--radius-md)] border border-[var(--color-success-border)] bg-[var(--color-success-bg)] text-[var(--color-success)]">
                <Building2 className="h-5 w-5" aria-hidden="true" />
              </div>
              <div className="min-w-0 space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <h2 className="text-base font-bold text-[var(--color-text)] truncate">
                    {activeInstitution.name}
                  </h2>
                  <span className="inline-flex items-center gap-1 rounded-[var(--radius-sm)] border border-[var(--color-success-border)] bg-[var(--color-success-bg)] px-2 py-0.5 text-[11px] font-semibold text-[var(--color-success)]">
                    <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
                    {isNe ? 'प्रमाणित संस्था' : 'Verified Institution'}
                  </span>
                </div>
                <p className="text-xs text-[var(--color-text-secondary)]">
                  <span className="font-mono">{activeInstitution.code}</span> · {activeInstitution.district},{' '}
                  {activeInstitution.province}
                  {enrolledClasses.length > 0 ? ` · ${enrolledClasses.join(', ')}` : ''}
                </p>
              </div>
            </div>
            <AppLink
              to="/dashboard/profile#institution-selection"
              className="inline-flex min-h-[44px] shrink-0 items-center justify-center gap-2 rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-4 text-sm font-semibold text-[var(--color-text)] hover:bg-[var(--color-surface-muted)] transition-colors whitespace-nowrap"
            >
              <span>{isNe ? 'संस्था छान्नुहोस् / परिवर्तन' : 'Choose / Browse Institutions'}</span>
              <ArrowRight className="h-4 w-4 text-[var(--color-text-muted)]" aria-hidden="true" />
            </AppLink>
          </SurfaceCard>
        ) : (
          <SurfaceCard className="space-y-4 border-[var(--color-info-border)] bg-[var(--color-info-bg)]">
            <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
              <div className="flex items-start gap-3">
                <Building2 className="mt-0.5 h-6 w-6 shrink-0 text-[var(--color-info)]" aria-hidden="true" />
                <div className="space-y-1">
                  <h2 className="text-base font-bold text-[var(--color-text)]">
                    {isNe ? 'आफ्नो संस्था चयन गर्नुहोस्' : 'Select Your Institution to Get Started'}
                  </h2>
                  <p className="text-sm text-[var(--color-text-secondary)]">
                    {isNe
                      ? 'सक्रिय विद्यालय वा कलेज छान्नुहोस् र प्रमाणीकरण अनुरोध पेश गर्नुहोस्। स्वीकृति पछि कक्षा, सिकाइ सामग्री (LMS), परीक्षा र शुल्क सुविधा खुल्नेछ।'
                      : 'Browse active schools and campuses, inspect departments and programs, and submit a verification request to unlock classes, LMS courses, exams, and fees.'}
                  </p>
                </div>
              </div>
              <AppLink
                to="/dashboard/profile#institution-selection"
                className="inline-flex min-h-[44px] shrink-0 items-center justify-center gap-2 rounded-[var(--radius-md)] bg-[var(--color-primary)] px-5 text-sm font-semibold text-[var(--color-primary-contrast)] hover:opacity-95 transition-opacity whitespace-nowrap"
              >
                <span>{isNe ? 'संस्था छान्नुहोस्' : 'Choose Institution'}</span>
                <ArrowRight className="h-4 w-4" aria-hidden="true" />
              </AppLink>
            </div>
          </SurfaceCard>
        )
      ) : null}

      {isLive && pendingRequests.length > 0 ? (
        <AlertBanner
          tone="info"
          title={
            isNe
              ? `${pendingRequests.length} संस्था प्रमाणीकरण अनुरोध समीक्षाधीन छ`
              : `${pendingRequests.length} Institution Verification Request${pendingRequests.length > 1 ? 's' : ''} Pending Review`
          }
        >
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span>
              {isNe
                ? 'प्रशासनले तपाईंको विवरण जाँच गरेपछि स्वीकृति वा निर्देशन सहित सूचना प्राप्त हुनेछ।'
                : 'An institution administrator is reviewing your details. You will be notified as soon as a decision is recorded.'}
            </span>
            <AppLink
              to="/dashboard/profile#institution-selection"
              className="text-sm font-semibold text-[var(--color-primary)] hover:underline whitespace-nowrap"
            >
              {isNe ? 'स्थिति हेर्नुहोस् →' : 'Track status →'}
            </AppLink>
          </div>
        </AlertBanner>
      ) : isLive && !activeInstitution && rejectedRequests.length > 0 ? (
        <AlertBanner
          tone="warning"
          title={isNe ? 'पछिल्लो प्रमाणीकरण अनुरोध अस्वीकृत भएको छ' : 'Previous Verification Request Declined'}
        >
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span>
              {isNe
                ? 'प्रशासनको टिप्पणी हेरेर पुनः अनुरोध पेश गर्नुहोस् वा अर्को सक्रिय संस्था चयन गर्नुहोस्।'
                : 'Review the administrator feedback note and either resubmit or select another active institution.'}
            </span>
            <AppLink
              to="/dashboard/profile#institution-selection"
              className="inline-flex items-center gap-1 text-sm font-semibold text-[var(--color-primary)] hover:underline whitespace-nowrap"
            >
              <Clock className="h-3.5 w-3.5" aria-hidden="true" />
              {isNe ? 'विवरण हेर्नुहोस् →' : 'Review details →'}
            </AppLink>
          </div>
        </AlertBanner>
      ) : null}

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <MetricStatCard
          label={workspaceT.dashboards.metrics.enrolledClasses}
          value={isLive ? enrolledClasses.length : '—'}
          icon={GraduationCap}
        />
        <MetricStatCard
          label={workspaceT.dashboards.metrics.assignedSubjects}
          value={isLive ? subjects.length : '—'}
          icon={BookOpen}
        />
        <MetricStatCard
          label={workspaceT.dashboards.metrics.attendanceRate}
          value={attendanceValue}
          hint={
            highlights && highlights.attendanceTotal > 0
              ? `${highlights.attendanceTotal} ${isNe ? 'अभिलेख' : 'records'}`
              : workspaceT.common.liveRecordsLabel
          }
          icon={Calendar}
        />
        <MetricStatCard
          label={workspaceT.dashboards.metrics.upcomingExams}
          value={isLive && highlights ? String(highlights.upcomingExams.length) : '—'}
          hint={loading ? (isNe ? 'लोड हुँदैछ...' : 'Loading...') : workspaceT.common.liveRecordsLabel}
          icon={ClipboardList}
        />
      </div>

      <QuickActionLinks
        title={workspaceT.dashboards.quickActionsTitle}
        items={[
          {
            label: isNe ? 'संस्था छान्नुहोस्' : 'Choose Institution',
            to: '/dashboard/profile#institution-selection',
          },
          { label: isNe ? 'परीक्षा र नतिजा' : 'Exams & Results', to: '/dashboard/exams' },
          { label: isNe ? 'आर्थिक तथा शुल्क' : 'Finance & Fees', to: '/dashboard/finance' },
          { label: isNe ? 'सञ्चार र सूचना' : 'Communication', to: '/dashboard/communication' },
          { label: isNe ? 'सिकाइ प्रणाली' : 'Learning (LMS)', to: '/dashboard/lms' },
          { label: isNe ? 'शैक्षिक व्यवस्थापन' : 'Academics', to: '/dashboard/academics' },
          { label: workspaceT.dashboards.actions.openProfile, to: '/dashboard/profile' },
          { label: workspaceT.dashboards.actions.openSettings, to: '/dashboard/settings' },
        ]}
      />

      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        <SurfaceCard className="space-y-2">
          <h3 className="text-base font-bold text-[var(--color-text)] border-b border-[var(--color-border)] pb-3">
            {workspaceT.dashboards.sections.assignments}
          </h3>
          {highlights && highlights.assignmentsDue.length > 0 ? (
            <ul className="divide-y divide-[var(--color-border)] text-sm">
              {highlights.assignmentsDue.map((item) => (
                <li key={item.id} className="flex items-center justify-between gap-2 py-2">
                  <span className="font-medium text-[var(--color-text)] truncate">{item.title}</span>
                  <span className="text-xs text-[var(--color-text-muted)] shrink-0">
                    {item.due_at ? item.due_at.slice(0, 10) : '—'}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-[var(--color-text-muted)]">
              {workspaceT.dashboards.emptyStates.noAssignments}
            </p>
          )}
        </SurfaceCard>
        <SurfaceCard className="space-y-2">
          <h3 className="text-base font-bold text-[var(--color-text)] border-b border-[var(--color-border)] pb-3">
            {workspaceT.dashboards.sections.results}
          </h3>
          {highlights && highlights.publishedResults.length > 0 ? (
            <ul className="divide-y divide-[var(--color-border)] text-sm">
              {highlights.publishedResults.map((res) => (
                <li key={res.id} className="flex items-center justify-between gap-2 py-2">
                  <span className="font-medium text-[var(--color-text)]">
                    {res.overall_grade ? `${res.overall_grade} · ` : ''}
                    {res.percentage}%
                  </span>
                  <span className="text-xs text-[var(--color-text-muted)]">
                    {res.gpa !== null ? `GPA ${res.gpa}` : res.result_status}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-[var(--color-text-muted)]">
              {workspaceT.dashboards.emptyStates.noResults}
            </p>
          )}
        </SurfaceCard>
        <SurfaceCard className="space-y-2">
          <h3 className="text-base font-bold text-[var(--color-text)] border-b border-[var(--color-border)] pb-3">
            {workspaceT.dashboards.sections.examOverview}
          </h3>
          {highlights && highlights.upcomingExams.length > 0 ? (
            <ul className="divide-y divide-[var(--color-border)] text-sm">
              {highlights.upcomingExams.map((exam) => (
                <li key={exam.id} className="flex items-center justify-between gap-2 py-2">
                  <span className="font-medium text-[var(--color-text)] truncate">{exam.name}</span>
                  <span className="text-xs text-[var(--color-text-muted)] shrink-0">
                    {exam.start_date ?? exam.status}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-[var(--color-text-muted)]">
              {workspaceT.dashboards.emptyStates.noExams}
            </p>
          )}
        </SurfaceCard>
        <SurfaceCard className="space-y-2">
          <h3 className="text-base font-bold text-[var(--color-text)] border-b border-[var(--color-border)] pb-3">
            {workspaceT.dashboards.sections.notices}
          </h3>
          {highlights && highlights.recentNotices.length > 0 ? (
            <ul className="divide-y divide-[var(--color-border)] text-sm">
              {highlights.recentNotices.map((notice) => (
                <li key={notice.id} className="flex items-center justify-between gap-2 py-2">
                  <span className="font-medium text-[var(--color-text)] truncate">{notice.title}</span>
                  <span className="text-xs text-[var(--color-text-muted)] shrink-0">
                    {notice.published_at ? notice.published_at.slice(0, 10) : notice.priority}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-[var(--color-text-muted)]">
              {workspaceT.dashboards.emptyStates.noNotices}
            </p>
          )}
        </SurfaceCard>
      </div>
    </div>
  );
}
