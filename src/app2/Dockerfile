# ------------------------------------------------------------------
# Stage 1 — Build Angular frontend
# ------------------------------------------------------------------
FROM node:20-alpine AS web-build
WORKDIR /build/web
COPY web/package.json web/package-lock.json* ./
RUN npm ci --ignore-scripts
COPY web/ ./
RUN npm run build -- --configuration production

# ------------------------------------------------------------------
# Stage 2 — Build Express server
# ------------------------------------------------------------------
FROM node:20-alpine AS server-build
WORKDIR /build/server
COPY server/package.json server/package-lock.json* ./
RUN npm ci --ignore-scripts
COPY server/ ./
RUN npm run build

# ------------------------------------------------------------------
# Stage 3 — Runtime
# ------------------------------------------------------------------
FROM node:20-alpine
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
WORKDIR /app

# Install production server dependencies only
COPY server/package.json server/package-lock.json* ./
RUN npm ci --omit=dev --ignore-scripts && npm cache clean --force

# Copy compiled server
COPY --from=server-build /build/server/dist ./dist

# Copy Angular build output
COPY --from=web-build /build/web/dist/app2/browser ./web-dist

USER appuser
EXPOSE 3000
ENV NODE_ENV=production
CMD ["node", "dist/index.js"]
