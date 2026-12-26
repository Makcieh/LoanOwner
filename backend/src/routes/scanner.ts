import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import {
  parseBillText,
  type ParsedBillItem,
  type ParsedBillResult,
  type ParsedMonthlyBill,
} from '../utils/bill_parser';
import { billMonthFromDueDate, formatBillMonthLabel, roundPesos } from '../utils/gamification';

const GEMINI_VISION_MODEL = 'gemini-helium';
const GEMINI_INTERACTIONS_URL = 'https://generativelanguage.googleapis.com/v1/interactions';

const parseBillRequestSchema = z.object({
  providerHint: z.enum(['spaylater', 'sloan', 'gloan']).default('spaylater'),
  rawText: z.string().max(40000).optional(),
  images: z
    .array(
      z.object({
        base64: z.string().min(20).max(12_000_000),
        mimeType: z.enum(['image/jpeg', 'image/png', 'image/webp']).default('image/jpeg'),
      })
    )
    .max(3)
    .optional(),
});

const BILL_SCAN_RESPONSE_SCHEMA = {
  type: 'object',
  properties: {
    provider: { type: 'string', enum: ['spaylater', 'sloan', 'gloan'] },
    billingDay: { type: 'integer' },
    statementBillMonth: { type: 'string' },
    statementDueDate: { type: 'string' },
    statementCycleLabel: { type: 'string' },
    declaredBillAmount: { type: 'number' },
    bills: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          billMonth: { type: 'string' },
          dueDate: { type: 'string' },
          cycleLabel: { type: 'string' },
          billAmount: { type: 'number' },
          status: { type: 'string', enum: ['overdue', 'unpaid', 'paid'] },
        },
        required: ['dueDate', 'billAmount', 'status'],
      },
    },
    items: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          name: { type: 'string' },
          currentInstallment: { type: 'integer' },
          totalInstallments: { type: 'integer' },
          monthlyAmount: { type: 'number' },
          itemType: { type: 'string', enum: ['product', 'cash_advance'] },
        },
        required: ['name', 'currentInstallment', 'totalInstallments', 'monthlyAmount'],
      },
    },
  },
  required: ['provider', 'bills', 'items'],
};

const BILL_EXTRACTION_PROMPT = `You are a high-precision Philippine bill & loan statement extractor for Shopee SPayLater, SLoan, and GCash GLoan screenshots.
Carefully inspect every uploaded image (which may include a scrolling "Bill Details" screenshot showing [current/total] installment items AND/OR a "My Bills" screenshot showing monthly Overdue/Unpaid bills).
Rules:
1. Extract EVERY single [current/total] installment item shown, preserving exact centavo decimals (e.g. 225.84, 1245.30, 5746.99). Do not skip or merge duplicate Cash Advance rows—each row is a separate installment!
2. Set itemType to "cash_advance" if the row mentions "Cash Advance", "SLoan", or "GLoan"; otherwise "product".
3. Extract EVERY monthly bill shown in "My Bills" (and the header bill in "Bill Details") with ISO dates YYYY-MM-DD (e.g. "Due Date 15 Jan 2027" -> "2027-01-15") and status "overdue", "unpaid", or "paid".
4. billMonth must be YYYY-MM for the statement month (e.g. Nov overdue due 15 Dec 2026 -> "2026-11"; Dec unpaid due 15 Jan 2027 -> "2026-12").
5. billingDay is the day-of-month integer from Due Date (e.g. 15).
6. Never hallucinate items or numbers not clearly visible in the screenshot(s).`;

function getGeminiApiKey(env: Env): string | null {
  const rec = env as unknown as Record<string, string | undefined>;
  const key = rec.GEMINI_API_KEY?.trim();
  return key && key.length > 0 ? key : null;
}

export function extractTextFromInteractionResponse(payload: unknown): string | null {
  if (!payload || typeof payload !== 'object') return null;
  const obj = payload as Record<string, unknown>;
  if (typeof obj.output_text === 'string' && obj.output_text.trim().length > 0) {
    return obj.output_text.trim();
  }

  // Gemini Interactions v1 returns `steps`: [user_input, thought?, model_output, ...].
  // Extract ONLY `model_output` text blocks (never `user_input` or `thought` summaries).
  if (Array.isArray(obj.steps)) {
    const modelSteps = obj.steps.filter(
      (step): step is Record<string, unknown> =>
        Boolean(step) && typeof step === 'object' && (step as Record<string, unknown>).type === 'model_output'
    );
    const texts: string[] = [];
    for (const s of modelSteps) {
      if (typeof s.text === 'string' && s.text.trim().length > 0) {
        texts.push(s.text);
      }
      const parts = Array.isArray(s.content) ? s.content : Array.isArray(s.parts) ? s.parts : [];
      for (const part of parts) {
        if (!part || typeof part !== 'object') continue;
        const p = part as Record<string, unknown>;
        if ((p.type === undefined || p.type === 'text') && typeof p.text === 'string' && p.text.trim().length > 0) {
          texts.push(p.text);
        }
      }
    }
    if (texts.length > 0) return texts.join('\n').trim();
  }

  // Fallback for legacy `outputs` array shape
  if (Array.isArray(obj.outputs)) {
    const texts: string[] = [];
    for (const out of obj.outputs) {
      if (!out || typeof out !== 'object') continue;
      const o = out as Record<string, unknown>;
      if ((o.type === undefined || o.type === 'text') && typeof o.text === 'string' && o.text.trim().length > 0) {
        texts.push(o.text);
      }
    }
    if (texts.length > 0) return texts.join('\n').trim();
  }

  return null;
}

