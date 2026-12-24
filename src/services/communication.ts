// Module imports and dependencies.
import type {
  ConversationRecord,
  ConversationType,
  MessageRecord,
  MessagingContact,
  NoticeAudience,
  NoticePriority,
  NoticeRecord,
  NoticeStatus,
  NotificationRecord,
} from '../types';
import { toSupabaseActionError } from '../utils/adminControls';
import {
  filterMessagingContacts,
  parseScheduledForIso,
  validateMessageBody,
  validateNoticeInput,
} from '../utils/communication';
import { supabase } from './supabase';

/**
 * Ensures a configured Supabase client exists before communication operations run.
 */
function requireClient() {
  if (!supabase) {
    throw new Error('Supabase client is not configured.');
  }
  return supabase;
}

/**
 * Returns true when PostgREST reports a missing RPC function (migration 0013 not yet applied).
 */
function isMissingRpcError(error: unknown): boolean {
  const err = (error ?? {}) as { code?: unknown; message?: unknown };
  const code = typeof err.code === 'string' ? err.code.toUpperCase() : '';
  const msg = typeof err.message === 'string' ? err.message.toLowerCase() : '';
  return (
    code === 'PGRST202' ||
    code === '42883' ||
    msg.includes('could not find the function') ||
    msg.includes('does not exist')
  );
}

/**
 * Fetches notices visible to the current user inside an institution.
 */
export async function fetchNotices(institutionId: string): Promise<NoticeRecord[]> {
  const client = requireClient();
  const { data, error } = await client
    .from('notices')
    .select('*')
    .eq('institution_id', institutionId)
    .order('published_at', { ascending: false, nullsFirst: false })
    .order('created_at', { ascending: false })
    .limit(50);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to load notices.');
  }
  return (Array.isArray(data) ? data : []) as NoticeRecord[];
}

/**
 * Creates a draft, scheduled, or published notice targeting an audience scope.
 */
export async function createNotice(payload: {
  institution_id: string;
  title: string;
  body: string;
  audience: NoticeAudience;
  target_class_id?: string | null;
  status: NoticeStatus;
  priority: NoticePriority;
  scheduled_for?: string | null;
  attachment_name?: string | null;
  attachment_url?: string | null;
  created_by: string | null;
}): Promise<NoticeRecord> {
  const validationError = validateNoticeInput({
    title: payload.title,
    body: payload.body,
    audience: payload.audience,
    targetClassId: payload.target_class_id,
    attachmentUrl: payload.attachment_url,
  });
  if (validationError) {
    throw new Error(validationError);
  }
  const normalizedScheduledFor =
    payload.status === 'scheduled' ? parseScheduledForIso(payload.scheduled_for) : null;
  if (payload.status === 'scheduled' && !normalizedScheduledFor) {
    throw new Error('Provide a valid date and time to schedule this notice.');
  }

  const client = requireClient();
  const { data, error } = await client
    .from('notices')
    .insert({
      institution_id: payload.institution_id,
      title: payload.title.trim(),
      body: payload.body.trim(),
      audience: payload.audience,
      target_class_id: payload.audience === 'class_specific' ? payload.target_class_id : null,
      status: payload.status,
      priority: payload.priority,
      scheduled_for: normalizedScheduledFor,
      published_at: payload.status === 'published' ? new Date().toISOString() : null,
      attachment_name: payload.attachment_name?.trim() || null,
      attachment_url: payload.attachment_url?.trim() || null,
      created_by: payload.created_by,
    })
    .select('*')
    .single();
  if (error) {
    throw toSupabaseActionError(error, 'Unable to save notice.');
  }
  return data as NoticeRecord;
}

/**
 * Deletes notice asynchronously.
 */
export async function deleteNotice(noticeId: string): Promise<void> {
  const client = requireClient();
  const { error } = await client.from('notices').delete().eq('id', noticeId);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to delete notice.');
  }
}

/**
 * Fetches private conversations belonging to the signed-in user within an institution.
 */
