// Module imports and dependencies.
import { useMemo, useState, type FormEvent } from 'react';
import { ExternalLink, Megaphone, RefreshCw, Trash2 } from 'lucide-react';
import {
  AlertBanner,
  Button,
  SelectInput,
  SurfaceCard,
  TextAreaInput,
  TextInput,
} from '../../components';
import { useLanguage } from '../../hooks/useLanguage';
import { getFinanceCommTranslations } from '../../locales/financeComm';
import type { AcademicClassDetailRecord } from '../../services/academics';
import { createNotice, deleteNotice } from '../../services/communication';
import type {
  NoticeAudience,
  NoticePriority,
  NoticeRecord,
  NoticeStatus,
} from '../../types';
import { sanitizeSupabaseActionError } from '../../utils/adminControls';
import {
  filterNoticesList,
  isSafeAttachmentUrl,
  parseScheduledForIso,
} from '../../utils/communication';

/**
 * Props contract for NoticesPanel.
 */
interface NoticesPanelProps {
  institutionId: string | null;
  currentUserId: string | null;
  canPublish: boolean;
  isConfigured: boolean;
  notices: NoticeRecord[];
  classes: AcademicClassDetailRecord[];
  loading?: boolean;
  noticesError?: string | null;
  onRefresh: () => Promise<void>;
}

/**
 * Style class lookup for priority style.
 */
const PRIORITY_STYLE: Record<NoticePriority, string> = {
  low: 'bg-[var(--color-surface-muted)] text-[var(--color-text-secondary)] border-[var(--color-border)]',
  normal: 'bg-[var(--color-info-bg)] text-[var(--color-info)] border-[var(--color-info-border)]',
  high: 'bg-[var(--color-warning-bg)] text-[var(--color-warning)] border-[var(--color-warning-border)]',
  urgent: 'bg-[var(--color-error-bg)] text-[var(--color-error)] border-[var(--color-error-border)]',
};

/**
 * Supports publishing, scheduling, filtering, and reading audience-targeted notices.
 */
