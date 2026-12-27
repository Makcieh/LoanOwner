import { Hono } from 'hono';
import { z } from 'zod';
import { deriveInitials } from '../auth';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';

const inviteOwnerSchema = z.object({
  name: z.string().trim().min(2, 'Name must be at least 2 characters').max(80),
  roleTitle: z.string().trim().min(2).max(40).default('Co-owner'),
  avatarKey: z.enum(['farmer', 'gardener', 'builder', 'harvester']).default('gardener'),
  colorTone: z.enum(['primary', 'secondary', 'tertiary']).default('secondary'),
});

const updateOwnerSchema = z.object({
  name: z.string().trim().min(2).max(80).optional(),
  roleTitle: z.string().trim().min(2).max(40).optional(),
  avatarKey: z.enum(['farmer', 'gardener', 'builder', 'harvester']).optional(),
  colorTone: z.enum(['primary', 'secondary', 'tertiary']).optional(),
});

export const ownerRoutes = new Hono<AppEnv>();
ownerRoutes.use('*', requireAuth);

ownerRoutes.get('/', async (c) => {
  const userId = c.get('userId');

  const [caretakersRes, sharesRes, landsRes] = await Promise.all([
    c.env.DB.prepare(
      `SELECT id, name, initials, role_title, avatar_key, color_tone, is_self, created_at
       FROM caretakers WHERE user_id = ? ORDER BY is_self DESC, created_at ASC`
    )
      .bind(userId)
      .all<{
        id: string;
        name: string;
        initials: string;
        role_title: string;
        avatar_key: string;
        color_tone: string;
        is_self: number;
        created_at: string;
      }>(),
    c.env.DB.prepare(
      `SELECT lo.caretaker_id, lo.land_id, lo.share_amount, lo.paid_amount, l.name AS land_name, l.category
       FROM land_owners lo
       JOIN lands l ON l.id = lo.land_id
       WHERE l.user_id = ?`
    )
      .bind(userId)
      .all<{
        caretaker_id: string;
        land_id: string;
        share_amount: number;
        paid_amount: number;
        land_name: string;
        category: string;
      }>(),
    c.env.DB.prepare(`SELECT id, category FROM lands WHERE user_id = ?`)
      .bind(userId)
      .all<{ id: string; category: string }>(),
  ]);

  const sharesByCaretaker = new Map<string, typeof sharesRes.results>();
  for (const s of sharesRes.results) {
    const arr = sharesByCaretaker.get(s.caretaker_id) ?? [];
    arr.push(s);
    sharesByCaretaker.set(s.caretaker_id, arr);
  }

  let yourSharePaid = 0;
  let yourShareTotal = 0;
  let coOwnersPaid = 0;
  let coOwnersTotal = 0;

  const caretakers = caretakersRes.results.map((ct) => {
    const linked = sharesByCaretaker.get(ct.id) ?? [];
    const totalShare = linked.reduce((sum, s) => sum + s.share_amount, 0);
    const totalPaid = linked.reduce((sum, s) => sum + s.paid_amount, 0);
    const progressPercent = totalShare > 0 ? Math.min(100, Math.round((totalPaid / totalShare) * 100)) : 0;

    if (ct.is_self === 1) {
      yourSharePaid += totalPaid;
      yourShareTotal += totalShare;
    } else {
      coOwnersPaid += totalPaid;
      coOwnersTotal += totalShare;
    }

    const primaryLand = linked[0] ?? null;
    return {
      id: ct.id,
      name: ct.is_self === 1 ? 'You (Owner)' : ct.name,
      rawName: ct.name,
      initials: ct.initials,
      roleTitle: ct.role_title,
      avatarKey: ct.avatar_key,
      colorTone: ct.color_tone,
      isSelf: ct.is_self === 1,
      landsCount: linked.length,
      primaryLandId: primaryLand?.land_id ?? null,
      primaryLandName: primaryLand?.land_name ?? null,
      primaryLandCategory: primaryLand?.category ?? null,
      totalShare,
      totalPaid,
      progressPercent,
    };
  });

  const ownerCountByLand = new Map<string, number>();
  for (const s of sharesRes.results) {
    ownerCountByLand.set(s.land_id, (ownerCountByLand.get(s.land_id) ?? 0) + 1);
  }
  const sharedLandsCount = landsRes.results.filter((l) => (ownerCountByLand.get(l.id) ?? 0) > 1).length;
  const soloLandsCount = Math.max(0, landsRes.results.length - sharedLandsCount);

  return c.json({
    summary: {
      activeCaretakers: caretakers.length,
      sharedLandsCount,
      soloLandsCount,
      yourSharePaid,
      yourShareTotal,
      coOwnersPaid,
      coOwnersTotal,
    },
    caretakers,
  });
});