function normalizeGeminiPayload(raw: Record<string, unknown>, providerHint: 'spaylater' | 'sloan' | 'gloan'): ParsedBillResult {
  const providerRaw = typeof raw.provider === 'string' ? raw.provider.toLowerCase() : providerHint;
  const provider: 'spaylater' | 'sloan' | 'gloan' =
    providerRaw === 'sloan' || providerRaw === 'gloan' || providerRaw === 'spaylater' ? providerRaw : providerHint;

  const statementDueDate =
    typeof raw.statementDueDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(raw.statementDueDate)
      ? raw.statementDueDate
      : null;
  const statementCycleLabel = typeof raw.statementCycleLabel === 'string' ? raw.statementCycleLabel.trim() : '';
  const declaredBillAmount =
    typeof raw.declaredBillAmount === 'number' && raw.declaredBillAmount > 0
      ? roundPesos(raw.declaredBillAmount)
      : null;

  const billsByMonth = new Map<string, ParsedMonthlyBill>();
  const rawBills = Array.isArray(raw.bills) ? raw.bills : [];
  for (const entry of rawBills) {
    if (!entry || typeof entry !== 'object') continue;
    const b = entry as Record<string, unknown>;
    const dueDate = typeof b.dueDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(b.dueDate) ? b.dueDate : null;
    const billAmount = typeof b.billAmount === 'number' ? roundPesos(b.billAmount) : 0;
    if (!dueDate || billAmount <= 0) continue;
    const billMonth =
      typeof b.billMonth === 'string' && /^\d{4}-\d{2}$/.test(b.billMonth)
        ? b.billMonth
        : billMonthFromDueDate(dueDate, provider === 'spaylater');
    const statusRaw = typeof b.status === 'string' ? b.status.toLowerCase() : 'unpaid';
    const status: 'overdue' | 'unpaid' | 'paid' =
      statusRaw === 'overdue' || statusRaw === 'paid' ? statusRaw : 'unpaid';
    billsByMonth.set(billMonth, {
      billMonth,
      monthLabel: formatBillMonthLabel(billMonth),
      dueDate,
      cycleLabel: typeof b.cycleLabel === 'string' ? b.cycleLabel.trim() : '',
      billAmount,
      status,
      isManualOverride: true,
    });
  }

  const bills = [...billsByMonth.values()].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  const defaultDueDate =
    statementDueDate ??
    bills.find((b) => b.status === 'unpaid')?.dueDate ??
    bills[0]?.dueDate ??
    new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);

  const items: ParsedBillItem[] = [];
  const rawItems = Array.isArray(raw.items) ? raw.items : [];
  for (const entry of rawItems) {
    if (!entry || typeof entry !== 'object') continue;
    const it = entry as Record<string, unknown>;
    const name = typeof it.name === 'string' ? it.name.trim() : '';
    const monthlyAmount = typeof it.monthlyAmount === 'number' ? roundPesos(it.monthlyAmount) : 0;
    if (!name || monthlyAmount <= 0) continue;
    const currentInstallment = Math.max(1, Math.round(Number(it.currentInstallment) || 1));
    const totalInstallments = Math.max(currentInstallment, Math.min(120, Math.round(Number(it.totalInstallments) || 1)));
    const paidInstallments = Math.max(0, currentInstallment - 1);
    const remainingTerms = Math.max(1, totalInstallments - paidInstallments);
    const itemType: 'product' | 'cash_advance' =
      it.itemType === 'cash_advance' || /cash advance|sloan|gloan/i.test(name) ? 'cash_advance' : 'product';

    items.push({
      name: name.slice(0, 100),
      currentInstallment,
      totalInstallments,
      paidInstallments,
      monthlyAmount,
      remainingAmount: roundPesos(monthlyAmount * remainingTerms),
      itemType,
      dueDate: defaultDueDate,
    });
  }

  const itemsMonthlySum = roundPesos(items.reduce((s, item) => s + item.monthlyAmount, 0));
  const billsTotalUnpaid = roundPesos(
    bills.filter((b) => b.status !== 'paid').reduce((s, b) => s + b.billAmount, 0)
  );
  const parsedDay =
    typeof raw.billingDay === 'number' && raw.billingDay >= 1 && raw.billingDay <= 31
      ? Math.round(raw.billingDay)
      : Number(defaultDueDate.slice(8, 10)) || 15;

  const statementBillMonth =
    typeof raw.statementBillMonth === 'string' && /^\d{4}-\d{2}$/.test(raw.statementBillMonth)
      ? raw.statementBillMonth
      : statementDueDate
        ? billMonthFromDueDate(statementDueDate, provider === 'spaylater')
        : null;

  const warnings: string[] = [];
  if (declaredBillAmount && items.length > 0 && Math.abs(itemsMonthlySum - declaredBillAmount) > 1) {
    warnings.push(
      `Extracted ${items.length} items totaling ₱${itemsMonthlySum.toFixed(2)}, while the bill header states ₱${declaredBillAmount.toFixed(2)}. Review items before importing.`
    );
  }

  return {
    provider,
    billingDay: parsedDay,
    statementBillMonth,
    statementDueDate,
    statementCycleLabel,
    declaredBillAmount,
    items,
    bills,
    itemsMonthlySum,
    billsTotalUnpaid,
    warnings,
  };
}

