// Free tier values observed in AI Studio for the deployed Helium project.
// These are informational. Only the provider's 429 can pause the scanner.
const dailyLimit = 20;
const minuteLimit = 5;

const pacific = new Intl.DateTimeFormat('en-US', {
  timeZone: 'America/Los_Angeles', year: 'numeric', month: 'numeric', day: 'numeric',
});

// Pacific midnight falls at 07:00 or 08:00 UTC, including on DST change days.
export function nextReset(now: number) {
  const day = 86_400_000;
  const today = pacific.format(now);
  const utcDay = Math.floor(now / day) * day;
  for (const hour of [7, 8, 31, 32]) {
    const candidate = utcDay + hour * 3_600_000;
    if (candidate > now && pacific.format(candidate) !== today) return candidate;
  }
  throw new Error('Missing scanner reset time');
}

export async function scannerUsage(db: D1Database, now = Date.now()) {
  const resetAt = nextReset(now);
  const row = await db.prepare(
    'SELECT requests, retry_at, started_at FROM scanner_usage WHERE reset_at = ?'
  ).bind(resetAt).first<{ requests: number; retry_at: number; started_at: number }>();
  return {
    dailyLimit, minuteLimit, resetAt, requests: row?.requests ?? 0,
    startedAt: row?.started_at ?? null,
    retryAfterSeconds: Math.max(0, Math.ceil(((row?.retry_at ?? 0) - now) / 1000)),
  };
}

// Record each outbound request, including automatic retries. Never infer a
// hard stop from this count because failed calls may not consume quota.
export async function recordUsage(db: D1Database, count: number, retryAt = 0, now = Date.now()) {
  await db.prepare(`
    INSERT INTO scanner_usage (reset_at, requests, retry_at, started_at)
    VALUES (?, ?, ?, ?)
    ON CONFLICT(reset_at) DO UPDATE SET
      requests = requests + excluded.requests, retry_at = MAX(retry_at, excluded.retry_at)
  `).bind(nextReset(now), count, retryAt, now).run();
}

export class ScannerLimit extends Error {
  constructor(readonly retryAt: number, daily: boolean) {
    super(daily ? 'Daily image scan limit reached.' : 'Image scanner rate limit reached.');
  }
}

export async function readScannerLimit(response: Response, now = Date.now()) {
  const header = response.headers.get('Retry-After');
  const seconds = header && /^\d+$/.test(header) ? Number(header) : 0;
  let retryAt = seconds ? now + seconds * 1000 : header ? Date.parse(header) : 0;
  if (!Number.isFinite(retryAt) || retryAt <= now) retryAt = 0;
  // Never forward the raw provider response, project identifiers or credentials.
  const body = await response.json<{ error?: {
    message?: string; details?: { retryDelay?: string; violations?: { quotaId?: string; quotaMetric?: string }[] }[];
  } }>().catch(() => null);
  const details = Array.isArray(body?.error?.details) ? body.error.details : [];
  const daily = /per[ _-]?day|daily/i.test(body?.error?.message ?? '') ||
    details.some(d => Array.isArray(d?.violations) &&
      d.violations.some(v => /per[ _-]?day|daily/i.test([v?.quotaId, v?.quotaMetric].join(' '))));
  if (daily) return new ScannerLimit(nextReset(now), true);
  for (const detail of details) {
    const delay = /^(\d+(?:\.\d+)?)s$/.exec(detail?.retryDelay ?? '');
    if (delay) retryAt = Math.max(retryAt, now + Math.ceil(Number(delay[1]) * 1000));
  }
  return new ScannerLimit(retryAt, false);
}
