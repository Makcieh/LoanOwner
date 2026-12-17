import { Hono } from 'hono';
import { z } from 'zod';
import { deriveInitials, hashPassword, resolveJwtSecret, signJwt, verifyPassword } from '../auth';
import { initializeFreshUserWorld } from '../db/init_user_world';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { XP_PER_LEVEL } from '../utils/gamification';

const signUpSchema = z.object({
  fullName: z.string().trim().min(2, 'Full name must be at least 2 characters').max(80),
  email: z.string().trim().email('Please provide a valid email address').toLowerCase(),
  password: z.string().min(8, 'Password must be at least 8 characters').max(128),
});

const signInSchema = z.object({
  email: z.string().trim().email('Please provide a valid email address').toLowerCase(),
  password: z.string().min(1, 'Password is required'),
});

interface UserRow {
  id: string;
  full_name: string;
  initials: string;
  email: string;
  password_hash: string;
  password_salt: string;
  xp: number;
  lifetime_xp: number;
  world_level: number;
  streak_days: number;
}

function formatUserResponse(row: Omit<UserRow, 'password_hash' | 'password_salt'>) {
  const nextLevelXp = Math.max(XP_PER_LEVEL, row.world_level * XP_PER_LEVEL);
  const lifetimeXp = Math.max(row.lifetime_xp ?? 0, row.xp, (row.world_level - 1) * XP_PER_LEVEL);
  return {
    id: row.id,
    fullName: row.full_name,
    initials: row.initials,
    email: row.email,
    xp: row.xp,
    lifetimeXp,
    worldLevel: row.world_level,
    nextLevelXp,
    streakDays: row.streak_days,
  };
}

export const authRoutes = new Hono<AppEnv>();

authRoutes.post('/signup', async (c) => {
  const body = await c.req.json().catch(() => null);
  const parsed = signUpSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid sign up payload', details: parsed.error.flatten() }, 400);
  }

  const { fullName, email, password } = parsed.data;
  const existing = await c.env.DB.prepare('SELECT id FROM users WHERE email = ?').bind(email).first();
  if (existing) {
    return c.json({ error: 'An account with this email already exists' }, 409);
  }

  const userId = crypto.randomUUID();
  const initials = deriveInitials(fullName);
  const { hash, salt } = await hashPassword(password);
  const now = new Date().toISOString();

  await c.env.DB.prepare(
    `INSERT INTO users (id, full_name, initials, email, password_hash, password_salt, xp, lifetime_xp, world_level, streak_days, created_at)
     VALUES (?, ?, ?, ?, ?, ?, 0, 0, 1, 0, ?)`
  )
    .bind(userId, fullName, initials, email, hash, salt, now)
    .run();

  await initializeFreshUserWorld(c.env.DB, userId, fullName, initials);

  const secret = resolveJwtSecret(c.env);
  const token = await signJwt(userId, email, secret);

  return c.json(
    {
      token,
      user: formatUserResponse({
        id: userId,
        full_name: fullName,
        initials,
        email,
        xp: 0,
        lifetime_xp: 0,
        world_level: 1,
        streak_days: 0,
      }),
    },
    201
  );
});

authRoutes.post('/signin', async (c) => {
  const body = await c.req.json().catch(() => null);
  const parsed = signInSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid sign in payload', details: parsed.error.flatten() }, 400);
  }

  const { email, password } = parsed.data;
  const user = await c.env.DB.prepare(
    `SELECT id, full_name, initials, email, password_hash, password_salt, xp, lifetime_xp, world_level, streak_days
     FROM users WHERE email = ?`
  )
    .bind(email)
    .first<UserRow>();

  if (!user) {
    return c.json({ error: 'Invalid email or password' }, 401);
  }

  const valid = await verifyPassword(password, user.password_hash, user.password_salt);
  if (!valid) {
    return c.json({ error: 'Invalid email or password' }, 401);
  }

  const secret = resolveJwtSecret(c.env);
  const token = await signJwt(user.id, user.email, secret);

  return c.json({
    token,
    user: formatUserResponse(user),
  });
});

authRoutes.get('/me', requireAuth, async (c) => {
  const userId = c.get('userId');
  const user = await c.env.DB.prepare(
    `SELECT id, full_name, initials, email, xp, lifetime_xp, world_level, streak_days
     FROM users WHERE id = ?`
  )
    .bind(userId)
    .first<Omit<UserRow, 'password_hash' | 'password_salt'>>();

  if (!user) {
    return c.json({ error: 'User not found' }, 404);
  }

  return c.json({ user: formatUserResponse(user) });
});
