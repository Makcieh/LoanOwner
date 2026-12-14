import type { MiddlewareHandler } from 'hono';
import { resolveJwtSecret, verifyJwt } from '../auth';
import type { AppEnv } from '../types';

export const requireAuth: MiddlewareHandler<AppEnv> = async (c, next) => {
  const authHeader = c.req.header('Authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) {
    return c.json({ error: 'Missing or invalid authorization token' }, 401);
  }

  const token = authHeader.slice(7).trim();
  if (!token) {
    return c.json({ error: 'Missing authorization token' }, 401);
  }

  try {
    const secret = resolveJwtSecret(c.env);
    const payload = await verifyJwt(token, secret);
    if (!payload) {
      return c.json({ error: 'Invalid or expired authorization token' }, 401);
    }

    c.set('userId', payload.sub);
    c.set('userEmail', payload.email);
    await next();
  } catch (error) {
    console.error(
      JSON.stringify({
        message: 'auth middleware failed',
        error: error instanceof Error ? error.message : String(error),
      })
    );
    return c.json({ error: 'Authentication verification failed' }, 500);
  }
};
