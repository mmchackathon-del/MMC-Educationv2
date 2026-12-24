// Module imports and dependencies.
import { useCallback, useEffect, useState } from 'react';
import { Plus, Search } from 'lucide-react';
import {
  AlertBanner,
  AppLink,
  Button,
  SectionHeading,
  SurfaceCard,
} from '../components';
import { PaginationBar } from '../components/dashboard';
import {
  getInstitutionTypeLabel,
  getProvinceLabel,
  INSTITUTION_TYPE_OPTIONS,
  NEPAL_PROVINCES,
} from '../config/nepal';
import { InstitutionForm } from '../features/institutions/InstitutionForm';
import { useActiveInstitution } from '../hooks/useActiveInstitution';
import { useAuth } from '../hooks/useAuth';
import { useLanguage } from '../hooks/useLanguage';
import { getWorkspaceTranslations } from '../locales/workspace';
import {
  createInstitution,
  fetchInstitutionsPage,
  setInstitutionActiveStatus,
} from '../services/institution';
import type {
  InstitutionDetailRecord,
  InstitutionFormPayload,
  InstitutionType,
} from '../types';
import { sanitizeSupabaseActionError } from '../utils/adminControls';
import { isVerifiedSuperAdmin } from '../utils/rbac';

/**
 * Module constant for page size.
 */
const PAGE_SIZE = 10;

/**
 * Paginated institution registry with filtering, registration (super_admin), and status controls.
 */
