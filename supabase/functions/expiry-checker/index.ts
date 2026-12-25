import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import {
  DEFAULT_PREFERENCES,
  evaluateItemAlert,
  type ItemRow,
  type NotificationPreferenceRow,
} from './scheduler_logic.ts';

interface DeviceTokenRow {
  id: string;
  user_id: string;
  token: string;
  platform: 'android' | 'ios';
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

function loadServiceAccount(): ServiceAccount | null {
  const rawJson = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (rawJson) {
    return JSON.parse(rawJson) as ServiceAccount;
  }
  const projectId = Deno.env.get('FIREBASE_PROJECT_ID');
  const clientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL');
  const privateKey = Deno.env.get('FIREBASE_PRIVATE_KEY')?.replace(/\\n/g, '\n');
  if (projectId && clientEmail && privateKey) {
    return {
      project_id: projectId,
      client_email: clientEmail,
      private_key: privateKey,
    };
  }
  return null;
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function importPkcs8PrivateKey(pem: string): Promise<CryptoKey> {
  const cleaned = pem
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const binary = atob(cleaned);
  const der = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    der[i] = binary.charCodeAt(i);
  }
  return crypto.subtle.importKey(
    'pkcs8',
    der.buffer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
}

async function fetchFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const unsigned = `${header}.${claim}`;
  const key = await importPkcs8PrivateKey(sa.private_key);
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      'RSASSA-PKCS1-v1_5',
      key,
      new TextEncoder().encode(unsigned),
    ),
  );
  const jwt = `${unsigned}.${base64UrlEncode(sig)}`;

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });
  if (!res.ok) {
    throw new Error(`OAuth token exchange failed: ${res.status} ${await res.text()}`);
  }
  const data = (await res.json()) as { access_token: string };
  return data.access_token;
}

async function sendFcmMessage(params: {
  projectId: string;
  accessToken: string;
  deviceToken: string;
  title: string;
  body: string;
  idempotencyKey: string;
  itemId: string;
  alertType: string;
}): Promise<{ ok: boolean; unregistered?: boolean; error?: string }> {
  const endpoint =
    `https://fcm.googleapis.com/v1/projects/${params.projectId}/messages:send`;

  const response = await fetch(endpoint, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${params.accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      message: {
        token: params.deviceToken,
        notification: {
          title: params.title,
          body: params.body,
        },
        data: {
          idempotency_key: params.idempotencyKey,
          item_id: params.itemId,
          alert_type: params.alertType,
        },
        android: {
          priority: 'HIGH',
          notification: {
            channel_id: 'expiryx_reminders',
          },
        },
        apns: {
          payload: {
            aps: {
              sound: 'default',
            },
          },
        },
      },
    }),
  });

  if (response.ok) {
    return { ok: true };
  }

  const text = await response.text();
  const isUnregistered =
    response.status === 404 || text.includes('UNREGISTERED');
  return {
    ok: false,
    unregistered: isUnregistered,
    error: `FCM HTTP ${response.status}: ${text}`,
  };
}