export async function fetchConversations(institutionId: string): Promise<ConversationRecord[]> {
  const client = requireClient();
  const { data, error } = await client
    .from('conversations')
    .select('*')
    .eq('institution_id', institutionId)
    .order('last_message_at', { ascending: false })
    .limit(50);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to load conversations.');
  }
  return (Array.isArray(data) ? data : []) as ConversationRecord[];
}

/**
 * Fetches permitted messaging recipients for the caller inside an institution.
 * Uses the least-privilege get_institution_messaging_contacts RPC so non-admin roles
 * can discover faculty/staff without exposing full profile PII.
 */
export async function fetchMessagingContacts(
  institutionId: string,
  callerUserId: string | null | undefined,
  callerRole: string | null | undefined
): Promise<MessagingContact[]> {
  const client = requireClient();
  const { data, error } = await client.rpc('get_institution_messaging_contacts', {
    p_institution_id: institutionId,
  });

  if (!error) {
    const rows = (Array.isArray(data) ? data : []) as MessagingContact[];
    return filterMessagingContacts(rows, callerUserId, callerRole);
  }

  if (!isMissingRpcError(error)) {
    throw toSupabaseActionError(error, 'Unable to load messaging contacts.');
  }

  // Fallback for environments where migration 0013 RPC has not been executed yet.
  const { data: memberRows, error: memberErr } = await client
    .from('institution_memberships')
    .select('user_id, role_key, profiles:profiles!institution_memberships_user_id_fkey(full_name, email)')
    .eq('institution_id', institutionId)
    .eq('status', 'active')
    .limit(200);

  if (memberErr) {
    return [];
  }

  const normalized: MessagingContact[] = (memberRows ?? []).map((row) => {
    const r = row as unknown as {
      user_id: string;
      role_key: string;
      profiles?: { full_name?: string | null; email?: string | null } | Array<{ full_name?: string | null; email?: string | null }>;
    };
    const profileObj = Array.isArray(r.profiles) ? r.profiles[0] : r.profiles;
    return {
      user_id: r.user_id,
      full_name: profileObj?.full_name?.trim() || profileObj?.email || r.user_id,
      role_key: r.role_key,
    };
  });

  return filterMessagingContacts(normalized, callerUserId, callerRole);
}

/**
 * Creates a conversation thread, adds participants, and sends the opening message atomically.
 */
export async function createConversation(payload: {
  institution_id: string;
  subject: string;
  conversation_type: ConversationType;
  creator_user_id: string;
  recipient_user_id: string;
  initial_message: string;
}): Promise<ConversationRecord> {
  const msgError = validateMessageBody(payload.initial_message);
  if (msgError) throw new Error(msgError);
  if (payload.subject.trim().length < 2) {
    throw new Error('Conversation subject must be at least 2 characters.');
  }
  if (!payload.recipient_user_id || payload.recipient_user_id === payload.creator_user_id) {
    throw new Error('Select a valid institution recipient.');
  }

  const client = requireClient();
  const { data: rpcConv, error: rpcErr } = await client.rpc('create_conversation_with_message', {
    p_institution_id: payload.institution_id,
    p_subject: payload.subject.trim(),
    p_conversation_type: payload.conversation_type,
    p_recipient_user_id: payload.recipient_user_id,
    p_initial_message: payload.initial_message.trim(),
  });

  if (!rpcErr && rpcConv) {
    const row = Array.isArray(rpcConv) ? rpcConv[0] : rpcConv;
    if (row && typeof row === 'object' && 'id' in row) {
      return row as ConversationRecord;
    }
  }

  if (rpcErr && !isMissingRpcError(rpcErr)) {
    throw toSupabaseActionError(rpcErr, 'Unable to start conversation.');
  }

  // Fallback for environments where migration 0013 RPC is not yet deployed, with cleanup on partial failure.
  const { data: conv, error: convErr } = await client
    .from('conversations')
    .insert({
      institution_id: payload.institution_id,
      subject: payload.subject.trim(),
      conversation_type: payload.conversation_type,
      created_by: payload.creator_user_id,
    })
    .select('*')
    .single();
  if (convErr) {
    throw toSupabaseActionError(convErr, 'Unable to create conversation thread.');
  }

  try {
    const participantIds = Array.from(new Set([payload.creator_user_id, payload.recipient_user_id]));
    const { error: partErr } = await client.from('conversation_participants').insert(
      participantIds.map((uid) => ({
        conversation_id: conv.id,
        user_id: uid,
        last_read_at: uid === payload.creator_user_id ? new Date().toISOString() : null,
      }))
    );
    if (partErr) {
      throw toSupabaseActionError(partErr, 'Unable to add conversation participants.');
    }

    const { error: msgErr } = await client.from('messages').insert({
      institution_id: payload.institution_id,
      conversation_id: conv.id,
      sender_user_id: payload.creator_user_id,
      body: payload.initial_message.trim(),
    });
    if (msgErr) {
      throw toSupabaseActionError(msgErr, 'Unable to send initial message.');
    }
  } catch (stepErr) {
    // Prevent orphaned threads if participant or opening message insert failed.
    await client.from('conversations').delete().eq('id', conv.id);
    throw stepErr;
  }

  return conv as ConversationRecord;
}