ownerRoutes.post('/', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = inviteOwnerSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid caretaker payload', details: parsed.error.flatten() }, 400);
  }

  const { name, roleTitle, avatarKey, colorTone } = parsed.data;
  const id = crypto.randomUUID();
  const initials = deriveInitials(name);
  const now = new Date().toISOString();

  await c.env.DB.prepare(
    `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)`
  )
    .bind(id, userId, name, initials, roleTitle, avatarKey, colorTone, now)
    .run();

  await c.env.DB.prepare(
    `UPDATE quests
     SET current_progress = MIN(target_progress, current_progress + 1),
         status = CASE WHEN current_progress + 1 >= target_progress THEN 'ready' ELSE 'active' END,
         due_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Ready to claim' ELSE due_label END,
         action_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Claim XP' ELSE action_label END
     WHERE user_id = ? AND progress_unit = 'invites' AND status = 'active'`
  )
    .bind(userId)
    .run();

  return c.json(
    {
      caretaker: {
        id,
        name,
        rawName: name,
        initials,
        roleTitle,
        avatarKey,
        colorTone,
        isSelf: false,
        landsCount: 0,
        primaryLandId: null,
        primaryLandName: null,
        primaryLandCategory: null,
        totalShare: 0,
        totalPaid: 0,
        progressPercent: 0,
      },
    },
    201
  );
});

ownerRoutes.patch('/:id', async (c) => {
  const userId = c.get('userId');
  const caretakerId = c.req.param('id');
  const body = await c.req.json().catch(() => null);
  const parsed = updateOwnerSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid caretaker update payload', details: parsed.error.flatten() }, 400);
  }

  const existing = await c.env.DB.prepare(
    `SELECT id, name, initials, role_title, avatar_key, color_tone, is_self FROM caretakers WHERE id = ? AND user_id = ?`
  )
    .bind(caretakerId, userId)
    .first<{
      id: string;
      name: string;
      initials: string;
      role_title: string;
      avatar_key: string;
      color_tone: string;
      is_self: number;
    }>();

  if (!existing) return c.json({ error: 'Caretaker not found' }, 404);

  const nextName = parsed.data.name ?? existing.name;
  const nextInitials = parsed.data.name ? deriveInitials(nextName) : existing.initials;

  await c.env.DB.prepare(
    `UPDATE caretakers SET name = ?, initials = ?, role_title = ?, avatar_key = ?, color_tone = ? WHERE id = ? AND user_id = ?`
  )
    .bind(
      nextName,
      nextInitials,
      parsed.data.roleTitle ?? existing.role_title,
      parsed.data.avatarKey ?? existing.avatar_key,
      parsed.data.colorTone ?? existing.color_tone,
      caretakerId,
      userId
    )
    .run();

  return c.json({ updated: true, id: caretakerId });
});

ownerRoutes.delete('/:id', async (c) => {
  const userId = c.get('userId');
  const caretakerId = c.req.param('id');

  const existing = await c.env.DB.prepare(
    `SELECT id, is_self FROM caretakers WHERE id = ? AND user_id = ?`
  )
    .bind(caretakerId, userId)
    .first<{ id: string; is_self: number }>();

  if (!existing) return c.json({ error: 'Caretaker not found' }, 404);
  if (existing.is_self === 1) {
    return c.json({ error: 'Cannot remove your own caretaker profile' }, 400);
  }

  const sole = await c.env.DB.prepare(
    `SELECT 1 FROM land_owners o JOIN lands l ON l.id = o.land_id
     WHERE l.user_id = ? AND o.caretaker_id = ?
       AND (SELECT COUNT(*) FROM land_owners WHERE land_id = l.id) = 1 LIMIT 1`
  ).bind(userId, caretakerId).first();
  if (sole) return c.json({ error: 'Assign a new owner to this person’s loan before removing them.' }, 400);

  const payCount = await c.env.DB.prepare(
    `SELECT COUNT(*) AS cnt FROM payments WHERE user_id = ? AND caretaker_id = ?`
  )
    .bind(userId, caretakerId)
    .first<{ cnt: number }>();
  if ((payCount?.cnt ?? 0) > 0) {
    return c.json({ error: 'Cannot remove a caretaker with logged payments. Delete their payments first.' }, 400);
  }

  await c.env.DB.batch([
    c.env.DB.prepare(`DELETE FROM caretakers WHERE id = ? AND user_id = ?`).bind(caretakerId, userId),
    c.env.DB.prepare(
      `UPDATE lands
       SET category = 'my_lands', updated_at = ?
       WHERE user_id = ? AND category = 'shared'
         AND (SELECT COUNT(*) FROM land_owners lo WHERE lo.land_id = lands.id) <= 1`
    ).bind(new Date().toISOString(), userId),
  ]);

  return c.json({ deleted: true, id: caretakerId });
});