Deno.serve(async (req: Request) => {
  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const cronSecret = Deno.env.get('CRON_SECRET');

  if (!supabaseUrl || !serviceRoleKey) {
    return new Response(
      JSON.stringify({ error: 'Missing Supabase server credentials.' }),
      { status: 500, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Authorize caller via CRON_SECRET or service_role bearer token.
  const authHeader = req.headers.get('Authorization') ?? '';
  const bearer = authHeader.replace(/^Bearer\s+/i, '').trim();
  const isAuthorized =
    (cronSecret && bearer === cronSecret) || bearer === serviceRoleKey;
  if (!isAuthorized) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  const now = new Date();
  const url = new URL(req.url);
  const bypassTimeWindow = url.searchParams.get('force_window') === 'true';

  // 1. Retrieve eligible active items.
  const { data: items, error: itemsError } = await supabase
    .from('items')
    .select('id, user_id, name, category, expiry_date, status')
    .eq('status', 'active');

  if (itemsError) {
    return new Response(JSON.stringify({ error: itemsError.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const activeItems = (items ?? []) as ItemRow[];
  if (activeItems.length === 0) {
    return new Response(
      JSON.stringify({ checked: 0, sent: 0, skipped: 0 }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // 2. Load preferences and active device tokens for affected users.
  const userIds = [...new Set(activeItems.map((i) => i.user_id))];

  const [{ data: prefRows }, { data: tokenRows }] = await Promise.all([
    supabase
      .from('notification_preferences')
      .select('*')
      .in('user_id', userIds),
    supabase
      .from('device_tokens')
      .select('id, user_id, token, platform')
      .in('user_id', userIds)
      .eq('is_active', true),
  ]);

  const prefsByUser = new Map<string, NotificationPreferenceRow>();
  for (const row of (prefRows ?? []) as NotificationPreferenceRow[]) {
    prefsByUser.set(row.user_id, row);
  }

  const tokensByUser = new Map<string, DeviceTokenRow[]>();
  for (const row of (tokenRows ?? []) as DeviceTokenRow[]) {
    const existing = tokensByUser.get(row.user_id) ?? [];
    existing.push(row);
    tokensByUser.set(row.user_id, existing);
  }

  const serviceAccount = loadServiceAccount();
  let fcmAccessToken: string | null = null;
  if (serviceAccount) {
    fcmAccessToken = await fetchFcmAccessToken(serviceAccount);
  }

  let sentCount = 0;
  let skippedCount = 0;
  let failedCount = 0;

  // 3. Evaluate each item, deduplicate via sent_notifications, re-verify status, and send push.
  for (const item of activeItems) {
    const userPrefs = prefsByUser.get(item.user_id) ?? DEFAULT_PREFERENCES;
    const alert = evaluateItemAlert(
      item,
      userPrefs,
      now,
      !bypassTimeWindow,
    );
    if (!alert) continue;

    // Duplicate check before delivery.
    const { data: existingLedger } = await supabase
      .from('sent_notifications')
      .select('id')
      .eq('idempotency_key', alert.idempotencyKey)
      .maybeSingle();

    if (existingLedger) {
      skippedCount++;
      continue;
    }

    // Re-verify item's current status immediately before sending.
    const { data: latestItem } = await supabase
      .from('items')
      .select('status')
      .eq('id', item.id)
      .maybeSingle();

    if (!latestItem || latestItem.status !== 'active') {
      skippedCount++;
      continue;
    }

    const userTokens = tokensByUser.get(item.user_id) ?? [];
    if (!serviceAccount || !fcmAccessToken || userTokens.length === 0) {
      const { error: insertErr } = await supabase
        .from('sent_notifications')
        .insert({
          user_id: alert.userId,
          item_id: alert.itemId,
          alert_type: alert.alertType,
          expiry_date: alert.expiryDate,
          idempotency_key: alert.idempotencyKey,
          channel: 'fcm',
          title: alert.title,
          body: alert.body,
          status: 'skipped',
          error_message:
            userTokens.length === 0
              ? 'No active device tokens registered.'
              : 'FCM service account not configured.',
        });
      if (!insertErr) skippedCount++;
      continue;
    }

    let deliveredAny = false;
    let lastError: string | null = null;
    let channel: 'fcm' | 'apns' = 'fcm';

    for (const target of userTokens) {
      channel = target.platform === 'ios' ? 'apns' : 'fcm';
      const result = await sendFcmMessage({
        projectId: serviceAccount.project_id,
        accessToken: fcmAccessToken,
        deviceToken: target.token,
        title: alert.title,
        body: alert.body,
        idempotencyKey: alert.idempotencyKey,
        itemId: alert.itemId,
        alertType: alert.alertType,
      });

      if (result.ok) {
        deliveredAny = true;
      } else {
        lastError = result.error ?? 'Unknown FCM delivery error';
        if (result.unregistered) {
          await supabase
            .from('device_tokens')
            .update({ is_active: false })
            .eq('id', target.id);
        }
      }
    }

    const { error: logErr } = await supabase.from('sent_notifications').insert({
      user_id: alert.userId,
      item_id: alert.itemId,
      alert_type: alert.alertType,
      expiry_date: alert.expiryDate,
      idempotency_key: alert.idempotencyKey,
      channel,
      title: alert.title,
      body: alert.body,
      status: deliveredAny ? 'sent' : 'failed',
      error_message: deliveredAny ? null : lastError,
    });

    if (logErr) {
      // Unique constraint violation means another concurrent worker handled it.
      skippedCount++;
    } else if (deliveredAny) {
      sentCount++;
    } else {
      failedCount++;
    }
  }

  return new Response(
    JSON.stringify({
      checked: activeItems.length,
      sent: sentCount,
      skipped: skippedCount,
      failed: failedCount,
    }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