/**
 * Loads messages inside a conversation ordered chronologically.
 */
export async function fetchMessages(conversationId: string): Promise<MessageRecord[]> {
  const client = requireClient();
  const { data, error } = await client
    .from('messages')
    .select('*')
    .eq('conversation_id', conversationId)
    .order('created_at', { ascending: true })
    .limit(200);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to load conversation messages.');
  }
  return (Array.isArray(data) ? data : []) as MessageRecord[];
}

/**
 * Sends message asynchronously.
 */
export async function sendMessage(payload: {
  institution_id: string;
  conversation_id: string;
  sender_user_id: string;
  body: string;
}): Promise<MessageRecord> {
  const err = validateMessageBody(payload.body);
  if (err) throw new Error(err);
  const client = requireClient();
  const { data, error } = await client
    .from('messages')
    .insert({
      ...payload,
      body: payload.body.trim(),
    })
    .select('*')
    .single();
  if (error) {
    throw toSupabaseActionError(error, 'Unable to send message.');
  }
  return data as MessageRecord;
}

/**
 * Marks a conversation as read for the active participant.
 */
export async function markConversationRead(conversationId: string, userId: string): Promise<void> {
  const client = requireClient();
  const { error } = await client
    .from('conversation_participants')
    .update({ last_read_at: new Date().toISOString() })
    .eq('conversation_id', conversationId)
    .eq('user_id', userId);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to update read receipt.');
  }
}

/**
 * Loads recent persistent notifications belonging strictly to the current user.
 */
export async function fetchNotifications(userId: string): Promise<NotificationRecord[]> {
  const client = requireClient();
  const { data, error } = await client
    .from('notifications')
    .select('*')
    .eq('recipient_user_id', userId)
    .order('created_at', { ascending: false })
    .limit(60);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to load notifications.');
  }
  return (Array.isArray(data) ? data : []) as NotificationRecord[];
}

/**
 * Marks notification read asynchronously.
 */
export async function markNotificationRead(notificationId: string): Promise<void> {
  const client = requireClient();
  const { error } = await client
    .from('notifications')
    .update({ read_at: new Date().toISOString() })
    .eq('id', notificationId);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to mark notification read.');
  }
}

/**
 * Marks all notifications read asynchronously.
 */
export async function markAllNotificationsRead(userId: string): Promise<void> {
  const client = requireClient();
  const { error } = await client
    .from('notifications')
    .update({ read_at: new Date().toISOString() })
    .eq('recipient_user_id', userId)
    .is('read_at', null);
  if (error) {
    throw toSupabaseActionError(error, 'Unable to mark all notifications read.');
  }
}
