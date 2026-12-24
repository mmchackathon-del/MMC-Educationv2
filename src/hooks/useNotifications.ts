// Module imports and dependencies.
import {
  createContext,
  createElement,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react';
import {
  fetchNotifications,
  markAllNotificationsRead,
  markNotificationRead,
} from '../services/communication';
import { supabase } from '../services/supabase';
import type { NotificationRecord } from '../types';
import {
  countUnreadNotifications,
  getBrowserNotificationPermission,
  mergeUniqueNotifications,
} from '../utils/communication';
import { useAuth } from './useAuth';
import { useLanguage } from './useLanguage';
import { sanitizeSupabaseActionError } from '../utils/adminControls';

/**
 * Shared contract exposed by NotificationsProvider and consumed via useNotifications().
 */
export interface NotificationsContextValue {
  items: NotificationRecord[];
  unreadCount: number;
  loading: boolean;
  error: string | null;
  permission: NotificationPermission | 'unsupported';
  refresh: () => Promise<void>;
  markRead: (id: string) => Promise<void>;
  markAllRead: () => Promise<void>;
  requestBrowserPermission: () => Promise<NotificationPermission | 'unsupported'>;
  isRealtimeActive: boolean;
}

const NotificationsContext = createContext<NotificationsContextValue | null>(null);

/**
 * Provides a single shared user-scoped Supabase Realtime subscription and notification store
 * so DashboardLayout's bell and CommunicationPage never open duplicate channels or drop updates on unmount.
 */
export function NotificationsProvider({ children }: { children: ReactNode }) {
  const { status, user } = useAuth();
  const { language } = useLanguage();
  const [items, setItems] = useState<NotificationRecord[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [permission, setPermission] = useState<NotificationPermission | 'unsupported'>(() =>
    getBrowserNotificationPermission()
  );

  const userId = user?.id ?? null;
  const active = status === 'authenticated' && Boolean(userId) && Boolean(supabase);

  const refresh = useCallback(async () => {
    if (!active || !userId) {
      setItems([]);
      setError(null);
      return;
    }
    setLoading(true);
    setError(null);
    try {
      const rows = await fetchNotifications(userId);
      setItems((prev) => mergeUniqueNotifications(prev, rows));
    } catch (err) {
      setError(sanitizeSupabaseActionError(err, language));
    } finally {
      setLoading(false);
    }
  }, [active, userId, language]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  // Maintain exactly one Realtime subscription per authenticated user across the app shell.
  useEffect(() => {
    if (!active || !userId || !supabase) {
      return undefined;
    }
    const client = supabase;
    const channel = client
      .channel(`notifications:${userId}`)
      .on(
        'postgres_changes',
        {
          event: '*',
          schema: 'public',
          table: 'notifications',
          filter: `recipient_user_id=eq.${userId}`,
        },
        (payload) => {
          if (payload.eventType === 'DELETE') {
            const removedId = (payload.old as { id?: string } | undefined)?.id;
            if (removedId) {
              setItems((prev) => prev.filter((item) => item.id !== removedId));
            }
            return;
          }
          const next = payload.new as NotificationRecord | undefined;
          if (!next?.id) {
            return;
          }
          setItems((prev) => mergeUniqueNotifications(prev, [next]));
          if (
            payload.eventType === 'INSERT' &&
            getBrowserNotificationPermission() === 'granted' &&
            typeof window !== 'undefined' &&
            typeof window.Notification !== 'undefined'
          ) {
            try {
              new window.Notification(next.title, { body: next.body });
            } catch {
              // Ignore browser notification errors in restricted contexts.
            }
          }
        }
      )
      .subscribe();

    return () => {
      void client.removeChannel(channel);
    };
  }, [active, userId]);

  const requestBrowserPermission = useCallback(async () => {
    if (typeof window === 'undefined' || typeof window.Notification === 'undefined') {
      setPermission('unsupported');
      return 'unsupported' as const;
    }
    const next = await window.Notification.requestPermission();
    setPermission(next);
    return next;
  }, []);

  const markRead = useCallback(
    async (id: string) => {
      const nowIso = new Date().toISOString();
      setItems((prev) => prev.map((item) => (item.id === id ? { ...item, read_at: nowIso } : item)));
      if (!active) return;
      try {
        await markNotificationRead(id);
      } catch (err) {
        setError(sanitizeSupabaseActionError(err, language));
        void refresh();
      }
    },
    [active, language, refresh]
  );

  const markAllRead = useCallback(async () => {
    if (!userId) return;
    const nowIso = new Date().toISOString();
    setItems((prev) => prev.map((item) => ({ ...item, read_at: item.read_at ?? nowIso })));
    if (!active) return;
    try {
      await markAllNotificationsRead(userId);
    } catch (err) {
      setError(sanitizeSupabaseActionError(err, language));
      void refresh();
    }
  }, [active, language, userId, refresh]);

  const unreadCount = useMemo(() => countUnreadNotifications(items), [items]);

  const value = useMemo<NotificationsContextValue>(
    () => ({
      items,
      unreadCount,
      loading,
      error,
      permission,
      refresh,
      markRead,
      markAllRead,
      requestBrowserPermission,
      isRealtimeActive: active,
    }),
    [
      items,
      unreadCount,
      loading,
      error,
      permission,
      refresh,
      markRead,
      markAllRead,
      requestBrowserPermission,
      active,
    ]
  );

  return createElement(NotificationsContext.Provider, { value }, children);
}

/**
 * Accesses the shared notification center state and actions.
 */
export function useNotifications(): NotificationsContextValue {
  const ctx = useContext(NotificationsContext);
  if (!ctx) {
    throw new Error('useNotifications must be used within NotificationsProvider');
  }
  return ctx;
}