export function NoticesPanel({
  institutionId,
  currentUserId,
  canPublish,
  isConfigured,
  notices,
  classes,
  loading = false,
  noticesError = null,
  onRefresh,
}: NoticesPanelProps) {
  // Shared hooks for language.
  const { language } = useLanguage();
  const financeCommT = getFinanceCommTranslations(language);

  // Component state for title, body, audience, target class id, priority, and delete confirmation.
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [audience, setAudience] = useState<NoticeAudience>('institution_all');
  const [targetClassId, setTargetClassId] = useState('');
  const [priority, setPriority] = useState<NoticePriority>('normal');
  const [scheduledFor, setScheduledFor] = useState('');
  const [attachmentName, setAttachmentName] = useState('');
  const [attachmentUrl, setAttachmentUrl] = useState('');
  const [searchQuery, setSearchQuery] = useState('');
  const [audienceFilter, setAudienceFilter] = useState<NoticeAudience | 'all'>('all');
  const [submitting, setSubmitting] = useState(false);
  const [pendingDeleteId, setPendingDeleteId] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<{ tone: 'success' | 'error'; message: string } | null>(
    null
  );

  const safeNotices = useMemo(
    () =>
      Array.isArray(notices)
        ? notices.filter((n): n is NoticeRecord => Boolean(n && typeof n === 'object' && n.id))
        : [],
    [notices]
  );
  const safeClasses = useMemo(
    () =>
      Array.isArray(classes)
        ? classes.filter((c): c is AcademicClassDetailRecord => Boolean(c && typeof c === 'object' && c.id))
        : [],
    [classes]
  );

  // Memoize filtered across renders.
  const filtered = useMemo(
    () => filterNoticesList(safeNotices, searchQuery, audienceFilter),
    [safeNotices, searchQuery, audienceFilter]
  );

  const hasActiveFilters = searchQuery.trim().length > 0 || audienceFilter !== 'all';

  // Submits notice asynchronously.
  const submitNotice = async (nextStatus: NoticeStatus) => {
    if (!institutionId || !canPublish) return;
    setSubmitting(true);
    setFeedback(null);
    try {
      await createNotice({
        institution_id: institutionId,
        title,
        body,
        audience,
        target_class_id: audience === 'class_specific' ? targetClassId || null : null,
        status: nextStatus,
        priority,
        scheduled_for: nextStatus === 'scheduled' ? parseScheduledForIso(scheduledFor) : null,
        attachment_name: attachmentName || null,
        attachment_url: attachmentUrl || null,
        created_by: currentUserId,
      });
      setTitle('');
      setBody('');
      setAttachmentName('');
      setAttachmentUrl('');
      setScheduledFor('');
      setFeedback({ tone: 'success', message: financeCommT.common.savedNotice });
      await onRefresh();
    } catch (err) {
      setFeedback({
        tone: 'error',
        message: sanitizeSupabaseActionError(err, language),
      });
    } finally {
      setSubmitting(false);
    }
  };

  // Handles form submit event.
  const handleFormSubmit = (e: FormEvent) => {
    e.preventDefault();
    void submitNotice(scheduledFor ? 'scheduled' : 'published');
  };

  // Handles confirmed delete event asynchronously.
  const handleConfirmDelete = async (id: string) => {
    setSubmitting(true);
    setFeedback(null);
    try {
      await deleteNotice(id);
      setPendingDeleteId(null);
      await onRefresh();
    } catch (err) {
      setFeedback({
        tone: 'error',
        message: sanitizeSupabaseActionError(err, language),
      });
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6">
      {noticesError ? (
        <AlertBanner tone="error">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <span>{noticesError || financeCommT.communication.notices.loadError}</span>
            <Button type="button" variant="outline" size="sm" onClick={() => void onRefresh()}>
              <RefreshCw className="mr-1.5 h-4 w-4" aria-hidden="true" />
              {financeCommT.common.retry}
            </Button>
          </div>
        </AlertBanner>
      ) : null}

      {feedback ? <AlertBanner tone={feedback.tone}>{feedback.message}</AlertBanner> : null}

      {canPublish && isConfigured && institutionId ? (
        <SurfaceCard className="space-y-4">
          <h2 className="text-base font-bold text-[var(--color-text)]">
            {financeCommT.communication.notices.createTitle}
          </h2>
          <form onSubmit={handleFormSubmit} className="space-y-4">
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
              <TextInput
                id="notice-title"
                required
                label={financeCommT.communication.notices.titleLabel}
                placeholder={financeCommT.communication.notices.titlePlaceholder}
                value={title}
                onChange={(e) => setTitle(e.target.value)}
              />
              <SelectInput
                id="notice-audience"
                label={financeCommT.communication.notices.audienceLabel}
                value={audience}
                onChange={(e) => setAudience(e.target.value as NoticeAudience)}
                options={(Object.keys(financeCommT.communication.audiences) as NoticeAudience[]).map((k) => ({
                  value: k,
                  label: financeCommT.communication.audiences[k],
                }))}
              />
              <SelectInput
                id="notice-priority"
                label={financeCommT.communication.notices.priorityLabel}
                value={priority}
                onChange={(e) => setPriority(e.target.value as NoticePriority)}
                options={(Object.keys(financeCommT.communication.priorities) as NoticePriority[]).map((k) => ({
                  value: k,
                  label: financeCommT.communication.priorities[k],
                }))}
              />
              {audience === 'class_specific' ? (
                <SelectInput
                  id="notice-class"
                  required
                  label={financeCommT.communication.notices.classLabel}
                  value={targetClassId}
                  onChange={(e) => setTargetClassId(e.target.value)}
                  options={[
                    { value: '', label: financeCommT.communication.notices.classLabel },
                    ...safeClasses.map((c) => ({ value: c.id, label: c.name || c.id })),
                  ]}
                />
              ) : null}
              <TextInput
                id="notice-schedule"
                type="datetime-local"
                label={financeCommT.communication.notices.scheduleLabel}
                value={scheduledFor}
                onChange={(e) => setScheduledFor(e.target.value)}
              />
              <TextInput
                id="notice-attachment-name"
                label={financeCommT.communication.notices.attachmentNameLabel}
                value={attachmentName}
                onChange={(e) => setAttachmentName(e.target.value)}
              />
              <TextInput
                id="notice-attachment-url"
                type="url"
                label={financeCommT.communication.notices.attachmentUrlLabel}
                placeholder="https://"
                value={attachmentUrl}
                onChange={(e) => setAttachmentUrl(e.target.value)}
              />
            </div>

            <TextAreaInput
              id="notice-body"
              required
              rows={3}
              label={financeCommT.communication.notices.bodyLabel}
              placeholder={financeCommT.communication.notices.bodyPlaceholder}
              value={body}
              onChange={(e) => setBody(e.target.value)}
            />

            <div className="flex flex-wrap justify-end gap-2">
              <Button
                type="button"
                variant="outline"
                disabled={submitting}
                onClick={() => void submitNotice('draft')}
              >
                {financeCommT.communication.notices.draftButton}
              </Button>
              {scheduledFor ? (
                <Button type="submit" disabled={submitting}>
                  {financeCommT.communication.notices.scheduleButton}
                </Button>
              ) : (
                <Button type="submit" disabled={submitting}>
                  {financeCommT.communication.notices.publishButton}
                </Button>
              )}
            </div>
          </form>
        </SurfaceCard>
      ) : null}

      <SurfaceCard className="space-y-4">
        <div className="space-y-3 border-b border-[var(--color-border)] pb-4">
          <h2 className="text-base font-bold text-[var(--color-text)]">
            {financeCommT.communication.notices.heading}
          </h2>
          <div className="grid w-full gap-3 sm:grid-cols-[minmax(240px,1fr)_220px]">
            <TextInput
              id="notice-search"
              label={financeCommT.common.search}
              placeholder={financeCommT.communication.notices.filterSearchPlaceholder}
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
            />
            <SelectInput
              id="notice-audience-filter"
              label={financeCommT.communication.notices.audienceLabel}
              value={audienceFilter}
              onChange={(e) => setAudienceFilter(e.target.value as NoticeAudience | 'all')}
              options={[
                { value: 'all', label: financeCommT.common.all },
                ...(Object.keys(financeCommT.communication.audiences) as NoticeAudience[]).map((k) => ({
                  value: k,
                  label: financeCommT.communication.audiences[k],
                })),
              ]}
            />
          </div>
        </div>

        {loading && safeNotices.length === 0 ? (
          <p className="py-10 text-center text-sm text-[var(--color-text-muted)]">
            {financeCommT.common.loading}
          </p>
        ) : filtered.length === 0 ? (
          <div className="flex flex-col items-center justify-center py-10 text-center space-y-3">
            <Megaphone className="h-8 w-8 text-[var(--color-text-muted)]" aria-hidden="true" />
            <p className="text-sm font-semibold text-[var(--color-text)]">
              {hasActiveFilters
                ? financeCommT.communication.notices.emptyFiltered
                : financeCommT.communication.notices.emptyTitle}
            </p>
            {hasActiveFilters ? (
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => {
                  setSearchQuery('');
                  setAudienceFilter('all');
                }}
              >
                {financeCommT.common.resetFilters}
              </Button>
            ) : !isConfigured ? (
              <p className="text-xs text-[var(--color-text-muted)] max-w-md">
                {financeCommT.common.connectPrompt}
              </p>
            ) : null}
          </div>
        ) : (
          <ul className="space-y-3">
            {filtered.map((notice) => {
              const confirmingDelete = pendingDeleteId === notice.id;
              return (
                <li
                  key={notice.id}
                  className="rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface-inset)] p-4 space-y-2"
                >
                  <div className="flex flex-wrap items-start justify-between gap-2">
                    <div className="space-y-1">
                      <h3 className="text-sm font-bold text-[var(--color-text)]">{notice.title ?? ''}</h3>
                      <div className="flex flex-wrap items-center gap-2 text-xs text-[var(--color-text-muted)]">
                        <span>
                          {financeCommT.communication.audiences[notice.audience] ?? notice.audience}
                        </span>
                        <span>·</span>
                        <span>
                          {financeCommT.communication.noticeStatuses[notice.status] ?? notice.status}
                        </span>
                        <span>·</span>
                        <span
                          className={`rounded-[var(--radius-sm)] border px-2 py-0.5 font-semibold ${PRIORITY_STYLE[notice.priority] ?? PRIORITY_STYLE.normal}`}
                        >
                          {financeCommT.communication.priorities[notice.priority] ?? notice.priority}
                        </span>
                      </div>
                    </div>
                    {canPublish ? (
                      confirmingDelete ? (
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="text-xs font-medium text-[var(--color-error)]">
                            {financeCommT.communication.notices.deleteConfirm}
                          </span>
                          <Button
                            type="button"
                            size="sm"
                            disabled={submitting}
                            onClick={() => void handleConfirmDelete(notice.id)}
                          >
                            {financeCommT.communication.notices.confirmDeleteButton}
                          </Button>
                          <Button
                            type="button"
                            variant="outline"
                            size="sm"
                            disabled={submitting}
                            onClick={() => setPendingDeleteId(null)}
                          >
                            {financeCommT.common.cancel}
                          </Button>
                        </div>
                      ) : (
                        <button
                          type="button"
                          aria-label={financeCommT.common.delete}
                          disabled={submitting}
                          onClick={() => setPendingDeleteId(notice.id)}
                          className="inline-flex h-[44px] w-[44px] items-center justify-center rounded-[var(--radius-md)] border border-[var(--color-border)] text-[var(--color-text-muted)] hover:bg-[var(--color-error-bg)] hover:text-[var(--color-error)] cursor-pointer"
                        >
                          <Trash2 className="h-4 w-4" aria-hidden="true" />
                        </button>
                      )
                    ) : null}
                  </div>
                  <p className="text-sm text-[var(--color-text-secondary)] whitespace-pre-line">
                    {notice.body ?? ''}
                  </p>
                  {notice.attachment_url && isSafeAttachmentUrl(notice.attachment_url) ? (
                    <a
                      href={notice.attachment_url}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-flex min-h-[44px] items-center gap-1.5 text-sm font-semibold text-[var(--color-primary)] hover:underline"
                    >
                      <span>{notice.attachment_name || financeCommT.communication.notices.openAttachment}</span>
                      <ExternalLink className="h-4 w-4" aria-hidden="true" />
                    </a>
                  ) : null}
                </li>
              );
            })}
          </ul>
        )}
      </SurfaceCard>
    </div>
  );
}