export const scannerRoutes = new Hono<AppEnv>();
scannerRoutes.use('*', requireAuth);

scannerRoutes.get('/status', (c) => {
  return c.json({
    visionConfigured: getGeminiApiKey(c.env) !== null,
    model: GEMINI_VISION_MODEL,
    supportedProviders: ['spaylater', 'sloan', 'gloan'],
  });
});

scannerRoutes.post('/parse-bill', async (c) => {
  const body = await c.req.json().catch(() => null);
  const parsed = parseBillRequestSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid bill scan payload', details: parsed.error.flatten() }, 400);
  }

  const { images, rawText, providerHint } = parsed.data;
  const hasImages = Array.isArray(images) && images.length > 0;
  const hasText = typeof rawText === 'string' && rawText.trim().length > 0;

  if (!hasImages && !hasText) {
    return c.json({ error: 'Upload at least one bill screenshot or paste bill text.' }, 400);
  }

  // Fast deterministic text parsing (zero API key required!)
  if (!hasImages && hasText) {
    const result = parseBillText(rawText, providerHint);
    return c.json({
      source: 'text-parser',
      visionConfigured: getGeminiApiKey(c.env) !== null,
      result,
    });
  }

  // Image scanning via Gemini Interactions API (`gemini-helium`)
  const apiKey = getGeminiApiKey(c.env);
  if (!apiKey) {
    return c.json(
      {
        error:
          'Automatic image scanning requires GEMINI_API_KEY on the Cloudflare Worker. Set it via `npx wrangler secret put GEMINI_API_KEY`, or use Paste Bill Text for instant parsing.',
        visionConfigured: false,
      },
      503
    );
  }

  const inputParts: Array<Record<string, unknown>> = [
    {
      type: 'text',
      text: `${BILL_EXTRACTION_PROMPT}\nProvider hint: ${providerHint}.${hasText ? `\nAdditional user text:\n${rawText}` : ''}`,
    },
    ...(images ?? []).map((img) => ({
      type: 'image',
      data: img.base64.replace(/^data:image\/[a-z]+;base64,/i, ''),
      mime_type: img.mimeType,
      resolution: 'high',
    })),
  ];

  const geminiRes = await fetch(GEMINI_INTERACTIONS_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-goog-api-key': apiKey,
    },
    body: JSON.stringify({
      model: GEMINI_VISION_MODEL,
      store: false,
      input: inputParts,
      response_format: {
        type: 'text',
        mime_type: 'application/json',
        schema: BILL_SCAN_RESPONSE_SCHEMA,
      },
    }),
  });

  if (!geminiRes.ok) {
    const errText = await geminiRes.text().catch(() => '');
    console.error(
      JSON.stringify({
        message: 'gemini bill scan failed',
        status: geminiRes.status,
        detail: errText.slice(0, 400),
      })
    );
    const userMessage =
      geminiRes.status === 401 || geminiRes.status === 403
        ? 'Gemini API key was rejected. Verify GEMINI_API_KEY in Cloudflare Worker secrets.'
        : geminiRes.status === 429
          ? 'Gemini OCR rate limit reached. Wait a moment and retry, or use Paste Bill Text.'
          : 'Could not scan screenshot right now. Please try a clearer screenshot or use Paste Bill Text.';
    return c.json(
      {
        error: userMessage,
        visionConfigured: true,
      },
      geminiRes.status === 429 ? 429 : 502
    );
  }

  const interactionJson = await geminiRes.json().catch(() => null);
  const outputText = extractTextFromInteractionResponse(interactionJson);
  if (!outputText) {
    return c.json({ error: 'Scanner returned an empty response. Try a clearer scrolling screenshot.' }, 502);
  }

  try {
    const cleanedJson = outputText.replace(/^```(?:json)?\s*/i, '').replace(/```\s*$/i, '').trim();
    const extracted = JSON.parse(cleanedJson) as Record<string, unknown>;
    const result = normalizeGeminiPayload(extracted, providerHint);
    return c.json({
      source: 'gemini-vision',
      model: GEMINI_VISION_MODEL,
      visionConfigured: true,
      result,
    });
  } catch {
    return c.json({ error: 'Unable to structure the scanned screenshot. Try Paste Bill Text or retake the screenshot.' }, 502);
  }
});
