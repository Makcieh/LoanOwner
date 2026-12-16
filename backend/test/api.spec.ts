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
          dueDate: '2026-12-28',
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
});
