import http from 'node:http';
import { createApp } from './app.js';
import { config } from './config.js';
import { pool } from './db/pool.js';
import { purgeExpiredPresence } from './lib/presence.js';
import { closeRealtime, initRealtime } from './realtime.js';

const app = createApp();
const server = http.createServer(app);
initRealtime(server);

const janitor = setInterval(() => { purgeExpiredPresence(pool).catch((e) => console.warn('[janitor]', e.message)); }, 60_000);

server.listen(config.port, () => console.log(`[sidequest] API listening on :${config.port} (${config.env})`));

async function shutdown() {
  clearInterval(janitor);
  await closeRealtime();
  server.close(() => pool.end().then(() => process.exit(0)));
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