export function InstitutionsManagePage() {
  // Shared hooks for language, auth, active institution.
  const { language } = useLanguage();
  const { configured, status, profile } = useAuth();
  const { refreshInstitutions } = useActiveInstitution();
  const workspaceT = getWorkspaceTranslations(language);

  const isSuperAdmin = isVerifiedSuperAdmin(profile);
  // Component state for items, total count, page, search, province, and 6 more.
  const [items, setItems] = useState<InstitutionDetailRecord[]>([]);
  const [totalCount, setTotalCount] = useState(0);
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState('');
  const [province, setProvince] = useState('all');
  const [typeFilter, setTypeFilter] = useState<InstitutionType | 'all'>('all');
  const [statusFilter, setStatusFilter] = useState<'all' | 'active' | 'inactive'>('all');
  const [loading, setLoading] = useState(false);
  const [loadFailed, setLoadFailed] = useState(false);
  const [showCreateForm, setShowCreateForm] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [busyInstitutionId, setBusyInstitutionId] = useState<string | null>(null);
  const [pendingToggle, setPendingToggle] = useState<InstitutionDetailRecord | null>(null);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'error'; text: string } | null>(null);

  // Memoized callback for load page.
  const loadPage = useCallback(async () => {
    if (!configured || status !== 'authenticated') {
      setItems([]);
      setTotalCount(0);
      return;
    }
    setLoading(true);
    setLoadFailed(false);
    try {
      const result = await fetchInstitutionsPage({
        page,
        pageSize: PAGE_SIZE,
        search,
        province,
        type: typeFilter,
        status: statusFilter,
      });
      setItems(result.items);
      setTotalCount(result.totalCount);
    } catch (err) {
      setLoadFailed(true);
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setLoading(false);
    }
  }, [configured, status, page, search, province, typeFilter, statusFilter, language]);

  // Load asynchronous data when dependencies change.
  useEffect(() => {
    void loadPage();
  }, [loadPage]);

  // Handles create event asynchronously.
  const handleCreate = async (payload: InstitutionFormPayload) => {
    setFeedback(null);
    setSubmitting(true);
    try {
      await createInstitution(payload);
      setShowCreateForm(false);
      setFeedback({ tone: 'success', text: workspaceT.institutions.createSuccess });
      await Promise.all([loadPage(), refreshInstitutions()]);
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setSubmitting(false);
    }
  };

  // Handles toggle active event asynchronously.
  const commitToggleActive = async (record: InstitutionDetailRecord) => {
    setFeedback(null);
    setBusyInstitutionId(record.id);
    try {
      await setInstitutionActiveStatus(record.id, !record.is_active);
      setFeedback({ tone: 'success', text: workspaceT.institutions.toggleSuccess });
      await Promise.all([loadPage(), refreshInstitutions()]);
    } catch (err) {
      setFeedback({ tone: 'error', text: sanitizeSupabaseActionError(err, language) });
    } finally {
      setBusyInstitutionId(null);
    }
  };

  const handleToggleActive = (record: InstitutionDetailRecord) => {
    setFeedback(null);
    setPendingToggle(record);
  };

  const hasActiveFilters =
    search.trim() !== '' || province !== 'all' || typeFilter !== 'all' || statusFilter !== 'all';

  const resetFilters = () => {
    setSearch('');
    setProvince('all');
    setTypeFilter('all');
    setStatusFilter('all');
    setPage(1);
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <SectionHeading
          as="h1"
          title={workspaceT.institutions.title}
          subtitle={workspaceT.institutions.subtitle}
        />
        {isSuperAdmin && configured ? (
          <Button
            type="button"
            onClick={() => setShowCreateForm((prev) => !prev)}
            className="whitespace-nowrap shrink-0"
          >
            <Plus className="h-4 w-4 mr-1.5" aria-hidden="true" />
            {workspaceT.institutions.registerButton}
          </Button>
        ) : null}
      </div>

      {!isSuperAdmin ? (
        <AlertBanner tone="info">{workspaceT.institutions.superAdminOnlyNotice}</AlertBanner>
      ) : null}

      {feedback ? (
        <AlertBanner tone={feedback.tone}>
          <div className="flex flex-wrap items-center justify-between gap-3">
            <span>{feedback.text}</span>
            {loadFailed ? (
              <Button type="button" size="sm" variant="outline" onClick={() => void loadPage()}>
                {workspaceT.common.retry}
              </Button>
            ) : null}
          </div>
        </AlertBanner>
      ) : null}

      {pendingToggle ? (
        <AlertBanner tone="warning">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <p>
              <strong>{pendingToggle.name}:</strong>{' '}
              {pendingToggle.is_active
                ? workspaceT.institutions.confirmDeactivate
                : workspaceT.institutions.confirmActivate}
            </p>
            <div className="flex flex-wrap gap-2">
              <Button
                type="button"
                size="sm"
                onClick={() => {
                  const target = pendingToggle;
                  setPendingToggle(null);
                  void commitToggleActive(target);
                }}
              >
                {workspaceT.common.confirm}
              </Button>
              <Button
                type="button"
                size="sm"
                variant="outline"
                onClick={() => setPendingToggle(null)}
              >
                {workspaceT.common.cancel}
              </Button>
            </div>
          </div>
        </AlertBanner>
      ) : null}

      {showCreateForm && isSuperAdmin ? (
        <SurfaceCard className="space-y-4">
          <div className="space-y-1 border-b border-[var(--color-border)] pb-3">
            <h2 className="text-lg font-bold text-[var(--color-text)]">
              {workspaceT.institutions.registerTitle}
            </h2>
            <p className="text-sm text-[var(--color-text-secondary)]">
              {workspaceT.institutions.registerSubtitle}
            </p>
          </div>
          <InstitutionForm
            mode="create"
            submitting={submitting}
            onSubmit={handleCreate}
            onCancel={() => setShowCreateForm(false)}
          />
        </SurfaceCard>
      ) : null}

      <SurfaceCard className="p-0 overflow-hidden">
        <div className="flex flex-col gap-3 border-b border-[var(--color-border)] p-5 lg:flex-row lg:items-center lg:justify-between">
          <div className="relative flex-1 max-w-sm">
            <Search
              className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-[var(--color-text-muted)]"
              aria-hidden="true"
            />
            <input
              type="search"
              value={search}
              onChange={(e) => {
                setSearch(e.target.value);
                setPage(1);
              }}
              placeholder={workspaceT.institutions.searchPlaceholder}
              aria-label={workspaceT.institutions.searchPlaceholder}
              className="min-h-[44px] w-full rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] pl-9 pr-3.5 text-sm text-[var(--color-text)]"
            />
          </div>

          <div className="flex flex-wrap gap-2">
            <select
              aria-label={workspaceT.institutions.allProvinces}
              value={province}
              onChange={(e) => {
                setProvince(e.target.value);
                setPage(1);
              }}
              className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
            >
              <option value="all">{workspaceT.institutions.allProvinces}</option>
              {NEPAL_PROVINCES.map((p) => (
                <option key={p.value} value={p.value}>
                  {language === 'ne' ? p.labelNe : p.labelEn}
                </option>
              ))}
            </select>

            <select
              aria-label={workspaceT.institutions.allTypes}
              value={typeFilter}
              onChange={(e) => {
                setTypeFilter(e.target.value as InstitutionType | 'all');
                setPage(1);
              }}
              className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
            >
              <option value="all">{workspaceT.institutions.allTypes}</option>
              {INSTITUTION_TYPE_OPTIONS.map((t) => (
                <option key={t.value} value={t.value}>
                  {language === 'ne' ? t.labelNe : t.labelEn}
                </option>
              ))}
            </select>

            <select
              aria-label={workspaceT.institutions.allStatuses}
              value={statusFilter}
              onChange={(e) => {
                setStatusFilter(e.target.value as 'all' | 'active' | 'inactive');
                setPage(1);
              }}
              className="min-h-[44px] rounded-[var(--radius-md)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-sm text-[var(--color-text)] cursor-pointer"
            >
              <option value="all">{workspaceT.institutions.allStatuses}</option>
              <option value="active">{workspaceT.common.active}</option>
              <option value="inactive">{workspaceT.common.inactive}</option>
            </select>

            {hasActiveFilters ? (
              <Button type="button" variant="outline" size="sm" onClick={resetFilters}>
                {workspaceT.common.resetFilters}
              </Button>
            ) : null}
          </div>
        </div>

        {loading ? (
          <div className="p-8 text-sm text-[var(--color-text-secondary)]">{workspaceT.common.loading}</div>
        ) : items.length === 0 ? (
          <div className="px-6 py-12 text-center space-y-3">
            <p className="text-sm font-semibold text-[var(--color-text)]">
              {workspaceT.institutions.emptyTitle}
            </p>
            <p className="text-sm text-[var(--color-text-secondary)]">
              {workspaceT.institutions.emptyBody}
            </p>
            {hasActiveFilters ? (
              <div>
                <Button type="button" variant="outline" size="sm" onClick={resetFilters}>
                  {workspaceT.common.resetFilters}
                </Button>
              </div>
            ) : null}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse text-sm">
              <thead>
                <tr className="border-b border-[var(--color-border)] bg-[var(--color-surface-muted)] text-xs font-semibold text-[var(--color-text-secondary)]">
                  <th className="px-5 py-3.5">{workspaceT.institutions.table.name}</th>
                  <th className="px-5 py-3.5">{workspaceT.institutions.table.code}</th>
                  <th className="px-5 py-3.5">{workspaceT.institutions.table.type}</th>
                  <th className="px-5 py-3.5">{workspaceT.institutions.table.location}</th>
                  <th className="px-5 py-3.5">{workspaceT.institutions.table.status}</th>
                  <th className="px-5 py-3.5 text-right">{workspaceT.institutions.table.actions}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[var(--color-border)]">
                {items.map((record) => (
                  <tr key={record.id} className="hover:bg-[var(--color-surface-inset)]">
                    <td className="px-5 py-3.5 font-semibold text-[var(--color-text)]">
                      {record.name}
                    </td>
                    <td className="px-5 py-3.5 font-mono text-xs text-[var(--color-text-secondary)]">
                      {record.code}
                    </td>
                    <td className="px-5 py-3.5 text-xs text-[var(--color-text-secondary)]">
                      {getInstitutionTypeLabel(record.institution_type, language)}
                    </td>
                    <td className="px-5 py-3.5 text-xs text-[var(--color-text-secondary)]">
                      {record.district}, {getProvinceLabel(record.province, language)}
                    </td>
                    <td className="px-5 py-3.5 text-xs font-semibold">
                      <span
                        className={
                          record.is_active
                            ? 'text-[var(--color-success)]'
                            : 'text-[var(--color-text-muted)]'
                        }
                      >
                        {record.is_active ? workspaceT.common.active : workspaceT.common.inactive}
                      </span>
                    </td>
                    <td className="px-5 py-3.5 text-right whitespace-nowrap">
                      <div className="inline-flex items-center gap-2">
                        <AppLink
                          to={`/dashboard/institutions/detail?id=${encodeURIComponent(record.id)}`}
                          className="inline-flex min-h-[44px] items-center rounded-[var(--radius-sm)] border border-[var(--color-border-strong)] px-3 text-xs font-medium text-[var(--color-text)] hover:bg-[var(--color-surface-muted)]"
                        >
                          {workspaceT.common.manage}
                        </AppLink>
                        {isSuperAdmin ? (
                          <button
                            type="button"
                            disabled={busyInstitutionId === record.id}
                            onClick={() => handleToggleActive(record)}
                            className="inline-flex min-h-[44px] items-center rounded-[var(--radius-sm)] border border-[var(--color-border)] px-3 text-xs font-medium text-[var(--color-text-secondary)] hover:bg-[var(--color-surface-muted)] cursor-pointer disabled:opacity-60 disabled:cursor-not-allowed"
                          >
                            {record.is_active
                              ? workspaceT.institutions.deactivate
                              : workspaceT.institutions.activate}
                          </button>
                        ) : null}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        <PaginationBar
          totalCount={totalCount}
          page={page}
          pageSize={PAGE_SIZE}
          onPageChange={setPage}
        />
      </SurfaceCard>
    </div>
  );
}

// Default export for direct or lazy route imports.
export default InstitutionsManagePage;
