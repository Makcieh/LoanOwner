import { env } from 'cloudflare:workers';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { signJwt } from '../src/auth';
import { scannerRoutes } from '../src/routes/scanner';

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
    return vi.spyOn(globalThis, 'fetch').mockResolvedValue(Response.json({
      steps: [{ type: 'model_output', content: [{ type: 'text', text: JSON.stringify({ pages }) }] }],
    }));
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
    expect(req.input.filter((p: { type: string }) => p.type === 'image')).toHaveLength(2);
    expect(req.response_format.schema.required).toEqual(['pages']);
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
