import rateLimit, { type Options } from 'express-rate-limit';
import { RedisStore } from 'rate-limit-redis';
import { Redis } from 'ioredis';
import { config } from '../config.js';

let redis: Redis | undefined;
if (config.redisUrl) {
  redis = new Redis(config.redisUrl, { lazyConnect: false, maxRetriesPerRequest: 2 });
  redis.on('error', (e) => console.warn('[redis]', e.message));
}

export function limiter(name: string, windowMs: number, limit: number, opts: Partial<Options> = {}) {
  return rateLimit({
    windowMs, limit, standardHeaders: 'draft-7', legacyHeaders: false,
    keyGenerator: (req) => req.user?.id ?? req.ip ?? 'anon',
    message: { error: { code: 'rate_limited', message: 'Slow down a little and try again soon.' } },
    store: redis ? new RedisStore({ prefix: `rl:${name}:`, sendCommand: (...args: string[]) => redis!.call(args[0], ...args.slice(1)) as never }) : undefined,
    ...opts,
  });
}
