import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { nextReset } from '../src/utils/scanner_usage';
import { beforeEach, beforeAll, afterEach, describe, expect, it, vi } from 'vitest';
import { signJwt } from '../src/auth';
import { scannerRoutes } from '../src/routes/scanner';

beforeAll(async () => {
  const { TEST_MIGRATIONS } = env as unknown as { TEST_MIGRATIONS: Array<{ name: string; queries: string[] }> };
  await applyD1Migrations(env.DB, TEST_MIGRATIONS);
});

beforeEach(async () => {
  await env.DB.prepare('DELETE FROM scanner_usage').run();
});

const image = {
  mimeType: 'image/png',
  base64: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
};

async function scan(providerHint = 'gloan', images = [image]) {
  const bindings = { ...env, JWT_SECRET: 'test-only-scanner-secret-for-signing', GEMINI_API_KEY: 'test-only' };
  const token = await signJwt('scanner', 'scanner@example.com', bindings.JWT_SECRET);
  return scannerRoutes.request('/parse-bill', {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ providerHint, images }),
  }, bindings);
}

function geminiResponse(loans: unknown[]) {
  return Response.json({
    steps: [{ type: 'model_output', content: [{ type: 'text', text: JSON.stringify({ loans }) }] }],
  });
}

describe('TikTok PayLater scanning', () => {
  afterEach(() => vi.restoreAllMocks());
  const row = { name: 'Blue notebook', amount: 41.25, current: 2, total: 6, date: 'Oct 5', refund: false };
  const header = { dueDate: '2027-01-05', amountDue: 140.75, totalStatement: 141.30, cycle: 'Nov 20 - Dec 19' };
  function respond(pages: unknown[]) {
    const mock = vi.spyOn(globalThis, 'fetch');
    for (const page of pages) {
      mock.mockResolvedValueOnce(Response.json({ output_text: JSON.stringify(page) }));
    }
    return mock;
  }

  it('combines overlapping screenshots and respects refunds visible on only one page', async () => {
    const cropped = { ...row, name: 'Camping chair...', amount: 64.90, date: '' };
    const full = { ...cropped, name: 'Camping chair XL', date: 'Oct 1', refund: true };
    const second = { ...row, name: 'Pen set', amount: 100.05, current: 3 };
    const mock = respond([
      { ...header, rows: [row, second, { ...row, refund: true, name: 'Refunded bag' }, cropped] },
      { dueDate: header.dueDate, rows: [row, second, full] },
    ]);
    const res = await scan('tiktok', [image, image]);
    const req = JSON.parse(mock.mock.calls[0][1]!.body as string);
    expect(mock).toHaveBeenCalledTimes(2);
    expect(req.input.filter((p: { type: string }) => p.type === 'image')).toHaveLength(1);
    expect(req.response_format.schema.required).toEqual(['rows']);
    expect(res.status).toBe(200);
    const { result } = await res.json<{ result: { items: unknown[]; warnings: string[] } }>();
    expect(result).toMatchObject({
      provider: 'tiktok', billingDay: 5, statementBillMonth: '2027-01', itemsMonthlySum: 141.30,
      bills: [{ billAmount: 140.75, dueDate: '2027-01-05', cycleLabel: header.cycle }],
      items: [{ paidInstallments: 1, remainingAmount: 206.25 }, { paidInstallments: 2, remainingAmount: 400.20 }],
    });
    expect(result.warnings.join(' ')).toContain('Refund (2)');
    expect(result.warnings.join(' ')).toContain('141.30');
  });

  it('keeps separate purchases and counts identical rows on one page', async () => {
    respond([{ ...header, rows: [row, row] }, { rows: [row, { ...row, date: 'Oct 6' }] }]);
    const res = await scan('tiktok', [image, image]);
    expect((await res.json<{ result: { items: unknown[] } }>()).result.items).toHaveLength(3);
  });

  it('retries only a stalled page and still merges all rows in upload order', async () => {
    const first = { ...image, base64: image.base64 + 'AAAA' };
    const deadline = new AbortController();
    vi.spyOn(AbortSignal, 'timeout').mockReturnValueOnce(deadline.signal);
    const mock = vi.spyOn(globalThis, 'fetch')
      .mockImplementationOnce(async (_, options) => new Response(new ReadableStream({
        start(controller) {
          options!.signal!.addEventListener('abort', () => controller.error(new Error('timeout')));
        },
      })))
      .mockImplementationOnce(async () => {
        deadline.abort();
        return Response.json({ output_text: JSON.stringify({ rows: [row] }) });
      })
      .mockResolvedValueOnce(Response.json({ output_text: JSON.stringify({ ...header, rows: [row] }) }));
    const res = await scan('tiktok', [first, image]);
    expect(res.status).toBe(200);
    const bodies = mock.mock.calls.map(call => JSON.parse(call[1]!.body as string));
    expect(bodies.map(b => b.input[1].data)).toEqual([first.base64, image.base64, first.base64]);
    expect(bodies[2].model).toBe('gemini-helium');
    expect(AbortSignal.timeout).toHaveBeenCalledWith(27_000);
    expect(AbortSignal.timeout).toHaveBeenCalledWith(21_000);
    expect((await res.json<{result: {items: unknown[]}}>()).result.items).toHaveLength(1);
  });

  it('does not return a partial statement after both attempts time out', async () => {
    const mock = vi.spyOn(globalThis, 'fetch');
    for (let i = 0; i < 2; i++) {
      const deadline = new AbortController();
      vi.spyOn(AbortSignal, 'timeout').mockReturnValueOnce(deadline.signal);
      mock.mockImplementationOnce(async () => {
        deadline.abort();
        throw new Error('timeout');
      });
    }
    const res = await scan('tiktok');
    expect(res.status).toBe(504);
    expect(await res.text()).toContain('Screenshot 1');
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it('does not retry a rate limit or access denial', async () => {
    const mock = vi.spyOn(globalThis, 'fetch')
      .mockResolvedValueOnce(new Response(null, { status: 429 }))
      .mockResolvedValueOnce(new Response(null, { status: 403 }));
    expect((await scan('tiktok')).status).toBe(429);
    expect((await scan('tiktok')).status).toBe(502);
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it('rejects mixed statements and missing amount due', async () => {
    respond([{ ...header, rows: [] }, { ...header, dueDate: '2027-02-05', rows: [row] }]);
    expect((await scan('tiktok', [image, image])).status).toBe(422);
    respond([{ dueDate: header.dueDate, totalStatement: 545, rows: [row] }]);
    expect((await scan('tiktok')).status).toBe(422);
  });
});

describe('GLoan screenshot scanning', () => {
  afterEach(() => vi.restoreAllMocks());

  it('requests a compact summary and retains the full balance when only one row is visible', async () => {
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(geminiResponse([{
      monthlyDue: 314.06,
      installmentPrincipal: 163.26,
      totalPayable: 2827.70,
      termMonths: 9,
      nextDueDate: '2026-12-29',
      bills: [{ dueDate: '2026-12-29', billAmount: 314.06, status: 'unpaid' }],
    }]));
    const response = await scan();
    expect(response.status).toBe(200);
    const options = fetchMock.mock.calls[0][1]!;
    expect(options.signal).toBeInstanceOf(AbortSignal);
    const request = JSON.parse(options.body as string);
    expect(request.generation_config.thinking_level).toBe('minimal');
    expect(request.response_format.schema.required).toEqual(['loans']);
    expect(request.input[1]).toMatchObject({ type: 'image', data: image.base64, mime_type: image.mimeType });
    const { result } = await response.json<{ result: { loans: Array<{ bills: unknown[] }> } }>();
    expect(result.loans[0]).toMatchObject({
      provider: 'gloan', principalAmount: 1469.34, totalPayable: 2827.70, monthlyDue: 314.06,
    });
    expect(result.loans[0].bills).toHaveLength(9);
  });

  it('rejects unreadable results without creating a fictitious loan', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValue(geminiResponse([{}]));
    const response = await scan();
    expect(response.status).toBe(422);
    expect(await response.text()).toContain('Payment Schedule');
  });

  it('returns a retryable timeout if Gemini stalls while streaming its response', async () => {
    const deadline = new AbortController();
    const timeout = vi.spyOn(AbortSignal, 'timeout').mockReturnValue(deadline.signal);
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (_, options) => {
      return new Response(new ReadableStream({
        start(controller) {
          options!.signal!.addEventListener('abort', () => controller.error(new Error('timeout')));
          deadline.abort();
        },
      }));
    });
    const response = await scan();
    expect(timeout).toHaveBeenCalledWith(25_000);
    expect(response.status).toBe(504);
    expect(await response.text()).toContain('timed out');
  });
});

describe('shared image scanner limits', () => {
  afterEach(() => vi.restoreAllMocks());

  it('resets at midnight Pacific, including DST boundaries', () => {
    for (const [start, expected] of [
      ['2026-12-28T07:59Z','2026-12-28T08:00Z'],
      ['2026-03-08T08:00Z','2026-03-09T07:00Z'],
      ['2026-11-01T07:00Z','2026-11-02T08:00Z'],
    ]) expect(nextReset(Date.parse(start))).toBe(Date.parse(expected));
  });

  it('shares a daily pause across providers without sending more images or blocking text', async () => {
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(Response.json({
      error: { message: 'secret', details: [{ violations: [{ quotaId: 'RequestsPerDayPerProject' }] }, { retryDelay: '3s' }] },
    }, {status: 429}));
    const res = await scan('tiktok');
    expect(res.status).toBe(429);
    const body = await res.json<{error: string; usage: {resetAt: number}}>();
    expect(body.error).toContain('Daily');
    expect(JSON.stringify(body)).not.toContain('secret');
    expect(body.usage.resetAt).toBe(nextReset(Date.now()));
    expect((await scan()).status).toBe(429);
    const bindings = { ...env, JWT_SECRET: 'test-only-scanner-secret-for-signing', GEMINI_API_KEY: 'test-only' };
    const token = await signJwt('scanner', 'scanner@example.com', bindings.JWT_SECRET);
    const headers = { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' };
    const text = await scannerRoutes.request('/parse-bill', {
      method: 'POST', headers, body: JSON.stringify({rawText: 'Total amount due PHP 120.00', providerHint: 'spaylater'}),
    }, bindings);
    expect(text.status).toBe(200);
    const status = await scannerRoutes.request('/status', {headers}, bindings);
    expect(await status.json()).toMatchObject({usage: {requests: 1, dailyLimit: 20, minuteLimit: 5}});
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('preserves retry guidance on non-TikTok scans', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(Response.json({
      error: { details: [{ retryDelay: '43.1s' }] },
    }, {status: 429, headers: {'Retry-After': '20'}}));
    const res = await scan();
    expect(res.status).toBe(429);
    expect(Number(res.headers.get('Retry-After'))).toBeGreaterThanOrEqual(43);
    expect(Number(res.headers.get('Retry-After'))).toBeLessThanOrEqual(44);
  });
});
