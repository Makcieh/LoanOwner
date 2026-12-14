import { Hono } from 'hono';
import { z } from 'zod';
import { deriveInitials, hashPassword, resolveJwtSecret, signJwt, verifyPassword } from '../auth';
import { ensureDemoUser, seedStarterWorldForUser } from '../db/seed_demo';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';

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
  world_level: number;
  streak_days: number;
}

function formatUserResponse(row: Omit<UserRow, 'password_hash' | 'password_salt'>) {
  const nextLevelXp = Math.max(2000, (Math.floor(row.xp / 2000) + 1) * 2000);
  return {
    id: row.id,
    fullName: row.full_name,
    initials: row.initials,
    email: row.email,
    xp: row.xp,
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
    `INSERT INTO users (id, full_name, initials, email, password_hash, password_salt, xp, world_level, streak_days, created_at)
     VALUES (?, ?, ?, ?, ?, ?, 1280, 12, 14, ?)`
  )
    .bind(userId, fullName, initials, email, hash, salt, now)
    .run();

  await seedStarterWorldForUser(c.env.DB, userId, fullName, initials);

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
        xp: 1280,
        world_level: 12,
        streak_days: 14,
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
    `SELECT id, full_name, initials, email, password_hash, password_salt, xp, world_level, streak_days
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

authRoutes.post('/demo', async (c) => {
  const user = await ensureDemoUser(c.env.DB);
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
    `SELECT id, full_name, initials, email, xp, world_level, streak_days
     FROM users WHERE id = ?`
  )
    .bind(userId)
    .first<Omit<UserRow, 'password_hash' | 'password_salt'>>();

  if (!user) {
    return c.json({ error: 'User not found' }, 404);
  }

  return c.json({ user: formatUserResponse(user) });
});
