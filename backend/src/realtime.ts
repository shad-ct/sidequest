import type http from 'node:http';
import { Server, type Socket } from 'socket.io';
import { config } from './config.js';
import { pool } from './db/pool.js';
import { verifyAccessToken } from './lib/tokens.js';

let io: Server | undefined;

/**
 * Socket.IO events (server -> client):
 *  discovery:nearby      { message }                       someone new is exploring nearby (no identity)
 *  encounter:request     { encounter }                     incoming encounter request
 *  encounter:update      { id, status, encounter? }        accepted / declined / cancelled
 *  friend:request        { requestId, from }               incoming friend request
 *  friend:update         { requestId, status }
 *  adventure:progress    { adventureId, progress }         shared progress changed
 *  adventure:participant { adventureId, participants }
 *  adventure:invite      { adventureId, title, joinCode, from }
 * Client -> server:
 *  adventure:subscribe   { adventureId }                   join a room (participants only)
 *  adventure:unsubscribe { adventureId }
 */
export function initRealtime(server: http.Server): Server {
  io = new Server(server, { cors: { origin: config.corsOrigins.includes('*') ? true : config.corsOrigins } });

  io.use((socket, next) => {
    try {
      const token = String(socket.handshake.auth?.token ?? '');
      const claims = verifyAccessToken(token);
      socket.data.userId = claims.sub;
      socket.data.guest = claims.guest;
      next();
    } catch {
      next(new Error('unauthorized'));
    }
  });

  io.on('connection', (socket: Socket) => {
    const userId: string = socket.data.userId;
    socket.join(`user:${userId}`);

    socket.on('adventure:subscribe', async (payload: { adventureId?: string }, ack?: (r: unknown) => void) => {
      try {
        const id = String(payload?.adventureId ?? '');
        const r = await pool.query(
          'SELECT 1 FROM adventure_participants WHERE adventure_id = $1 AND user_id = $2 AND left_at IS NULL', [id, userId]);
        if (!r.rowCount) return ack?.({ ok: false, error: 'not_participant' });
        socket.join(`adventure:${id}`);
        ack?.({ ok: true });
      } catch {
        ack?.({ ok: false, error: 'invalid' });
      }
    });
    socket.on('adventure:unsubscribe', (payload: { adventureId?: string }) => {
      socket.leave(`adventure:${String(payload?.adventureId ?? '')}`);
    });
  });
  return io;
}

export function emitToUser(userId: string, event: string, data: unknown): void {
  io?.to(`user:${userId}`).emit(event, data);
}

export function emitToAdventure(adventureId: string, event: string, data: unknown): void {
  io?.to(`adventure:${adventureId}`).emit(event, data);
}

export function closeRealtime(): Promise<void> {
  return new Promise((resolve) => (io ? io.close(() => resolve()) : resolve()));
}
