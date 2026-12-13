import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { config } from './config.js';
import { pool } from './db/pool.js';
import { errorMiddleware } from './lib/errors.js';
import { limiter } from './lib/rateLimit.js';
import { optionalAuth } from './middleware/auth.js';
import { adminRouter } from './routes/admin.js';
import { adventuresRouter } from './routes/adventures.js';
import { authRouter } from './routes/auth.js';
import { collectionRouter } from './routes/collection.js';
import { discoveryRouter } from './routes/discovery.js';
import { encountersRouter } from './routes/encounters.js';
import { hotspotsRouter } from './routes/hotspots.js';
import { missionsRouter } from './routes/missions.js';
import { socialRouter } from './routes/social.js';
import { storiesRouter } from './routes/stories.js';
import { syncRouter } from './routes/sync.js';
import { usersRouter } from './routes/users.js';

export function createApp() {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 1);
  app.use(helmet());
  app.use(cors({ origin: config.corsOrigins.includes('*') ? true : config.corsOrigins }));
  app.use(express.json({ limit: '256kb' }));
  app.use(optionalAuth);
  app.use(limiter('global', 60_000, 300));

  app.get('/health', async (_req, res) => {
    try { await pool.query('SELECT 1'); res.json({ ok: true }); }
    catch { res.status(503).json({ ok: false }); }
  });

  const v1 = express.Router();
  v1.use('/auth', authRouter);
  v1.use('/users', usersRouter);
  v1.use('/missions', missionsRouter);
  v1.use('/sync', syncRouter);
  v1.use('/collection', collectionRouter);
  v1.use('/discovery', discoveryRouter);
  v1.use('/encounters', encountersRouter);
  v1.use('/social', socialRouter);
  v1.use('/hotspots', hotspotsRouter);
  v1.use('/adventures', adventuresRouter);
  v1.use('/stories', storiesRouter);
  v1.use('/admin', adminRouter);
  app.use('/v1', v1);

  app.use((_req, res) => res.status(404).json({ error: { code: 'not_found', message: 'Route not found' } }));
  app.use(errorMiddleware);
  return app;
}
