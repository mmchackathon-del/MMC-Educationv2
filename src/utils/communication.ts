// Module imports and dependencies.
import type { NoticeAudience, NoticeRecord, NotificationRecord } from '../types';

/**
 * Validates institutional notice fields before saving or publishing.
 */
export function validateNoticeInput(input: {
  title: string;
  body: string;
  audience: NoticeAudience;
  targetClassId?: string | null;
  attachmentUrl?: string | null;
}): string | null {
  if (!input.title || input.title.trim().length < 2) {
    return 'Notice title must be at least 2 characters.';
  }
  if (!input.body || input.body.trim().length < 2) {
    return 'Notice message cannot be empty.';
  }
  if (input.audience === 'class_specific' && !input.targetClassId) {
    return 'Please select a target class for class-specific notices.';
  }
  if (input.attachmentUrl && !isSafeAttachmentUrl(input.attachmentUrl)) {
    return 'Attachment URL must begin with https://, http://, or a safe relative path.';
  }
  return null;
}

/**
 * Checks whether an attachment or action link uses an allowlisted safe URL scheme.
 */
export function isSafeAttachmentUrl(rawUrl: unknown): boolean {
  if (typeof rawUrl !== 'string') {
    return false;
  }
  const trimmed = rawUrl.trim();
  if (!trimmed) {
    return false;
  }
  if (trimmed.startsWith('/') && !trimmed.startsWith('//')) {
    return true;
  }
  try {
    const parsed = new URL(trimmed);
    return parsed.protocol === 'https:' || parsed.protocol === 'http:';
  } catch {
    return false;
  }
}

/**
 * Validates chat message text length and content prior to sending.
 */
export function validateMessageBody(body: string): string | null {
  const trimmed = (typeof body === 'string' ? body : '').trim();
  if (trimmed.length === 0) {
    return 'Message cannot be empty.';
  }
  if (trimmed.length > 4000) {
    return 'Message exceeds the 4000 character limit.';
  }
  return null;
}

/**
 * Safely converts an ISO timestamp string to epoch milliseconds for sorting.
 */
function safeTimestampMs(raw: unknown): number {
  if (typeof raw !== 'string' || !raw) {
    return 0;
  }
  const ms = new Date(raw).getTime();
  return Number.isFinite(ms) ? ms : 0;
}

/**
 * Idempotently merges incoming realtime notifications while preventing duplicate entries.
 */
export function mergeUniqueNotifications(
  existing: NotificationRecord[],
  incoming: NotificationRecord[]
): NotificationRecord[] {
  const byId = new Map<string, NotificationRecord>();
  const seenDedupeKeys = new Set<string>();

  if (Array.isArray(existing)) {
    for (const item of existing) {
      if (!item || typeof item.id !== 'string' || !item.id) {
        continue;
      }
      byId.set(item.id, item);
      if (item.dedupe_key) {
        seenDedupeKeys.add(`${item.recipient_user_id ?? ''}:${item.dedupe_key}`);
      }
    }
  }

  if (Array.isArray(incoming)) {
    for (const item of incoming) {
      if (!item || typeof item.id !== 'string' || !item.id) {
        continue;
      }
      const existingItem = byId.get(item.id);
      if (existingItem) {
        byId.set(item.id, item);
        continue;
      }
      const dedupeToken = item.dedupe_key
        ? `${item.recipient_user_id ?? ''}:${item.dedupe_key}`
        : null;
      if (dedupeToken && seenDedupeKeys.has(dedupeToken)) {
        continue;
      }
      byId.set(item.id, item);
      if (dedupeToken) {
        seenDedupeKeys.add(dedupeToken);
      }
    }
  }

  return Array.from(byId.values()).sort(
    (a, b) => safeTimestampMs(b.created_at) - safeTimestampMs(a.created_at)
  );
}

/**
 * Counts unread notifications accurately across a list.
 */
export function countUnreadNotifications(items: NotificationRecord[]): number {
  if (!Array.isArray(items)) {
    return 0;
  }
  let count = 0;
  for (const item of items) {
    if (item && !item.read_at) {
      count += 1;
    }
  }
  return count;
}

/**
 * Filters notices by search term and audience scope on the client when already scoped by RLS.
 */
export function filterNoticesList(
  notices: NoticeRecord[],
  query: string,
  audience: NoticeAudience | 'all'
): NoticeRecord[] {
  if (!Array.isArray(notices)) {
    return [];
  }
  const normalized = (typeof query === 'string' ? query : '').trim().toLowerCase();
  return notices.filter((notice) => {
    if (!notice || typeof notice !== 'object') {
      return false;
    }
    if (audience !== 'all' && notice.audience !== audience) {
      return false;
    }
    if (!normalized) {
      return true;
    }
    const titleText = typeof notice.title === 'string' ? notice.title.toLowerCase() : '';
    const bodyText = typeof notice.body === 'string' ? notice.body.toLowerCase() : '';
    return titleText.includes(normalized) || bodyText.includes(normalized);
  });
}

/**
 * Checks whether the current browser exposes the Web Notification API safely.
 */
export function getBrowserNotificationPermission(): NotificationPermission | 'unsupported' {
  try {
    if (typeof window === 'undefined' || typeof window.Notification === 'undefined') {
      return 'unsupported';
    }
    return window.Notification.permission ?? 'unsupported';
  } catch {
    return 'unsupported';
  }
}

/**
 * Converts a local datetime-local string into a validated UTC ISO-8601 timestamp or null.
 */
export function parseScheduledForIso(rawValue: string | null | undefined): string | null {
  const trimmed = typeof rawValue === 'string' ? rawValue.trim() : '';
  if (!trimmed) {
    return null;
  }
  const parsed = new Date(trimmed);
  if (Number.isNaN(parsed.getTime())) {
    return null;
  }
  return parsed.toISOString();
}

/**
 * Filters eligible messaging recipients based on caller role and excludes the caller.
 */
export function filterMessagingContacts<
  T extends { user_id: string; role_key: string }
>(contacts: T[], callerUserId: string | null | undefined, callerRole: string | null | undefined): T[] {
  if (!Array.isArray(contacts)) {
    return [];
  }
  const staffRoles = new Set([
    'institution_admin',
    'principal',
    'academic_staff',
    'teacher',
    'accountant',
  ]);
  const restrictToStaff = callerRole === 'student' || callerRole === 'parent';
  return contacts.filter((c) => {
    if (!c || typeof c.user_id !== 'string' || !c.user_id) {
      return false;
    }
    if (callerUserId && c.user_id === callerUserId) {
      return false;
    }
    if (restrictToStaff) {
      return staffRoles.has(c.role_key);
    }
    return true;
  });
}

/**
 * Formats an ISO timestamp in the user's local timezone for message threads.
 */
export function formatMessageTimestamp(isoTimestamp: string, locale = 'en-US'): string {
  if (typeof isoTimestamp !== 'string' || !isoTimestamp) {
    return '';
  }
  const parsed = new Date(isoTimestamp);
  if (Number.isNaN(parsed.getTime())) {
    return '';
  }
  try {
    return parsed.toLocaleTimeString(locale, {
      hour: '2-digit',
      minute: '2-digit',
    });
  } catch {
    return parsed.toISOString().slice(11, 16);
  }
}
