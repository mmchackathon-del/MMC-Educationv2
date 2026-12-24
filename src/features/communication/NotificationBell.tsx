// Module imports and dependencies.
import { useEffect, useRef, useState } from 'react';
import { ArrowRight, Bell, Check, CheckCheck, RefreshCw } from 'lucide-react';
import { AppLink } from '../../components';
import { useLanguage } from '../../hooks/useLanguage';
import { useNotifications } from '../../hooks/useNotifications';
import { useRouter } from '../../hooks/useRouter';
import { getFinanceCommTranslations } from '../../locales/financeComm';
import type { NotificationRecord } from '../../types';
import { formatMessageTimestamp, isSafeAttachmentUrl } from '../../utils/communication';

const MAX_PREVIEW_NOTIFICATIONS = 6;

/**
 * Header notification bell opening a floating popover of recent alerts
 * with quick mark-read actions and a footer link to the full Notifications tab.
 */
export function NotificationBell() {
  const { language } = useLanguage();
  const { navigate } = useRouter();
  const financeCommT = getFinanceCommTranslations(language);
  const { items, unreadCount, loading, error, refresh, markRead, markAllRead } = useNotifications();
  const [open, setOpen] = useState(false);

  const containerRef = useRef<HTMLDivElement>(null);
  const buttonRef = useRef<HTMLButtonElement>(null);

  const safeItems = Array.isArray(items)
    ? items.filter((item): item is NotificationRecord => Boolean(item && item.id))
    : [];
  const previewItems = safeItems.slice(0, MAX_PREVIEW_NOTIFICATIONS);

  // Close popover on outside click or Escape key (restoring focus to trigger button).
  useEffect(() => {
    if (!open) return undefined;

    const handlePointerDown = (event: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(event.target as Node)) {
        setOpen(false);
      }
    };

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setOpen(false);
        buttonRef.current?.focus();
      }
    };

    document.addEventListener('mousedown', handlePointerDown);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('mousedown', handlePointerDown);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [open]);

  const handleToggle = () => {
    setOpen((prev) => {
      const next = !prev;
      if (next && safeItems.length === 0 && !loading) {
        void refresh();
      }
      return next;
    });
  };

  const handleItemActivate = (item: NotificationRecord) => {
    if (!item.read_at) {
      void markRead(item.id);
    }
    setOpen(false);
    if (item.action_url && isSafeAttachmentUrl(item.action_url)) {
      if (item.action_url.startsWith('/') && !item.action_url.startsWith('//')) {
        navigate(item.action_url);
      }
    }
  };

  const bellAriaLabel =
    unreadCount > 0
      ? `${financeCommT.communication.notifications.bellLabel} (${unreadCount})`
      : financeCommT.communication.notifications.bellLabel;

  return (
    <div className="relative shrink-0" ref={containerRef}>
      <button
        ref={buttonRef}
        type="button"
        onClick={handleToggle}
        aria-expanded={open}
        aria-haspopup="dialog"
        aria-label={open ? financeCommT.communication.notifications.closeLabel : bellAriaLabel}
        className={[
          'relative inline-flex h-[44px] w-[44px] items-center justify-center rounded-[var(--radius-md)] border bg-[var(--color-surface)] text-[var(--color-text)] hover:bg-[var(--color-surface-muted)] cursor-pointer transition-colors',
          open ? 'border-[var(--color-primary)] bg-[var(--color-surface-muted)]' : 'border-[var(--color-border)]',
        ].join(' ')}
      >
        <Bell className="h-[18px] w-[18px]" aria-hidden="true" />
        {unreadCount > 0 ? (
          <span className="absolute -right-1 -top-1 inline-flex min-w-[18px] h-[18px] items-center justify-center rounded-full bg-[var(--color-secondary)] px-1 text-[10px] font-bold text-[var(--color-secondary-contrast)]">
            {unreadCount > 9 ? '9+' : unreadCount}
          </span>
        ) : null}
      </button>

      {open ? (
        <div
          role="dialog"
          aria-label={financeCommT.communication.notifications.bellLabel}
          className="fixed left-4 right-4 top-[68px] sm:absolute sm:left-auto sm:right-0 sm:top-auto sm:mt-2 sm:w-96 rounded-[var(--radius-md)] border border-[var(--color-border)] bg-[var(--color-surface)] shadow-[var(--shadow-md)] z-50 overflow-hidden"
        >
          {/* Popover Header */}
          <div className="flex items-center justify-between gap-2 border-b border-[var(--color-border)] px-4 py-3">
            <div className="flex items-center gap-2 min-w-0">
              <h2 className="text-sm font-bold text-[var(--color-text)] truncate">
                {financeCommT.communication.notifications.bellLabel}
              </h2>
              {unreadCount > 0 ? (
                <span className="rounded-[var(--radius-sm)] bg-[var(--color-primary)] px-1.5 py-0.5 text-[11px] font-semibold text-[var(--color-primary-contrast)] shrink-0">
                  {unreadCount}
                </span>
              ) : null}
            </div>
            {unreadCount > 0 ? (
              <button
                type="button"
                onClick={() => void markAllRead()}
                className="inline-flex min-h-[32px] items-center gap-1 rounded-[var(--radius-sm)] px-2 text-xs font-semibold text-[var(--color-primary)] hover:bg-[var(--color-surface-muted)] cursor-pointer transition-colors shrink-0"
              >
                <CheckCheck className="h-3.5 w-3.5" aria-hidden="true" />
                <span>{financeCommT.communication.notifications.markAllRead}</span>
              </button>
            ) : null}
          </div>

          {/* Scrollable Preview List */}
          <div className="max-h-[340px] overflow-y-auto">
            {error ? (
              <div className="p-4 text-center space-y-2">
                <p className="text-xs text-[var(--color-error)]">
                  {error || financeCommT.communication.notifications.loadError}
                </p>
                <button
                  type="button"
                  onClick={() => void refresh()}
                  className="inline-flex min-h-[36px] items-center gap-1.5 rounded-[var(--radius-sm)] border border-[var(--color-border)] px-3 text-xs font-semibold text-[var(--color-text)] hover:bg-[var(--color-surface-muted)] cursor-pointer"
                >
                  <RefreshCw className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>{financeCommT.common.retry}</span>
                </button>
              </div>
            ) : loading && previewItems.length === 0 ? (
              <p className="px-4 py-10 text-center text-xs text-[var(--color-text-muted)]">
                {financeCommT.common.loading}
              </p>
            ) : previewItems.length === 0 ? (
              <div className="flex flex-col items-center justify-center px-4 py-10 text-center space-y-2">
                <Bell className="h-6 w-6 text-[var(--color-text-muted)]" aria-hidden="true" />
                <p className="text-xs font-medium text-[var(--color-text-secondary)]">
                  {financeCommT.communication.notifications.emptyTitle}
                </p>
              </div>
            ) : (
              <ul className="divide-y divide-[var(--color-border)]">
                {previewItems.map((item) => {
                  const unread = !item.read_at;
                  const timeLabel =
                    typeof item.created_at === 'string' && item.created_at.length > 0
                      ? formatMessageTimestamp(
                          item.created_at,
                          language === 'ne' ? 'ne-NP' : 'en-US'
                        )
                      : '';
                  return (
                    <li
                      key={item.id}
                      className={unread ? 'bg-[var(--color-accent-soft)]' : 'bg-[var(--color-surface)]'}
                    >
                      <div className="flex items-start gap-2.5 px-4 py-3 hover:bg-[var(--color-surface-muted)] transition-colors">
                        <button
                          type="button"
                          onClick={() => handleItemActivate(item)}
                          className="flex-1 min-w-0 text-left cursor-pointer space-y-1"
                        >
                          <div className="flex items-center gap-1.5 text-[11px] text-[var(--color-text-muted)]">
                            {unread ? (
                              <span
                                className="inline-block h-2 w-2 rounded-full bg-[var(--color-primary)] shrink-0"
                                aria-hidden="true"
                              />
                            ) : null}
                            <span className="font-semibold text-[var(--color-text-secondary)] truncate">
                              {financeCommT.communication.notifications.categories[item.category] ??
                                item.category}
                            </span>
                            {timeLabel ? (
                              <>
                                <span aria-hidden="true">·</span>
                                <span className="font-mono shrink-0">{timeLabel}</span>
                              </>
                            ) : null}
                          </div>
                          <p className="text-xs font-bold text-[var(--color-text)] line-clamp-1">
                            {item.title ?? ''}
                          </p>
                          <p className="text-xs text-[var(--color-text-secondary)] line-clamp-2">
                            {item.body ?? ''}
                          </p>
                        </button>
                        {unread ? (
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              void markRead(item.id);
                            }}
                            title={financeCommT.communication.notifications.markRead}
                            aria-label={`${financeCommT.communication.notifications.markRead}: ${item.title ?? ''}`}
                            className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-[var(--radius-sm)] text-[var(--color-primary)] hover:bg-[var(--color-surface)] cursor-pointer transition-colors"
                          >
                            <Check className="h-4 w-4" aria-hidden="true" />
                          </button>
                        ) : null}
                      </div>
                    </li>
                  );
                })}
              </ul>
            )}
          </div>

          {/* Pinned Footer Link */}
          <div className="border-t border-[var(--color-border)] bg-[var(--color-surface)] p-2">
            <AppLink
              to="/dashboard/communication?tab=notifications"
              onNavigate={() => setOpen(false)}
              className="flex min-h-[44px] w-full items-center justify-center gap-1.5 rounded-[var(--radius-sm)] text-sm font-semibold text-[var(--color-primary)] hover:bg-[var(--color-surface-muted)] transition-colors"
            >
              <span>{financeCommT.communication.notifications.viewAll}</span>
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </AppLink>
          </div>
        </div>
      ) : null}
    </div>
  );
}
