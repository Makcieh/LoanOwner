import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { authRoutes } from './routes/auth';
import { calendarRoutes } from './routes/calendar';
import { insightRoutes } from './routes/insights';
import { landRoutes } from './routes/lands';
import { notificationRoutes } from './routes/notifications';
import { ownerRoutes } from './routes/owners';
import { paymentRoutes } from './routes/payments';
import { questRoutes } from './routes/quests';
import { scannerRoutes } from './routes/scanner';
import { upgradeRoutes } from './routes/upgrades';
import type { AppEnv } from './types';

export const app = new Hono<AppEnv>();

app.use('*', async (c, next) => {
  const origin = c.env.CORS_ORIGIN || '*';
  const middleware = cors({
    origin,
    allowMethods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
    allowHeaders: ['Content-Type', 'Authorization'],
  });
  return middleware(c, next);
});

app.use('*', async (c, next) => {
  const start = Date.now();
  await next();
  console.log(
    JSON.stringify({
      message: 'request completed',
      method: c.req.method,
      path: c.req.path,
      status: c.res.status,
      durationMs: Date.now() - start,
    })
  );
});

app.get('/api/health', (c) => {
  return c.json({
    ok: true,
    service: c.env.APP_NAME ?? 'LoanOwner API',
    timestamp: new Date().toISOString(),
  });
});

app.route('/api/auth', authRoutes);
app.route('/api/lands', landRoutes);
app.route('/api/payments', paymentRoutes);
app.route('/api/owners', ownerRoutes);
app.route('/api/quests', questRoutes);
app.route('/api/calendar', calendarRoutes);
app.route('/api/upgrades', upgradeRoutes);
app.route('/api/insights', insightRoutes);
app.route('/api/notifications', notificationRoutes);
app.route('/api/scanner', scannerRoutes);

app.notFound((c) => {
  return c.json({ error: 'Route not found', path: c.req.path }, 404);
});

app.onError((err, c) => {
  console.error(
    JSON.stringify({
      message: 'unhandled worker error',
      path: c.req.path,
      method: c.req.method,
      error: err instanceof Error ? err.message : String(err),
    })
  );
  return c.json({ error: 'Internal server error' }, 500);
});

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    return app.fetch(request, env, ctx);
  },
} satisfies ExportedHandler<Env>;
