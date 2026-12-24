// Module imports and dependencies.
import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import { MessageSquare, Plus, RefreshCw, Send } from 'lucide-react';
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
import {
  createConversation,
  fetchMessages,
  markConversationRead,
  sendMessage,
} from '../../services/communication';
import { supabase } from '../../services/supabase';
import type {
  AccountStatus,
  AppRole,
  ConversationRecord,
  ConversationType,
  InstitutionMemberRow,
  MessageRecord,
  MessagingContact,
} from '../../types';
import { sanitizeSupabaseActionError } from '../../utils/adminControls';
import { filterMessagingContacts, formatMessageTimestamp } from '../../utils/communication';

/**
 * Props contract for MessagingPanel.
 */
interface MessagingPanelProps {
  institutionId: string | null;
  currentUserId: string | null;
  callerRole?: AppRole;
  accountStatus?: AccountStatus | null;
  isConfigured: boolean;
  conversations: ConversationRecord[];
  contacts?: MessagingContact[];
  members?: InstitutionMemberRow[];
  loading?: boolean;
  conversationsError?: string | null;
  onRefresh?: () => Promise<void>;
}

/**
 * Provides persistent institution-scoped messaging with Supabase Realtime message delivery.
 */
export function MessagingPanel({
  institutionId,
  currentUserId,
  callerRole = 'student',
  accountStatus = null,
  isConfigured,
  conversations,
  contacts = [],
  members = [],
  loading = false,
  conversationsError = null,
  onRefresh,
}: MessagingPanelProps) {
  // Shared hooks for language.
  const { language } = useLanguage();
  const financeCommT = getFinanceCommTranslations(language);

  // Component state for selected id, messages, loading, draft, sending, error, new-thread form.
  const [selectedId, setSelectedId] = useState<string>('');
  const [messages, setMessages] = useState<MessageRecord[]>([]);
  const [loadingMessages, setLoadingMessages] = useState(false);
  const [messagesError, setMessagesError] = useState<string | null>(null);
  const [draft, setDraft] = useState('');
  const [sending, setSending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [showNewForm, setShowNewForm] = useState(false);
  const [newSubject, setNewSubject] = useState('');
  const [newType, setNewType] = useState<ConversationType>('direct_teacher_student');
  const [recipientId, setRecipientId] = useState('');
  const [initialMessage, setInitialMessage] = useState('');
  const [creating, setCreating] = useState(false);

  const safeConversations = useMemo(
    () =>
      Array.isArray(conversations)
        ? conversations.filter(
            (c): c is ConversationRecord => Boolean(c && typeof c === 'object' && c.id)
          )
        : [],
    [conversations]
  );

  const mergedContacts = useMemo<MessagingContact[]>(() => {
    const byUserId = new Map<string, MessagingContact>();
    if (Array.isArray(contacts)) {
      for (const c of contacts) {
        if (!c || typeof c !== 'object' || !c.user_id) continue;
        byUserId.set(c.user_id, c);
      }
    }
    if (Array.isArray(members)) {
      for (const m of members) {
        if (!m || typeof m !== 'object' || !m.user_id) continue;
        if (!byUserId.has(m.user_id) && m.status === 'active') {
          byUserId.set(m.user_id, {
            user_id: m.user_id,
            full_name: m.profile?.full_name || m.profile?.email || m.user_id,
            role_key: m.role_key,
          });
        }
      }
    }
    return filterMessagingContacts(Array.from(byUserId.values()), currentUserId, callerRole);
  }, [contacts, members, currentUserId, callerRole]);

  const recipientOptions = useMemo(
    () =>
      mergedContacts.map((c) => ({
        value: c.user_id,
        label: `${c.full_name || c.user_id} (${c.role_key || 'member'})`,
      })),
    [mergedContacts]
  );

  const activeConversation =
    safeConversations.find((c) => c.id === selectedId) ?? safeConversations[0] ?? null;
  const activeConversationId = activeConversation?.id ?? '';

  const loadThreadMessages = useCallback(async () => {
    if (!isConfigured || !activeConversationId) {
      setMessages([]);
      setMessagesError(null);
      return;
    }
    setLoadingMessages(true);
    setMessagesError(null);
    try {
      const rows = await fetchMessages(activeConversationId);
      setMessages(rows);
      if (currentUserId) {
        void markConversationRead(activeConversationId, currentUserId).catch(() => {});
      }
    } catch (err) {
      setMessages([]);
      setMessagesError(sanitizeSupabaseActionError(err, language));
    } finally {
      setLoadingMessages(false);
    }
  }, [isConfigured, activeConversationId, currentUserId, language]);

  // Load thread messages safely whenever active conversation changes.
  useEffect(() => {
    let active = true;
    if (!isConfigured || !activeConversationId) {
      setMessages([]);
      setMessagesError(null);
      setLoadingMessages(false);
      return undefined;
    }
    setLoadingMessages(true);
    setMessagesError(null);
    fetchMessages(activeConversationId)
      .then((rows) => {
        if (!active) return;
        setMessages(rows);
        if (currentUserId) {
          void markConversationRead(activeConversationId, currentUserId).catch(() => {});
        }
      })
      .catch((err) => {
        if (!active) return;
        setMessages([]);
        setMessagesError(sanitizeSupabaseActionError(err, language));
      })
      .finally(() => {
        if (active) {
          setLoadingMessages(false);
        }
      });

    return () => {
      active = false;
    };
  }, [isConfigured, activeConversationId, currentUserId, language]);

  // Subscribe to real-time updates and clean up subscription on unmount.
  useEffect(() => {
    if (!isConfigured || !activeConversationId || !supabase) {
      return undefined;
    }
    const client = supabase;
    let channel: ReturnType<typeof client.channel> | null = null;
    try {
      channel = client
        .channel(`messages:${activeConversationId}`)
        .on(
          'postgres_changes',
          {
            event: 'INSERT',
            schema: 'public',
            table: 'messages',
            filter: `conversation_id=eq.${activeConversationId}`,
          },
          (payload) => {
            const incoming = payload.new as MessageRecord | undefined;
            if (!incoming?.id) return;
            const normalized: MessageRecord = {
              ...incoming,
              body: typeof incoming.body === 'string' ? incoming.body : '',
            };
            setMessages((prev) =>
              prev.some((m) => m.id === normalized.id) ? prev : [...prev, normalized]
            );
            if (currentUserId && normalized.sender_user_id !== currentUserId) {
              void markConversationRead(activeConversationId, currentUserId).catch(() => {});
            }
          }
        )
        .subscribe();
    } catch {
      channel = null;
    }

    return () => {
      if (channel) {
        try {
          void client.removeChannel(channel);
        } catch {
          // Ignore channel cleanup errors during teardown.
        }
      }
    };
  }, [isConfigured, activeConversationId, currentUserId]);

  // Handles selecting another thread while clearing stale errors.
  const handleSelectConversation = (conversationId: string) => {
    setError(null);
    setMessagesError(null);
    setSelectedId(conversationId);
  };

  // Handles send event asynchronously.
  const handleSend = async (e: FormEvent) => {
    e.preventDefault();
    if (!institutionId || !activeConversationId || !currentUserId || !draft.trim()) {
      return;
    }
    setSending(true);
    setError(null);
    try {
      const created = await sendMessage({
        institution_id: institutionId,
        conversation_id: activeConversationId,
        sender_user_id: currentUserId,
        body: draft,
      });
      setMessages((prev) => (prev.some((m) => m.id === created.id) ? prev : [...prev, created]));
      setDraft('');
    } catch (err) {
      setError(sanitizeSupabaseActionError(err, language));
    } finally {
      setSending(false);
    }
  };

  // Handles new conversation thread creation via Supabase.
  const handleCreateConversation = async (e: FormEvent) => {
    e.preventDefault();
    if (!institutionId || !currentUserId || !recipientId) {
      setError(financeCommT.communication.messaging.selectRecipient);
      return;
    }
    setCreating(true);
    setError(null);
    try {
      const created = await createConversation({
        institution_id: institutionId,
        subject: newSubject,
        conversation_type: newType,
        creator_user_id: currentUserId,
        recipient_user_id: recipientId,
        initial_message: initialMessage,
      });
      setNewSubject('');
      setRecipientId('');
      setInitialMessage('');
      setShowNewForm(false);
      setSelectedId(created.id);
      if (onRefresh) {
        await onRefresh();
      }
    } catch (err) {
      setError(sanitizeSupabaseActionError(err, language));
    } finally {
      setCreating(false);
    }
  };

  return (
    <div className="space-y-4">
      {conversationsError ? (
        <AlertBanner tone="error">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <span>{conversationsError || financeCommT.communication.messaging.conversationsLoadError}</span>
            {onRefresh ? (
              <Button type="button" variant="outline" size="sm" onClick={() => void onRefresh()}>
                <RefreshCw className="mr-1.5 h-4 w-4" aria-hidden="true" />
                {financeCommT.common.retry}
              </Button>
            ) : null}
          </div>
        </AlertBanner>
      ) : null}

      {error ? <AlertBanner tone="error">{error}</AlertBanner> : null}

      {isConfigured && institutionId && currentUserId && showNewForm ? (
        <SurfaceCard className="space-y-4">
          <h2 className="text-base font-bold text-[var(--color-text)]">
            {financeCommT.communication.messaging.newConversationTitle}
          </h2>
          {recipientOptions.length === 0 ? (
            <AlertBanner tone="info">
              {accountStatus === 'pending'
                ? financeCommT.communication.messaging.pendingAccountHint
                : financeCommT.communication.messaging.noContactsAvailable}
            </AlertBanner>
          ) : null}
          <form onSubmit={(e) => void handleCreateConversation(e)} className="space-y-4">
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
              <TextInput
                id="conv-subject"
                required
                label={financeCommT.communication.messaging.subjectLabel}
                placeholder={financeCommT.communication.messaging.subjectPlaceholder}
                value={newSubject}
                onChange={(e) => setNewSubject(e.target.value)}
                disabled={creating}
              />
              <SelectInput
                id="conv-type"
                label={financeCommT.communication.messaging.typeLabel}
                value={newType}
                disabled={creating}
                onChange={(e) => setNewType(e.target.value as ConversationType)}
                options={(
                  Object.keys(financeCommT.communication.messaging.types) as ConversationType[]
                ).map((k) => ({
                  value: k,
                  label: financeCommT.communication.messaging.types[k],
                }))}
              />
              <SelectInput
                id="conv-recipient"
                required
                label={financeCommT.communication.messaging.recipientLabel}
                value={recipientId}
                disabled={creating || recipientOptions.length === 0}
                onChange={(e) => setRecipientId(e.target.value)}
                options={[
                  { value: '', label: financeCommT.communication.messaging.selectRecipient },
                  ...recipientOptions,
                ]}
              />
            </div>
            <TextAreaInput
              id="conv-initial-message"
              required
              rows={3}
              label={financeCommT.communication.messaging.initialMessageLabel}
              placeholder={financeCommT.communication.messaging.messagePlaceholder}
              value={initialMessage}
              onChange={(e) => setInitialMessage(e.target.value)}
              disabled={creating}
            />
            <div className="flex flex-wrap justify-end gap-2">
              <Button
                type="button"
                variant="outline"
                size="sm"
                disabled={creating}
                onClick={() => setShowNewForm(false)}
              >
                {financeCommT.common.cancel}
              </Button>
              <Button
                type="submit"
                size="sm"
                disabled={
                  creating ||
                  recipientOptions.length === 0 ||
                  !recipientId ||
                  newSubject.trim().length < 2 ||
                  !initialMessage.trim()
                }
              >
                <Send className="mr-1.5 h-4 w-4" aria-hidden="true" />
                {financeCommT.communication.messaging.startButton}
              </Button>
            </div>
          </form>
        </SurfaceCard>
      ) : null}

      <div className="grid grid-cols-1 gap-6 lg:grid-cols-[320px_1fr]">
        <SurfaceCard className="min-w-0 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="text-base font-bold text-[var(--color-text)]">
              {financeCommT.communication.messaging.conversationsTitle}
            </h2>
            {isConfigured && institutionId && currentUserId ? (
              <Button
                type="button"
                variant="outline"
                size="sm"
                className="shrink-0"
                onClick={() => {
                  setError(null);
                  setShowNewForm((prev) => !prev);
                }}
              >
                <Plus className="mr-1 h-4 w-4" aria-hidden="true" />
                {financeCommT.communication.messaging.newConversationTitle}
              </Button>
            ) : null}
          </div>
          {loading && safeConversations.length === 0 ? (
            <p className="py-8 text-center text-sm text-[var(--color-text-muted)]">
              {financeCommT.common.loading}
            </p>
          ) : safeConversations.length === 0 ? (
            <div className="py-8 text-center space-y-2">
              <MessageSquare className="mx-auto h-7 w-7 text-[var(--color-text-muted)]" aria-hidden="true" />
              <p className="text-sm font-semibold text-[var(--color-text)]">
                {financeCommT.communication.messaging.emptyConversations}
              </p>
              <p className="text-xs text-[var(--color-text-muted)]">
                {isConfigured
                  ? financeCommT.communication.messaging.realtimeReady
                  : financeCommT.common.connectPrompt}
              </p>
            </div>
          ) : (
            <ul className="space-y-2">
              {safeConversations.map((conv) => {
                const isActive = conv.id === activeConversationId;
                return (
                  <li key={conv.id}>
                    <button
                      type="button"
                      onClick={() => handleSelectConversation(conv.id)}
                      className={[
                        'w-full min-h-[44px] rounded-[var(--radius-md)] border px-3 py-2.5 text-left transition-colors cursor-pointer',
                        isActive
                          ? 'border-[var(--color-primary)] bg-[var(--color-accent-soft)] text-[var(--color-accent-soft-text)]'
                          : 'border-[var(--color-border)] bg-[var(--color-surface)] text-[var(--color-text)] hover:bg-[var(--color-surface-muted)]',
                      ].join(' ')}
                    >
                      <p className="text-sm font-semibold truncate">{conv.subject ?? ''}</p>
                      <p className="text-xs text-[var(--color-text-muted)]">
                        {financeCommT.communication.messaging.types[conv.conversation_type] ??
                          conv.conversation_type}
                      </p>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </SurfaceCard>

        <SurfaceCard className="flex min-h-[360px] flex-col justify-between gap-4">
          {!activeConversation ? (
            <div className="flex flex-1 flex-col items-center justify-center py-12 text-center space-y-2">
              <MessageSquare className="h-8 w-8 text-[var(--color-text-muted)]" aria-hidden="true" />
              <p className="text-sm font-medium text-[var(--color-text-secondary)]">
                {financeCommT.communication.messaging.selectConversationPrompt}
              </p>
            </div>
          ) : (
            <>
              <div className="border-b border-[var(--color-border)] pb-3">
                <h2 className="text-base font-bold text-[var(--color-text)]">
                  {activeConversation.subject ?? ''}
                </h2>
                <p className="text-xs text-[var(--color-text-muted)]">
                  {financeCommT.communication.messaging.types[activeConversation.conversation_type] ??
                    activeConversation.conversation_type}
                </p>
              </div>

              {messagesError ? (
                <AlertBanner tone="error">
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <span>{messagesError || financeCommT.communication.messaging.messagesLoadError}</span>
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      onClick={() => void loadThreadMessages()}
                    >
                      <RefreshCw className="mr-1.5 h-4 w-4" aria-hidden="true" />
                      {financeCommT.common.retry}
                    </Button>
                  </div>
                </AlertBanner>
              ) : null}

              <div className="flex-1 space-y-3 overflow-y-auto max-h-[420px] pr-1">
                {loadingMessages ? (
                  <p className="py-8 text-center text-sm text-[var(--color-text-muted)]">
                    {financeCommT.communication.messaging.loadingMessages}
                  </p>
                ) : messages.length === 0 && !messagesError ? (
                  <p className="py-8 text-center text-sm text-[var(--color-text-muted)]">
                    {financeCommT.communication.messaging.emptyMessages}
                  </p>
                ) : (
                  messages
                    .filter((msg): msg is MessageRecord => Boolean(msg && msg.id))
                    .map((msg) => {
                      const mine = msg.sender_user_id === currentUserId;
                      return (
                        <div
                          key={msg.id}
                          className={`flex ${mine ? 'justify-end' : 'justify-start'}`}
                        >
                          <div
                            className={[
                              'max-w-[82%] rounded-[var(--radius-md)] border px-3.5 py-2.5 text-sm',
                              mine
                                ? 'border-[var(--color-primary)] bg-[var(--color-primary)] text-[var(--color-primary-contrast)]'
                                : 'border-[var(--color-border)] bg-[var(--color-surface-inset)] text-[var(--color-text)]',
                            ].join(' ')}
                          >
                            <p className="whitespace-pre-line">{msg.body ?? ''}</p>
                            <p className="mt-1 text-[11px] opacity-80">
                              {msg.created_at
                                ? formatMessageTimestamp(
                                    msg.created_at,
                                    language === 'ne' ? 'ne-NP' : 'en-US'
                                  )
                                : ''}
                            </p>
                          </div>
                        </div>
                      );
                    })
                )}
              </div>

              <form
                onSubmit={(e) => void handleSend(e)}
                className="flex flex-wrap items-end gap-3 border-t border-[var(--color-border)] pt-3"
              >
                <div className="flex-1 min-w-[200px]">
                  <TextInput
                    id="chat-message-input"
                    label={financeCommT.communication.messaging.initialMessageLabel}
                    placeholder={financeCommT.communication.messaging.messagePlaceholder}
                    value={draft}
                    onChange={(e) => setDraft(e.target.value)}
                    disabled={sending || loadingMessages}
                  />
                </div>
                <Button type="submit" disabled={sending || loadingMessages || !draft.trim()}>
                  <Send className="mr-1.5 h-4 w-4" aria-hidden="true" />
                  {financeCommT.communication.messaging.sendButton}
                </Button>
              </form>
            </>
          )}
        </SurfaceCard>
      </div>
    </div>
  );
}
