import { applyD1Migrations, SELF } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';
import { extractTextFromInteractionResponse } from '../src/routes/scanner';

declare module 'cloudflare:workers' {
  interface Env {
    TEST_MIGRATIONS?: Array<{ name: string; queries: string[] }>;
  }
}

async function apiFetch(path: string, init: RequestInit = {}, token?: string) {
  const headers = new Headers(init.headers);
  if (init.body && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json');
  }
  if (token) {
    headers.set('Authorization', `Bearer ${token}`);
  }
  return SELF.fetch(`https://loanowner.test${path}`, {
    ...init,
    headers,
  });
}

describe('LoanOwner v0.1 Cloudflare Workers + D1 API', () => {
  beforeAll(async () => {
    const migrations = (env as unknown as { TEST_MIGRATIONS: Array<{ name: string; queries: string[] }> })
      .TEST_MIGRATIONS;
    await applyD1Migrations(env.DB, migrations);
  });

  it('serves health check without auth', async () => {
    const res = await apiFetch('/api/health');
    expect(res.status).toBe(200);
    const body = (await res.json()) as { ok: boolean; service: string };
    expect(body.ok).toBe(true);
    expect(body.service).toBe('LoanOwner API');
  });

  it('rejects unauthenticated requests to protected routes', async () => {
    const res = await apiFetch('/api/lands');
    expect(res.status).toBe(401);
  });

  it('registers a clean v0.1 user with zero sample data, validates duplicate/signin, and /me', async () => {
    const signupRes = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Ariana Cruz',
        email: 'ariana@loanowner.app',
        password: 'securepassword123',
      }),
    });
    expect(signupRes.status).toBe(201);
    const signupJson = (await signupRes.json()) as {
      token: string;
      user: { id: string; initials: string; worldLevel: number; xp: number; streakDays: number };
    };
    expect(signupJson.token).toBeTruthy();
    expect(signupJson.user.initials).toBe('AC');
    expect(signupJson.user.worldLevel).toBe(1);
    expect(signupJson.user.xp).toBe(0);
    expect(signupJson.user.streakDays).toBe(0);

    // Clean v0.1 start: zero sample lands, zero sample payments, zero sample notifications, 1 self caretaker
    const landsRes = await apiFetch('/api/lands', {}, signupJson.token);
    const landsJson = (await landsRes.json()) as { lands: unknown[]; summary: { activeLoanBalance: number } };
    expect(landsJson.lands).toHaveLength(0);
    expect(landsJson.summary.activeLoanBalance).toBe(0);

    const dupRes = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Ariana Cruz',
        email: 'ariana@loanowner.app',
        password: 'securepassword123',
      }),
    });
    expect(dupRes.status).toBe(409);

    const badLoginRes = await apiFetch('/api/auth/signin', {
      method: 'POST',
      body: JSON.stringify({
        email: 'ariana@loanowner.app',
        password: 'wrongpassword',
      }),
    });
    expect(badLoginRes.status).toBe(401);

    const loginRes = await apiFetch('/api/auth/signin', {
      method: 'POST',
      body: JSON.stringify({
        email: 'ariana@loanowner.app',
        password: 'securepassword123',
      }),
    });
    expect(loginRes.status).toBe(200);
    const loginJson = (await loginRes.json()) as { token: string };

    const meRes = await apiFetch('/api/auth/me', {}, loginJson.token);
    expect(meRes.status).toBe(200);
    const meJson = (await meRes.json()) as { user: { email: string } };
    expect(meJson.user.email).toBe('ariana@loanowner.app');
  });

  it('supports full gamified v0.1 workflow from an empty user account', async () => {
    const signupRes = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Mark Reyes',
        email: 'mark@loanowner.app',
        password: 'strongpassword123',
      }),
    });
    expect(signupRes.status).toBe(201);
    const { token } = (await signupRes.json()) as { token: string };

    // 1. Starts empty: 0 lands, 1 caretaker (self), 0 notifications
    const initLandsRes = await apiFetch('/api/lands', {}, token);
    const initLands = (await initLandsRes.json()) as { lands: unknown[] };
    expect(initLands.lands).toHaveLength(0);

    const initOwnersRes = await apiFetch('/api/owners', {}, token);
    const initOwners = (await initOwnersRes.json()) as { summary: { activeCaretakers: number } };
    expect(initOwners.summary.activeCaretakers).toBe(1);

    const initNotifRes = await apiFetch('/api/notifications', {}, token);
    const initNotifs = (await initNotifRes.json()) as { unreadCount: number; notifications: unknown[] };
    expect(initNotifs.unreadCount).toBe(0);
    expect(initNotifs.notifications).toHaveLength(0);

    // 2. Claim First Land -> advances "Claim Your First Land" quest to ready
    const createRes = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'My First Farm',
          purpose: 'Home Equipment',
          category: 'my_lands',
          structureType: 'farm',
          totalAmount: 10000,
          monthlyDue: 2500,
          dueDate: new Date(Date.now() + 20 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10),
          products: [
            { name: 'Item A', amount: 4000 },
            { name: 'Item B', amount: 6000 },
          ],
        }),
      },
      token
    );
    expect(createRes.status).toBe(201);
    const createdJson = (await createRes.json()) as {
      land: { id: string; name: string; stage: number; products: Array<{ name: string; amount: number }> };
    };
    expect(createdJson.land.name).toBe('My First Farm');
    expect(createdJson.land.stage).toBe(1);
    expect(createdJson.land.products).toHaveLength(2);

    // 3. Log Payment (₱4,000) -> evolves Stage 1 -> Stage 2 + earns +400 XP + milestone notification
    const payRes = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({
          landId: createdJson.land.id,
          amount: 4000,
          method: 'GCash',
          referenceNote: 'Ref #1001',
        }),
      },
      token
    );
    expect(payRes.status).toBe(201);
    const payJson = (await payRes.json()) as {
      land: { paidAmount: number; stage: number; stageLabel: string };
      worldProgress: { xpEarned: number; stageUpgraded: boolean; newStage: number };
    };
    expect(payJson.land.paidAmount).toBe(4000);
    expect(payJson.land.stage).toBe(2);
    expect(payJson.land.stageLabel).toBe('Developing');
    expect(payJson.worldProgress.xpEarned).toBe(400);
    expect(payJson.worldProgress.stageUpgraded).toBe(true);

    // 4. Land Detail includes logged payment
    const detailRes = await apiFetch(`/api/lands/${createdJson.land.id}`, {}, token);
    expect(detailRes.status).toBe(200);
    const detailJson = (await detailRes.json()) as { payments: Array<{ amount: number }> };
    expect(detailJson.payments.some((p) => p.amount === 4000)).toBe(true);

    // 5. Invite Caretaker & assign to land
    const inviteRes = await apiFetch(
      '/api/owners',
      {
        method: 'POST',
        body: JSON.stringify({ name: 'Liza Cruz', roleTitle: 'Co-borrower' }),
      },
      token
    );
    expect(inviteRes.status).toBe(201);
    const { caretaker } = (await inviteRes.json()) as { caretaker: { id: string; initials: string } };
    expect(caretaker.initials).toBe('LC');

    const assignRes = await apiFetch(
      `/api/lands/${createdJson.land.id}/owners`,
      {
        method: 'POST',
        body: JSON.stringify({ caretakerId: caretaker.id, shareAmount: 5000, roleLabel: 'Co-borrower' }),
      },
      token
    );
    expect(assignRes.status).toBe(201);

    // 6. Claim "Claim Your First Land" quest (+150 XP -> total 550 XP -> Level 2!)
    const questsRes = await apiFetch('/api/quests', {}, token);
    expect(questsRes.status).toBe(200);
    const questsJson = (await questsRes.json()) as {
      quests: Array<{ id: string; title: string; status: string }>;
    };
    const firstLandQuest = questsJson.quests.find((q) => q.title === 'Claim Your First Land');
    expect(firstLandQuest?.status).toBe('ready');

    const claimRes = await apiFetch(`/api/quests/${firstLandQuest!.id}/claim`, { method: 'POST' }, token);
    expect(claimRes.status).toBe(200);
    const claimJson = (await claimRes.json()) as { claimed: boolean; xpAwarded: number; worldLevel: number };
    expect(claimJson.claimed).toBe(true);
    expect(claimJson.xpAwarded).toBe(150);
    expect(claimJson.worldLevel).toBe(2);

    // Duplicate claim rejected
    const claimAgain = await apiFetch(`/api/quests/${firstLandQuest!.id}/claim`, { method: 'POST' }, token);
    expect(claimAgain.status).toBe(409);

    // 7. World Upgrades: unlock Master Builder (400 XP) and equip
    const upgradesRes = await apiFetch('/api/upgrades', {}, token);
    expect(upgradesRes.status).toBe(200);
    const upgradesJson = (await upgradesRes.json()) as {
      caretakers: Array<{ id: string; slug: string; unlocked: boolean }>;
    };
    const builder = upgradesJson.caretakers.find((u) => u.slug === 'master-builder');
    expect(builder?.unlocked).toBe(false);

    const unlockRes = await apiFetch(`/api/upgrades/${builder!.id}/unlock`, { method: 'POST' }, token);
    expect(unlockRes.status).toBe(200);
    const equipRes = await apiFetch(`/api/upgrades/${builder!.id}/equip`, { method: 'POST' }, token);
    expect(equipRes.status).toBe(200);

    // 8. Calendar & Insights
    const calRes = await apiFetch('/api/calendar?year=2026&month=12', {}, token);
    expect(calRes.status).toBe(200);
    const calJson = (await calRes.json()) as { upcomingDueDates: Array<{ landName: string }> };
    expect(calJson.upcomingDueDates).toHaveLength(1);

    const insightsRes = await apiFetch('/api/insights', {}, token);
    expect(insightsRes.status).toBe(200);
    const insightsJson = (await insightsRes.json()) as { trend: unknown[]; paidInMonth: number };
    expect(insightsJson.trend).toHaveLength(6);
    expect(insightsJson.paidInMonth).toBe(4000);

    // 9. Notifications has the milestone alert from Stage 1 -> Stage 2
    const notifRes = await apiFetch('/api/notifications', {}, token);
    expect(notifRes.status).toBe(200);
    const notifJson = (await notifRes.json()) as { unreadCount: number };
    expect(notifJson.unreadCount).toBe(1);

    const readAllRes = await apiFetch('/api/notifications/read-all', { method: 'POST' }, token);
    expect(readAllRes.status).toBe(200);
    const readAllJson = (await readAllRes.json()) as { unreadCount: number };
    expect(readAllJson.unreadCount).toBe(0);

    // 10. Delete test land
    const delRes = await apiFetch(`/api/lands/${createdJson.land.id}`, { method: 'DELETE' }, token);
    expect(delRes.status).toBe(200);
  }, 15000);

  it('keeps flexible and monthly savings optional when adding items, depositing and editing', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Saver', email: 'saver@example.com', password: 'password123' }),
    });
    const { token } = await signup.json() as { token: string };
    type Goal = { id: string; paidAmount: number; monthlyDue: number; dueDate: string;
      dueDateLabel: string; totalAmount: number; paidInstallments: number; bills: unknown[] };
    const save = async (path: string, data: unknown, method = 'POST') => {
      const response = await apiFetch(path, { method, body: JSON.stringify(data) }, token);
      expect(response.ok).toBe(true);
      return (await response.json() as { land: Goal }).land;
    };
    const goal = await save('/api/lands', {
      name: 'Trip', category: 'savings', planType: 'savings', structureType: 'orchard',
      totalAmount: 3000, termMonths: 6, monthlyDue: 0, dueDate: '2027-06-12',
      products: [{ name: 'Tickets', amount: 3000, totalAmount: 3000, monthlyDue: 500 }],
    });
    expect(goal.monthlyDue).toBe(0);
    expect(goal.dueDateLabel).toBe('Anytime');
    expect(goal.bills).toEqual([]);
    const landId = goal.id;
    const path = '/api/lands/' + landId;
    await save('/api/payments', { landId, amount: 42.25 });
    const deposited = await save('/api/payments', { landId, amount: 900 });
    expect(deposited.paidAmount).toBe(942.25);
    expect(deposited.monthlyDue).toBe(0);
    expect(deposited.paidInstallments).toBe(0);
    const monthly = await save(path, { monthlyDue: 350, dueDate: '2027-11-10' }, 'PATCH');
    expect(monthly.monthlyDue).toBe(350);
    const added = await save(path + '/products', { name: 'Meals', amount: 500, totalAmount: 500 });
    expect(added.totalAmount).toBe(3500);
    expect(added.monthlyDue).toBe(350);
    const extra = await save('/api/payments', { landId, amount: 50 });
    expect(extra.dueDate).toBe('2027-11-10');
    const flexible = await save(path, { monthlyDue: 0 }, 'PATCH');
    expect(flexible.paidAmount).toBe(992.25);
    expect(flexible.monthlyDue).toBe(0);
    const calendar = await (await apiFetch('/api/calendar?year=2027&month=11', {}, token)).json();
    expect(calendar).toMatchObject({ dueTotalInMonth: 0, upcomingDueDates: [] });
    const almost = await save('/api/payments', { landId, amount: 2507.74 });
    expect(almost).toMatchObject({ progressPercent: 99, remainingAmount: 0.01 });
    const done = await save('/api/payments', { landId, amount: 0.01 });
    expect(done).toMatchObject({ progressPercent: 100, paidAmount: 3500, remainingAmount: 0 });
  }, 15000);

  it('supports SPayLater installments, security checks, lifetime XP, daily streak, and CRUD', async () => {
    const signupA = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'User One', email: 'u1@loanowner.app', password: 'password123' }),
    });
    const { token: tokenA } = (await signupA.json()) as { token: string };

    const signupB = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'User Two', email: 'u2@loanowner.app', password: 'password123' }),
    });
    const { token: tokenB } = (await signupB.json()) as { token: string };
    const ownersB = (await (await apiFetch('/api/owners', {}, tokenB)).json()) as {
      caretakers: Array<{ id: string }>;
    };
    const foreignCaretakerId = ownersB.caretakers[0].id;

    // POST /api/lands rejects another user's caretakerId
    const badOwnerLand = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Sneaky Land',
          totalAmount: 1000,
          owners: [{ caretakerId: foreignCaretakerId, shareAmount: 1000 }],
        }),
      },
      tokenA
    );
    expect(badOwnerLand.status).toBe(404);

    // Create SPayLater 3-month order with 0% promo, shipping, voucher, due on 5th
    const spayRes = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Running Shoes',
          planType: 'spaylater',
          purpose: 'Shopping / Items',
          structureType: 'farm',
          principalAmount: 3000,
          totalAmount: 3000,
          termMonths: 3,
          monthlyDue: 1000,
          isZeroInterest: true,
          shippingFee: 50,
          voucherDiscount: 150,
          shopName: 'Shopee Mall',
          billingDay: 5,
          dueDate: '2027-01-05',
          products: [{ name: 'Running Shoes', amount: 3100 }],
        }),
      },
      tokenA
    );
    expect(spayRes.status).toBe(201);
    const spayJson = (await spayRes.json()) as {
      land: { id: string; planType: string; statementDate: string; termMonths: number; shopName: string };
    };
    expect(spayJson.land.planType).toBe('spaylater');
    expect(spayJson.land.statementDate).toBe('2026-12-26');
    expect(spayJson.land.termMonths).toBe(3);
    expect(spayJson.land.shopName).toBe('Shopee Mall');

    // Calendar projects Dec statement (Dec 26) and Jan/Feb/Mar due dates
    const decCal = (await (await apiFetch('/api/calendar?year=2026&month=12', {}, tokenA)).json()) as {
      events: Array<{ day: number; type: string }>;
    };
    expect(decCal.events.some((e) => e.day === 26 && e.type === 'statement')).toBe(true);

    const febCal = (await (await apiFetch('/api/calendar?year=2027&month=2', {}, tokenA)).json()) as {
      events: Array<{ day: number; type: string }>;
      dueTotalInMonth: number;
    };
    expect(febCal.events.some((e) => e.day === 5 && e.type === 'due')).toBe(true);
    expect(febCal.dueTotalInMonth).toBe(1000);

    // Solo savings land is NOT counted as shared in /api/owners
    await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Emergency Fund',
          planType: 'savings',
          category: 'savings',
          structureType: 'orchard',
          totalAmount: 400, // Also tests small amount < 500
          dueDate: '2027-06-01',
        }),
      },
      tokenA
    );
    const ownersA = (await (await apiFetch('/api/owners', {}, tokenA)).json()) as {
      summary: { sharedLandsCount: number; soloLandsCount: number };
    };
    expect(ownersA.summary.sharedLandsCount).toBe(0);
    expect(ownersA.summary.soloLandsCount).toBe(2);

    // Two payments on the same day only increment streak to 1, and overpayment clamps XP
    const p1Res = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({ landId: spayJson.land.id, amount: 1000, method: 'ShopeePay' }),
      },
      tokenA
    );
    expect(p1Res.status).toBe(201);
    const p1 = (await p1Res.json()) as { payment: { id: string }; land: { dueDate: string } };
    expect(p1.land.dueDate).toBe('2027-02-05');

    const p2Res = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({ landId: spayJson.land.id, amount: 99999, method: 'ShopeePay' }),
      },
      tokenA
    );
    expect(p2Res.status).toBe(201);
    const p2 = (await p2Res.json()) as { worldProgress: { appliedAmount: number; xpEarned: number } };
    expect(p2.worldProgress.appliedAmount).toBe(2000);
    expect(p2.worldProgress.xpEarned).toBe(200);

    // Paying an already-completed land fails with 400
    const p3Res = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({ landId: spayJson.land.id, amount: 100, method: 'Cash' }),
      },
      tokenA
    );
    expect(p3Res.status).toBe(400);

    const meA = (await (await apiFetch('/api/auth/me', {}, tokenA)).json()) as {
      user: { streakDays: number; xp: number; lifetimeXp: number };
    };
    expect(meA.user.streakDays).toBe(1);
    expect(meA.user.xp).toBe(300);
    expect(meA.user.lifetimeXp).toBe(300);

    // Delete p2 reverses balance & due date
    const delPay = await apiFetch(`/api/payments/${p1.payment.id}`, { method: 'DELETE' }, tokenA);
    expect(delPay.status).toBe(200);

    // Equipping caretaker upgrade updates self caretaker avatar_key
    const questsA = (await (await apiFetch('/api/quests', {}, tokenA)).json()) as {
      quests: Array<{ id: string; status: string }>;
    };
    for (const q of questsA.quests.filter((q) => q.status === 'ready')) {
      await apiFetch(`/api/quests/${q.id}/claim`, { method: 'POST' }, tokenA);
    }
    const upgradesA = (await (await apiFetch('/api/upgrades', {}, tokenA)).json()) as {
      caretakers: Array<{ id: string; slug: string }>;
    };
    const builder = upgradesA.caretakers.find((u) => u.slug === 'master-builder')!;
    const unlockRes = await apiFetch(`/api/upgrades/${builder.id}/unlock`, { method: 'POST' }, tokenA);
    expect(unlockRes.status).toBe(200);
    await apiFetch(`/api/upgrades/${builder.id}/equip`, { method: 'POST' }, tokenA);

    const ownersAfterEquip = (await (await apiFetch('/api/owners', {}, tokenA)).json()) as {
      caretakers: Array<{ isSelf: boolean; avatarKey: string }>;
    };
    expect(ownersAfterEquip.caretakers.find((c) => c.isSelf)?.avatarKey).toBe('builder');

    // Lifetime XP stays intact after spending 400 XP
    const meAfterSpend = (await (await apiFetch('/api/auth/me', {}, tokenA)).json()) as {
      user: { xp: number; lifetimeXp: number };
    };
    expect(meAfterSpend.user.lifetimeXp).toBeGreaterThan(meAfterSpend.user.xp);
  }, 15000);

  it('merges into a single SPayLater Hub and supports per-person products with auto-totaling', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Hub Owner', email: 'hub@loanowner.app', password: 'password123' }),
    });
    const { token } = (await signup.json()) as { token: string };

    // Invite friend Carlo
    const inviteRes = await apiFetch(
      '/api/owners',
      { method: 'POST', body: JSON.stringify({ name: 'Carlo', roleTitle: 'Friend' }) },
      token
    );
    const { caretaker: carlo } = (await inviteRes.json()) as { caretaker: { id: string } };

    // First SPayLater land uses structureType 'spaylater'
    const first = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'SPayLater Hub',
          planType: 'spaylater',
          structureType: 'farm',
          totalAmount: 3000,
          principalAmount: 3000,
          termMonths: 3,
          monthlyDue: 1000,
          isZeroInterest: true,
          billingDay: 5,
          dueDate: '2027-01-05',
          products: [{ name: 'Shoes', amount: 3000, termMonths: 3, monthlyDue: 1000, totalAmount: 3000, isZeroInterest: true }],
        }),
      },
      token
    );
    expect(first.status).toBe(201);
    const firstJson = (await first.json()) as { land: { id: string; structureType: string } };
    expect(firstJson.land.structureType).toBe('spaylater');

    // Second SPayLater POST merges into existing hub instead of creating a duplicate land
    const second = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Keyboard',
          planType: 'spaylater',
          totalAmount: 2000,
          principalAmount: 2000,
          termMonths: 1,
          monthlyDue: 2000,
          dueDate: '2027-01-05',
        }),
      },
      token
    );
    expect(second.status).toBe(200);
    const secondJson = (await second.json()) as { mergedIntoHub: boolean; land: { id: string; totalAmount: number; monthlyDue: number; products: unknown[] } };
    expect(secondJson.mergedIntoHub).toBe(true);
    expect(secondJson.land.id).toBe(firstJson.land.id);
    expect(secondJson.land.totalAmount).toBe(5000);
    expect(secondJson.land.monthlyDue).toBe(3000);
    expect(secondJson.land.products).toHaveLength(2);

    // Add friend Carlo's ₱12,000 Tablet (12 mos, ₱1,000/mo) via POST /api/lands/:id/products
    const addTab = await apiFetch(
      `/api/lands/${firstJson.land.id}/products`,
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Tablet',
          amount: 12000,
          caretakerId: carlo.id,
          termMonths: 12,
          monthlyDue: 1000,
          totalAmount: 12000,
          isZeroInterest: true,
        }),
      },
      token
    );
    expect(addTab.status).toBe(201);
    const addTabJson = (await addTab.json()) as {
      land: {
        totalAmount: number;
        monthlyDue: number;
        category: string;
        termMonths: number;
        products: Array<{ id: string; name: string }>;
        owners: Array<{ caretakerId: string; isSelf: boolean; shareAmount: number }>;
      };
    };
    expect(addTabJson.land.totalAmount).toBe(17000);
    expect(addTabJson.land.monthlyDue).toBe(4000);
    expect(addTabJson.land.termMonths).toBe(12);
    expect(addTabJson.land.category).toBe('shared');
    expect(addTabJson.land.owners.find((o) => o.caretakerId === carlo.id)?.shareAmount).toBe(12000);
    expect(addTabJson.land.owners.find((o) => o.isSelf)?.shareAmount).toBe(5000);

    // Deleting Carlo's tablet reverts total & cleans up unpaid co-owner
    const tabId = addTabJson.land.products.find((p) => p.name === 'Tablet')!.id;
    const delTab = await apiFetch(`/api/lands/${firstJson.land.id}/products/${tabId}`, { method: 'DELETE' }, token);
    expect(delTab.status).toBe(200);
    const delTabJson = (await delTab.json()) as {
      land: { totalAmount: number; category: string; products: Array<{ id: string }>; owners: Array<{ caretakerId: string }> };
    };
    expect(delTabJson.land.totalAmount).toBe(5000);
    expect(delTabJson.land.category).toBe('my_lands');
    expect(delTabJson.land.owners.some((o) => o.caretakerId === carlo.id)).toBe(false);

    // Cannot delete the last remaining product on SPayLater Hub
    await apiFetch(`/api/lands/${firstJson.land.id}/products/${delTabJson.land.products[0].id}`, { method: 'DELETE' }, token);
    const delLast = await apiFetch(
      `/api/lands/${firstJson.land.id}/products/${delTabJson.land.products[1].id}`,
      { method: 'DELETE' },
      token
    );
    expect(delLast.status).toBe(400);

    // SLoan baseline preserved when adding Carlo's tablet share
    const sloanRes = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'SLoan',
          planType: 'loan',
          totalAmount: 5000,
          termMonths: 6,
          monthlyDue: 834,
          dueDate: '2027-01-15',
        }),
      },
      token
    );
    const { land: sloan } = (await sloanRes.json()) as { land: { id: string } };
    const sloanAdd = await apiFetch(
      `/api/lands/${sloan.id}/products`,
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'Friend Tablet',
          amount: 3000,
          caretakerId: carlo.id,
          termMonths: 6,
          monthlyDue: 500,
          totalAmount: 3000,
        }),
      },
      token
    );
    expect(sloanAdd.status).toBe(201);
    const sloanAddJson = (await sloanAdd.json()) as {
      land: { totalAmount: number; products: unknown[]; owners: Array<{ caretakerId: string; shareAmount: number }> };
    };
    expect(sloanAddJson.land.totalAmount).toBe(8000);
    expect(sloanAddJson.land.products).toHaveLength(2);
    expect(sloanAddJson.land.owners.find((o) => o.caretakerId === carlo.id)?.shareAmount).toBe(3000);
  }, 15000);

  it('imports scanned TikTok statements into a separate hub with the due month and remaining terms', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Scan Tester', email: 'scanitems@example.com', password: 'password123' }),
    });
    const { token } = await signup.json() as { token: string };
    const post = (path: string, payload: unknown) =>
      apiFetch(path, { method: 'POST', body: JSON.stringify(payload) }, token);
    const scan = await post('/api/scanner/parse-bill', {
      providerHint: 'tiktok',
      rawText: 'Amount due ₱99.45\nDue date Jan 5, 2027\nTotal statement ₱100.00\n[2/6] Lamp ₱100.00\nOct 5\n[3/6] Bag ₱61.02\nSep 1\nRefund',
    });
    expect(scan.status).toBe(200);
    const { result } = await scan.json() as { result: { bills: unknown[]; items: unknown[] } };
    expect(result.items).toHaveLength(1);
    const payload = {
      provider: 'tiktok', billingDay: 5, bills: result.bills,
      items: [{ name: 'Lamp', amount: 500, termMonths: 6, paidInstallments: 1, monthlyDue: 100, dueDate: '2027-01-05' }],
    };
    type Hub = { id: string; bills: { billMonth: string; billAmount: number }[]; products: unknown[] };
    const imported = await post('/api/lands/import-bill', payload);
    expect(imported.status).toBe(201);
    const { land } = await imported.json() as { land: Hub };
    expect(land).toMatchObject({ lenderName: 'TikTok', planType: 'spaylater', totalAmount: 499.45, monthlyDue: 99.45 });
    expect(land.bills).toHaveLength(5);
    expect(land.bills[0]).toMatchObject({ billMonth: '2027-01', billAmount: 99.45 });
    expect(land.bills[1].billAmount).toBe(100);
    const payment = await post('/api/payments', { landId: land.id, amount: 20, method: 'GCash', billMonth: '2027-01' });
    expect(payment.status).toBe(201);
    const updated = await post('/api/lands/import-bill', {
      ...payload, items: [], bills: [{ billMonth: '2027-01', dueDate: '2027-01-05', billAmount: 79.45 }],
    });
    expect(updated.status).toBe(200);
    const saved = (await updated.json() as { land: Hub }).land;
    expect(saved.id).toBe(land.id);
    expect(saved.bills[0]).toMatchObject({ billAmount: 99.45, paidAmount: 20, remainingAmount: 79.45 });
    const other = await post('/api/lands/import-bill', { ...payload, provider: 'spaylater' });
    expect(other.status).toBe(201);
    const shopee = (await other.json() as { land: Hub }).land;
    expect(shopee.id).not.toBe(land.id);
    expect((await post('/api/lands/import-bill', { ...payload, landId: shopee.id })).status).toBe(400);
  });

  it('keeps PayLater providers, statement months, imports and All paid balances separate', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Provider Tester', email: 'providers@example.com', password: 'password123' }),
    });
    const { token } = await signup.json() as { token: string };
    const post = (path: string, payload: unknown) =>
      apiFetch(path, { method: 'POST', body: JSON.stringify(payload) }, token);
    type Hub = { id: string; lenderName: string; totalAmount: number; paidAmount: number;
      owners: { caretakerId: string }[]; bills: { billMonth: string; statementDate: string | null }[] };
    const create = async (lenderName?: string) => {
      const res = await post('/api/lands', {
        name: 'Headphones', planType: 'spaylater', lenderName, totalAmount: 600, monthlyDue: 300,
        termMonths: 2, dueDate: '2027-02-12', billingDay: 12,
        products: [{ name: 'Headphones', amount: 600, totalAmount: 600, monthlyDue: 300, termMonths: 2 }],
      });
      expect([200, 201]).toContain(res.status);
      return (await res.json() as { land: Hub }).land;
    };
    const tiktok = await create('TikTok');
    const custom = await create('My  Store');
    const other = await create('Second Store');
    expect(tiktok.bills[0]).toMatchObject({ billMonth: '2027-02', statementDate: null });
    expect((await create(' my STORE ')).id).toBe(custom.id);
    expect((await create('TikTok PayLater')).id).toBe(tiktok.id);

    const imported = { provider: 'spaylater', items: [{ name: 'Bag', amount: 200, dueDate: '2027-02-15' }] };
    expect((await post('/api/lands/import-bill', { ...imported, landId: tiktok.id })).status).toBe(400);
    const result = await post('/api/lands/import-bill', imported);
    expect(result.status).toBe(201);
    const { land: shopee } = await result.json() as { land: Hub };
    expect(new Set([shopee.id, tiktok.id, custom.id, other.id]).size).toBe(4);
    expect(shopee.bills[0].billMonth).toBe('2027-01');
    expect((await create('Shopee')).id).toBe(shopee.id);
    expect((await create()).id).toBe(shopee.id);

    const paid = await post('/api/payments', {
      landId: tiktok.id, amount: 600, billMonth: '2027-02', method: 'GCash',
      ownerPayments: { [tiktok.owners[0].caretakerId]: 600 },
    });
    expect(paid.status).toBe(201);
    const { lands } = await (await apiFetch('/api/lands', {}, token)).json() as { lands: Hub[] };
    expect(lands).toHaveLength(4);
    expect(lands.find(l => l.id === tiktok.id)?.paidAmount).toBe(600);
    expect(lands.filter(l => l.id !== tiktok.id).every(l => l.paidAmount === 0)).toBe(true);
    expect(lands.find(l => l.id === custom.id)?.totalAmount).toBe(1200);
  }, 15000);

  it('settles just the unpaid monthly shares together and restores a deleted share', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Bill Tester', email: 'sharedbill@example.com', password: 'password123' }),
    });
    const { token } = await signup.json() as { token: string };
    const post = (path: string, payload: unknown) =>
      apiFetch(path, { method: 'POST', body: JSON.stringify(payload) }, token);
    const pay = (payload: unknown) => post('/api/payments', payload);
    const { caretaker } = await (await post('/api/owners', { name: 'Carlo' })).json() as { caretaker: { id: string } };
    const friend = caretaker.id;
    const order = { name: 'Shoes', amount: 2000, totalAmount: 2000, monthlyDue: 1000, termMonths: 2, isZeroInterest: true };
    const hub = await post('/api/lands', {
      name: 'SPayLater Hub', planType: 'spaylater', structureType: 'farm', totalAmount: 3000,
      termMonths: 2, monthlyDue: 1500, dueDate: '2027-01-05', billingDay: 5,
      products: [order, { ...order, name: 'Watch', amount: 1000, totalAmount: 1000, monthlyDue: 500, caretakerId: friend }],
    });
    type Hub = { id: string; paidAmount: number; owners: { caretakerId: string; isSelf: boolean; paidAmount: number }[];
      bills: { billMonth: string; remainingAmount: number; status: string }[] };
    const { land } = await hub.json() as { land: Hub };
    const self = land.owners.find(o => o.isSelf)!.caretakerId;
    const billMonth = land.bills[0].billMonth;
    const base = { landId: land.id, billMonth, method: 'ShopeePay' };
    const partial = await pay({ ...base, caretakerId: friend, amount: 125.25, referenceNote: 'Receipt' });
    expect(partial.status).toBe(201);
    const remaining = { ...base, amount: 1374.75 };
    const future = { ...base, billMonth: land.bills[1].billMonth, amount: 1500 };
    expect((await pay({ ...future, ownerPayments: { [self]: 1000, [friend]: 500 } })).status).toBe(409);
    expect((await pay({ ...remaining, ownerPayments: { unknown: 1374.75 } })).status).toBe(400);
    expect((await pay({ ...remaining, ownerPayments: { [self]: 874.75, [friend]: 500 } })).status).toBe(409);
    const group = { ...remaining, ownerPayments: { [self]: 1000, [friend]: 374.75 } };
    const result = await pay(group);
    expect(result.status).toBe(201);
    const paid = await result.json() as { land: Hub; payments: { id: string; caretakerId: string; xpEarned: number }[];
      worldProgress: { xpEarned: number } };
    expect(paid.land.paidAmount).toBe(1500);
    expect(paid.land.bills[0].status).toBe('paid');
    expect(paid.land.bills[1].remainingAmount).toBe(1500);
    expect(paid.land.owners.find(o => o.caretakerId === friend)?.paidAmount).toBe(500);
    expect(paid.land.owners.find(o => o.isSelf)?.paidAmount).toBe(1000);
    expect(paid.payments).toHaveLength(2);
    expect(paid.payments.reduce((s, p) => s + p.xpEarned, 0)).toBe(paid.worldProgress.xpEarned);
    expect((await pay(group)).status).toBe(409);
    const friendPayment = paid.payments.find(p => p.caretakerId === friend)!;
    const undo = await apiFetch('/api/payments/' + friendPayment.id, { method: 'DELETE' }, token);
    expect(undo.status).toBe(200);
    const restored = await (await apiFetch('/api/lands', {}, token)).json() as { lands: Hub[] };
    expect(restored.lands[0].bills[0].remainingAmount).toBe(374.75);
    expect(restored.lands[0].bills[1].remainingAmount).toBe(1500);
  }, 15000);

  it('keeps sole loan owners separate from the account holder, payer and SPayLater hub', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Loan Tester', email: 'loantester@example.com', password: 'password123' }),
    });
    const { token } = await signup.json() as { token: string };
    const post = (path: string, payload: unknown) =>
      apiFetch(path, { method: 'POST', body: JSON.stringify(payload) }, token);
    const people = await (await apiFetch('/api/owners', {}, token)).json() as { caretakers: { id: string }[] };
    const self = people.caretakers[0].id;
    const { caretaker } = await (await post('/api/owners', { name: 'Bea Santos' })).json() as { caretaker: { id: string } };
    const bea = caretaker.id;
    const loan = {
      provider: 'gloan', name: 'GLoan', externalLoanId: 'sample-001', principalAmount: 900,
      totalPayable: 1000, paidAmount: 200, monthlyDue: 100, termMonths: 10, nextDueDate: '2027-01-15',
    };
    type Plot = { id: string; owners: { caretakerId: string; shareAmount: number; paidAmount: number }[] };
    const batch = (loans: unknown[]) => post('/api/lands/import-bill', { provider: 'gloan', loans });
    expect((await batch([loan, { ...loan, caretakerId: 'unknown' }])).status).toBe(404);
    const imported = await batch([{ ...loan, caretakerId: bea }, { ...loan, externalLoanId: 'sample-002' }]);
    expect(imported.status).toBe(201);
    const { lands } = await imported.json() as { lands: Plot[] };
    expect(lands[0].owners).toMatchObject([{ caretakerId: bea, shareAmount: 1000, paidAmount: 200 }]);
    expect(lands[1].owners).toMatchObject([{ caretakerId: self }]);
    const id = lands[0].id;
    expect((await apiFetch('/api/owners/' + bea, { method: 'DELETE' }, token)).status).toBe(400);
    expect((await apiFetch('/api/lands/' + id + '/owners/' + bea, { method: 'DELETE' }, token)).status).toBe(400);
    const synced = await (await batch([{ ...loan, paidAmount: 300 }])).json() as { land: Plot };
    expect(synced.land.owners).toMatchObject([{ caretakerId: bea, paidAmount: 300 }]);
    const pay = await post('/api/payments', { landId: id, amount: 100 });
    expect(pay.status).toBe(201);
    const { payment } = await pay.json() as { payment: { id: string; caretakerId: string } };
    expect(payment.caretakerId).toBe(bea);
    const change = '/api/lands/' + id + '/loan-owner';
    expect((await post(change, { caretakerId: 'unknown' })).status).toBe(404);
    expect((await post(change, { caretakerId: self })).status).toBe(200);
    const after = await (await batch([loan])).json() as { land: Plot };
    expect(after.land.owners).toMatchObject([{ caretakerId: self, paidAmount: 400 }]);
    expect((await apiFetch('/api/payments/' + payment.id, { method: 'DELETE' }, token)).status).toBe(200);
    const refreshed = await (await batch([loan])).json() as { land: Plot };
    expect(refreshed.land.owners).toMatchObject([{ caretakerId: self, paidAmount: 300 }]);

    const order = { name: 'Shoes', amount: 3000, caretakerId: bea, totalAmount: 3000, monthlyDue: 1000, termMonths: 3 };
    const itemized = await post('/api/lands', {
      name: 'SLoan', planetType: 'sloan', planType: 'loan', totalAmount: 3000, dueDate: '2027-01-05',
      owners: [{ caretakerId: bea, shareAmount: 3000 }], products: [{ ...order, caretakerId: self }],
    });
    expect(itemized.status).toBe(201);
    const itemizedLoan = await itemized.json() as { land: Plot };
    expect(itemizedLoan.land.owners).toMatchObject([{ caretakerId: bea, shareAmount: 3000 }]);
    const hub = await post('/api/lands', {
      name: 'SPayLater Hub', planType: 'spaylater', structureType: 'farm', totalAmount: 3000,
      termMonths: 3, monthlyDue: 1000, dueDate: '2027-01-05', products: [order],
    });
    const { land } = await hub.json() as { land: Plot };
    expect(land.owners.find((o) => o.caretakerId === self)?.shareAmount).toBe(0);
    expect(land.owners.find((o) => o.caretakerId === bea)?.shareAmount).toBe(3000);
    expect((await post('/api/lands/' + land.id + '/loan-owner', { caretakerId: bea })).status).toBe(400);
  }, 15000);

  it('parses SPayLater Bill Details + My Bills text, imports centavo bills & [k/n] items, and pays Overdue bill', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Bill Scanner', email: 'spaybills@loanowner.app', password: 'password123' }),
    });
    const { token } = (await signup.json()) as { token: string };

    // 1. Check scanner status
    const statusRes = await apiFetch('/api/scanner/status', {}, token);
    expect(statusRes.status).toBe(200);
    const statusJson = (await statusRes.json()) as { model: string; supportedProviders: string[] };
    expect(statusJson.model).toBe('gemini-helium');
    expect(statusJson.supportedProviders).toContain('spaylater');

    // 2. Parse realistic Shopee SPayLater Dec Bill Details + My Bills text
    const sampleBillText = `
Dec 2026 Bill Details
Unpaid Amount
₱5,746.99
Due Date 15 Jan 2027
05 Dec - 04 Jan
Installment
[2/12] Cash Advance (Converted to SLoans) ₱225.84
[2/3] Cash Advance (Converted to SLoans) ₱1,245.3
[3/12] Ramsta 2.5" SSD 128GB ₱402.57
[3/12] Infinix XPAD 30e Series ₱1,389.08
[6/6] DFRobot Analog Turbidity Sensor ₱124.96

My Bills
Nov
Overdue
Due Date 15 Dec 2026
₱6,551.74
Dec
Unpaid
Due Date 15 Jan 2027
₱5,746.99
Jan
Unpaid
Due Date 15 Feb 2027
₱5,622.03
`;

    const parseRes = await apiFetch(
      '/api/scanner/parse-bill',
      {
        method: 'POST',
        body: JSON.stringify({ providerHint: 'spaylater', rawText: sampleBillText }),
      },
      token
    );
    expect(parseRes.status).toBe(200);
    const parseJson = (await parseRes.json()) as {
      source: string;
      result: {
        provider: string;
        billingDay: number;
        statementCycleLabel: string;
        items: Array<{
          name: string;
          currentInstallment: number;
          totalInstallments: number;
          paidInstallments: number;
          monthlyAmount: number;
          remainingAmount: number;
          itemType: string;
          dueDate: string;
        }>;
        bills: Array<{
          billMonth: string;
          dueDate: string;
          cycleLabel: string;
          billAmount: number;
          status: string;
        }>;
      };
    };
    expect(parseJson.source).toBe('text-parser');
    expect(parseJson.result.provider).toBe('spaylater');
    expect(parseJson.result.billingDay).toBe(15);
    expect(parseJson.result.statementCycleLabel).toBe('05 Dec - 04 Jan');
    expect(parseJson.result.items).toHaveLength(5);
    expect(parseJson.result.items[0].itemType).toBe('cash_advance');
    expect(parseJson.result.items[1].monthlyAmount).toBe(1245.3);
    expect(parseJson.result.items[4].paidInstallments).toBe(5); // [6/6] -> 5 paid, 1 left
    expect(parseJson.result.bills).toHaveLength(3);
    expect(parseJson.result.bills[0].status).toBe('overdue');
    expect(parseJson.result.bills[0].billAmount).toBe(6551.74);

    // 3. Import parsed bills & items atomically into SPayLater Hub
    const importRes = await apiFetch(
      '/api/lands/import-bill',
      {
        method: 'POST',
        body: JSON.stringify({
          provider: 'spaylater',
          billingDay: 15,
          items: parseJson.result.items.map((it) => ({
            name: it.name,
            amount: it.remainingAmount,
            termMonths: it.totalInstallments,
            paidInstallments: it.paidInstallments,
            itemType: it.itemType,
            monthlyDue: it.monthlyAmount,
            totalAmount: it.remainingAmount,
            dueDate: it.dueDate,
          })),
          bills: parseJson.result.bills,
        }),
      },
      token
    );
    expect(importRes.status).toBe(201);
    const importJson = (await importRes.json()) as {
      createdNewLand: boolean;
      land: {
        id: string;
        overdueBillsCount: number;
        overdueAmount: number;
        monthlyDue: number;
        dueDate: string;
        bills: Array<{
          billMonth: string;
          billAmount: number;
          status: string;
          items: Array<{ name: string; installmentIndex: number }>;
        }>;
      };
    };
    expect(importJson.createdNewLand).toBe(true);
    expect(importJson.land.overdueBillsCount).toBe(1);
    expect(importJson.land.overdueAmount).toBe(6551.74);
    expect(importJson.land.dueDate).toBe('2026-12-15');
    expect(importJson.land.monthlyDue).toBe(6551.74);

    // Verify Dec bill has all 5 active items, while Jan bill drops [6/6] DFRobot automatically!
    const decBill = importJson.land.bills.find((b) => b.billMonth === '2026-12');
    const janBill = importJson.land.bills.find((b) => b.billMonth === '2027-01');
    expect(decBill?.items).toHaveLength(5);
    expect(janBill?.items).toHaveLength(4);

    // 4. Pay exact Overdue Nov bill (₱6,551.74) with centavos -> marks Nov paid and advances dueDate to Dec bill (2027-01-15)
    const payNov = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({
          landId: importJson.land.id,
          amount: 6551.74,
          method: 'ShopeePay',
          billMonth: '2026-11',
        }),
      },
      token
    );
    expect(payNov.status).toBe(201);
    const payNovJson = (await payNov.json()) as {
      payment: { amount: number };
      land: {
        paidAmount: number;
        overdueBillsCount: number;
        dueDate: string;
        monthlyDue: number;
        bills: Array<{ billMonth: string; status: string; paidAmount: number }>;
      };
    };
    expect(payNovJson.payment.amount).toBe(6551.74);
    expect(payNovJson.land.paidAmount).toBe(6551.74);
    expect(payNovJson.land.overdueBillsCount).toBe(0);
    expect(payNovJson.land.dueDate).toBe('2027-01-15');
    expect(payNovJson.land.monthlyDue).toBe(5746.99);
    expect(payNovJson.land.bills.find((b) => b.billMonth === '2026-11')?.status).toBe('paid');
  }, 15000);

  it('extracts ONLY model_output JSON from Gemini Interactions v1 steps (ignoring user_input & thought)', () => {
    const v1Response = {
      id: 'int_test_123',
      status: 'completed',
      steps: [
        {
          type: 'user_input',
          content: [
            { type: 'text', text: 'Extract SPayLater screenshot...' },
            { type: 'image', mime_type: 'image/jpeg', data: 'BASE64' },
          ],
        },
        {
          type: 'thought',
          summary: [{ type: 'text', text: 'Reading 23 installment rows...' }],
        },
        {
          type: 'model_output',
          content: [
            {
              type: 'text',
              text: JSON.stringify({
                provider: 'spaylater',
                billingDay: 15,
                bills: [{ billMonth: '2026-11', dueDate: '2026-12-15', billAmount: 6551.74, status: 'overdue' }],
                items: [{ name: 'Cash Advance', currentInstallment: 2, totalInstallments: 12, monthlyAmount: 225.84, itemType: 'cash_advance' }],
              }),
            },
          ],
        },
      ],
    };

    const extracted = extractTextFromInteractionResponse(v1Response);
    expect(extracted).toBeTruthy();
    const parsed = JSON.parse(extracted!) as { provider: string; bills: Array<{ billAmount: number }> };
    expect(parsed.provider).toBe('spaylater');
    expect(parsed.bills[0].billAmount).toBe(6551.74);
  });

  it('parses GLoan Breakdown & SLoan Outstanding/Loan Details into GLoan & SLoan Planets without duplicates', async () => {
    const signup = await apiFetch('/api/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ fullName: 'Planet Captain', email: 'planet@loanowner.app', password: 'password123' }),
    });
    const { token } = (await signup.json()) as { token: string };

    // 1. Parse & import real GLoan account text
    const gloanText = `
GLoan
Loan Account ID
UQQO1864
Lender
Fuse Financing Inc.
Interest Rate
4.59%
Loan Due on December 29, 2026
₱314.06
Breakdown of Charges
Principal Amount PHP 163.26
Interest Due 150.80
Penalties Due 0.00
Previous Balance 0.00
Total Amount Due ₱314.06
Amount Paid
₱0.00 out of 2,827.70
Payment Schedule
0 of 9 paid. Pay now!
`;
    const parseGLoan = await apiFetch(
      '/api/scanner/parse-bill',
      { method: 'POST', body: JSON.stringify({ providerHint: 'gloan', rawText: gloanText }) },
      token
    );
    expect(parseGLoan.status).toBe(200);
    const gloanParsed = (await parseGLoan.json()) as {
      result: {
        provider: string;
        loans: Array<{
          provider: string;
          name: string;
          externalLoanId: string;
          lenderName: string;
          totalPayable: number;
          monthlyDue: number;
          termMonths: number;
          bills: Array<{ dueDate: string; billAmount: number; status: string }>;
        }>;
      };
    };
    expect(gloanParsed.result.provider).toBe('gloan');
    expect(gloanParsed.result.loans).toHaveLength(1);
    expect(gloanParsed.result.loans[0].externalLoanId).toBe('UQQO1864');
    expect(gloanParsed.result.loans[0].totalPayable).toBe(2827.7);
    expect(gloanParsed.result.loans[0].monthlyDue).toBe(314.06);
    expect(gloanParsed.result.loans[0].termMonths).toBe(9);
    expect(gloanParsed.result.loans[0].bills).toHaveLength(9);

    const importGLoan = await apiFetch(
      '/api/lands/import-bill',
      {
        method: 'POST',
        body: JSON.stringify({ provider: 'gloan', billingDay: 29, loans: gloanParsed.result.loans }),
      },
      token
    );
    expect(importGLoan.status).toBe(201);
    const impG = (await importGLoan.json()) as {
      planetType: string;
      land: { planetType: string; externalLoanId: string; totalAmount: number; bills: unknown[] };
    };
    expect(impG.planetType).toBe('gloan');
    expect(impG.land.planetType).toBe('gloan');
    expect(impG.land.externalLoanId).toBe('UQQO1864');
    expect(impG.land.totalAmount).toBe(2827.7);
    expect(impG.land.bills).toHaveLength(9);

    // 2. Parse & import SLoan Outstanding Loans (3 separate loans onto SLoan Planet!)
    const sloanListText = `
Outstanding Loans
Withdraw Date: 24 May 2026
₱9,500
₱1,280.91 due on every 24th
5/12 unpaid
Withdraw Date: 04 Aug 2026
₱10,000
₱1,248.33 due on every 4th
8/12 unpaid
Withdraw Date: 08 Aug 2026
₱6,600
₱823.90 due on every 8th
8/12 unpaid
`;
    const parseList = await apiFetch(
      '/api/scanner/parse-bill',
      { method: 'POST', body: JSON.stringify({ providerHint: 'sloan', rawText: sloanListText }) },
      token
    );
    const listJson = (await parseList.json()) as { result: { loans: Array<{ name: string; paidInstallments: number }> } };
    expect(listJson.result.loans).toHaveLength(3);
    expect(listJson.result.loans[0].paidInstallments).toBe(7);

    const importList = await apiFetch(
      '/api/lands/import-bill',
      { method: 'POST', body: JSON.stringify({ provider: 'sloan', loans: listJson.result.loans }) },
      token
    );
    expect(importList.status).toBe(201);
    const impListJson = (await importList.json()) as { createdCount: number; lands: Array<{ planetType: string; stage: number }> };
    expect(impListJson.createdCount).toBe(3);
    expect(impListJson.lands.every((l) => l.planetType === 'sloan')).toBe(true);
    expect(impListJson.lands[0].stage).toBe(3); // 7/12 already paid -> Stage 3 Growing!

    // 3. Re-scan detailed SLoan scrolling Loan Details for the May 24 ₱9,500 loan -> syncs existing land without duplicating!
    const sloanDetailsText = `
Loan Details
₱9,500
Total loan amount
Start Date 24 May 2026
Loan Tenure 12 months
Total Interest Amount ₱5,642.89
Monthly Interest Rate 4.95%
Total Fee for Loan Protection ₱228.00
Monthly Fee for Loan Protection % 0.20%
Loan ID 2169762811213935663
Monthly Repayment Details
12/12, ₱1,280.88
Due Date: 24 May 2027
Unpaid
11/12, ₱1,280.91
Due Date: 24 Apr 2027
Unpaid
10/12, ₱1,280.91
Due Date: 24 Mar 2027
Unpaid
9/12, ₱1,280.91
Due Date: 24 Feb 2027
Unpaid
8/12, ₱1,280.91
Due Date: 24 Jan 2027
Unpaid
7/12, ₱1,344.96
Due Date: 24 Dec 2026
Paid
6/12, ₱1,344.96
Due Date: 24 Nov 2026
Paid
5/12, ₱1,280.91
Due Date: 24 Oct 2026
Paid
4/12, ₱1,280.91
Due Date: 24 Sep 2026
Paid
3/12, ₱1,344.96
Due Date: 24 Aug 2026
Paid
2/12, ₱1,344.96
Due Date: 24 Jul 2026
Paid
1/12, ₱1,216.86
Due Date: 24 Jun 2026
Paid
`;
    const parseDetail = await apiFetch(
      '/api/scanner/parse-bill',
      { method: 'POST', body: JSON.stringify({ providerHint: 'sloan', rawText: sloanDetailsText }) },
      token
    );
    const detailParsed = (await parseDetail.json()) as {
      result: { loans: Array<{ externalLoanId: string; protectionFeeAmount: number; paidInstallments: number }> };
    };
    expect(detailParsed.result.loans).toHaveLength(1);
    expect(detailParsed.result.loans[0].externalLoanId).toBe('2169762811213935663');
    expect(detailParsed.result.loans[0].protectionFeeAmount).toBe(228);
    expect(detailParsed.result.loans[0].paidInstallments).toBe(7);

    const syncDetail = await apiFetch(
      '/api/lands/import-bill',
      { method: 'POST', body: JSON.stringify({ provider: 'sloan', loans: detailParsed.result.loans }) },
      token
    );
    expect(syncDetail.status).toBe(200); // Updated existing instead of creating 4th loan!
    const syncJson = (await syncDetail.json()) as {
      createdCount: number;
      updatedCount: number;
      land: { externalLoanId: string; interestRate: number; protectionFeeAmount: number; stage: number };
    };
    expect(syncJson.createdCount).toBe(0);
    expect(syncJson.updatedCount).toBe(1);
    expect(syncJson.land.externalLoanId).toBe('2169762811213935663');
    expect(syncJson.land.interestRate).toBe(4.95);
    expect(syncJson.land.protectionFeeAmount).toBe(228);
    expect(syncJson.land.stage).toBe(3);

    // Total lands should be 4 (1 GLoan + 3 SLoan, zero duplicates)
    const allRes = await apiFetch('/api/lands', {}, token);
    const allJson = (await allRes.json()) as { lands: Array<{ planetType: string }> };
    expect(allJson.lands).toHaveLength(4);
    expect(allJson.lands.filter((l) => l.planetType === 'sloan')).toHaveLength(3);
    expect(allJson.lands.filter((l) => l.planetType === 'gloan')).toHaveLength(1);
  }, 15000);
});
