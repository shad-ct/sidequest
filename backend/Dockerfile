FROM node:20-alpine AS build
WORKDIR /app/backend
COPY backend/package*.json ./
RUN npm install
COPY backend/ ./
RUN npm run build

FROM node:20-alpine
WORKDIR /app/backend
ENV NODE_ENV=production
COPY backend/package*.json ./
RUN npm install --omit=dev && npm install tsx
COPY --from=build /app/backend/dist ./dist
COPY backend/migrations ./migrations
COPY backend/src ./src
COPY content /app/content
ENV CONTENT_DIR=/app/content
EXPOSE 4000
CMD ["sh", "-c", "npx tsx src/db/migrate.ts && node dist/src/index.js"]
