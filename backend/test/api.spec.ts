import { applyD1Migrations, SELF } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';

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

describe('LoanOwner Cloudflare Workers + D1 API', () => {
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

  it('supports signup, duplicate check, signin, and /me', async () => {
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
      user: { id: string; initials: string; worldLevel: number; xp: number };
    };
    expect(signupJson.token).toBeTruthy();
    expect(signupJson.user.initials).toBe('AC');
    expect(signupJson.user.worldLevel).toBe(12);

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

  it('supports full gamified LoanOwner workflow on demo account', async () => {
    const demoRes = await apiFetch('/api/auth/demo', { method: 'POST' });
    expect(demoRes.status).toBe(200);
    const { token } = (await demoRes.json()) as { token: string };

    // 1. Lands Overview
    const landsRes = await apiFetch('/api/lands', {}, token);
    expect(landsRes.status).toBe(200);
    const landsJson = (await landsRes.json()) as {
      summary: { activeLoanBalance: number; savingsTotal: number; totalLands: number };
      lands: Array<{ id: string; name: string; stage: number; paidAmount: number; totalAmount: number }>;
    };
    expect(landsJson.lands).toHaveLength(4);
    expect(landsJson.summary.activeLoanBalance).toBe(53500);
    expect(landsJson.summary.savingsTotal).toBe(40000);

    const sloan = landsJson.lands.find((l) => l.name === 'SLoan');
    expect(sloan).toBeDefined();
    expect(sloan!.stage).toBe(1);

    // 2. Claim New Land with products
    const createRes = await apiFetch(
      '/api/lands',
      {
        method: 'POST',
        body: JSON.stringify({
          name: 'BPI House',
          purpose: 'Home Repair',
          category: 'my_lands',
          structureType: 'house',
          totalAmount: 30000,
          monthlyDue: 3000,
          dueDate: '2026-12-28',
          products: [
            { name: 'Roof Tiles', amount: 18000 },
            { name: 'Paint & Labor', amount: 12000 },
          ],
        }),
      },
      token
    );
    expect(createRes.status).toBe(201);
    const createdJson = (await createRes.json()) as {
      land: { id: string; name: string; products: Array<{ name: string; amount: number }> };
    };
    expect(createdJson.land.name).toBe('BPI House');
    expect(createdJson.land.products).toHaveLength(2);

    // 3. Log Payment on SLoan -> evolves Stage 1 -> Stage 2 + earns +240 XP + marks Plant SLoan Seeds ready
    const payRes = await apiFetch(
      '/api/payments',
      {
        method: 'POST',
        body: JSON.stringify({
          landId: sloan!.id,
          amount: 2400,
          method: 'GCash',
          referenceNote: 'GCash Ref #904821',
        }),
      },
      token
    );
    expect(payRes.status).toBe(201);
    const payJson = (await payRes.json()) as {
      land: { paidAmount: number; stage: number; stageLabel: string };
      worldProgress: { xpEarned: number; stageUpgraded: boolean; newStage: number };
    };
    expect(payJson.land.paidAmount).toBe(2400);
    expect(payJson.land.stage).toBe(2);
    expect(payJson.land.stageLabel).toBe('Developing');
    expect(payJson.worldProgress.xpEarned).toBe(240);
    expect(payJson.worldProgress.stageUpgraded).toBe(true);

    // 4. Land Detail includes logged payment
    const detailRes = await apiFetch(`/api/lands/${sloan!.id}`, {}, token);
    expect(detailRes.status).toBe(200);
    const detailJson = (await detailRes.json()) as { payments: Array<{ amount: number }> };
    expect(detailJson.payments.some((p) => p.amount === 2400)).toBe(true);

    // 5. Invite Caretaker & assign to BPI House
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
        body: JSON.stringify({ caretakerId: caretaker.id, shareAmount: 15000, roleLabel: 'Co-borrower' }),
      },
      token
    );
    expect(assignRes.status).toBe(201);

    const ownersRes = await apiFetch('/api/owners', {}, token);
    expect(ownersRes.status).toBe(200);
    const ownersJson = (await ownersRes.json()) as { summary: { activeCaretakers: number } };
    expect(ownersJson.summary.activeCaretakers).toBe(5);

    // 6. Claim Ready Quest
    const questsRes = await apiFetch('/api/quests', {}, token);
    expect(questsRes.status).toBe(200);
    const questsJson = (await questsRes.json()) as {
      quests: Array<{ id: string; title: string; status: string }>;
    };
    const syncQuest = questsJson.quests.find((q) => q.title === 'Co-Owner Sync');
    expect(syncQuest?.status).toBe('ready');

    const claimRes = await apiFetch(`/api/quests/${syncQuest!.id}/claim`, { method: 'POST' }, token);
    expect(claimRes.status).toBe(200);
    const claimJson = (await claimRes.json()) as { claimed: boolean; xpAwarded: number };
    expect(claimJson.claimed).toBe(true);
    expect(claimJson.xpAwarded).toBe(200);

    // Duplicate claim rejected
    const claimAgain = await apiFetch(`/api/quests/${syncQuest!.id}/claim`, { method: 'POST' }, token);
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

    // 8. Payoff Calendar & Preferences
    const calRes = await apiFetch('/api/calendar?year=2026&month=12', {}, token);
    expect(calRes.status).toBe(200);
    const calJson = (await calRes.json()) as {
      upcomingDueDates: Array<{ landName: string }>;
      events: Array<{ day: number; type: string }>;
    };
    expect(calJson.upcomingDueDates.length).toBeGreaterThanOrEqual(3);
    expect(calJson.events.length).toBeGreaterThan(0);

    const calPrefsRes = await apiFetch(
      '/api/calendar/preferences',
      { method: 'PATCH', body: JSON.stringify({ notifyDue3Days: false }) },
      token
    );
    expect(calPrefsRes.status).toBe(200);

    // 9. Monthly Insights
    const insightsRes = await apiFetch('/api/insights', {}, token);
    expect(insightsRes.status).toBe(200);
    const insightsJson = (await insightsRes.json()) as {
      paidInMonth: number;
      savedInMonth: number;
      trend: Array<{ label: string }>;
      contributionsByLand: Array<{ landName: string; amount: number }>;
    };
    expect(insightsJson.trend).toHaveLength(6);
    expect(insightsJson.paidInMonth).toBeGreaterThan(0);
    expect(insightsJson.savedInMonth).toBe(12000);
    expect(insightsJson.contributionsByLand.length).toBeGreaterThan(0);

    // 10. Notifications & Mark all read
    const notifRes = await apiFetch('/api/notifications', {}, token);
    expect(notifRes.status).toBe(200);
    const notifJson = (await notifRes.json()) as {
      unreadCount: number;
      notifications: Array<{ id: string; title: string }>;
    };
    expect(notifJson.unreadCount).toBeGreaterThanOrEqual(4); // 3 seeded + 1 stage milestone

    const readAllRes = await apiFetch('/api/notifications/read-all', { method: 'POST' }, token);
    expect(readAllRes.status).toBe(200);
    const readAllJson = (await readAllRes.json()) as { unreadCount: number };
    expect(readAllJson.unreadCount).toBe(0);

    // 11. Delete created test land
    const delRes = await apiFetch(`/api/lands/${createdJson.land.id}`, { method: 'DELETE' }, token);
    expect(delRes.status).toBe(200);
  });
});
