# ==============================================================================
# ResQ AI Primary Backend - Render Production Container Image
# ==============================================================================
FROM node:20-alpine AS base

# Install curl for container health check and su-exec for Render Persistent Disk permissions
RUN apk add --no-cache curl su-exec

WORKDIR /app

# Install production dependencies first (layer caching)
COPY package*.json ./
RUN npm ci --omit=dev --ignore-scripts

# Copy application source code
COPY config/ ./config/
COPY middleware/ ./middleware/
COPY models/ ./models/
COPY routes/ ./routes/
COPY services/ ./services/
COPY utils/ ./utils/
COPY server.js ./
COPY entrypoint.sh /entrypoint.sh

# Normalize line endings and ensure non-root app ownership
RUN sed -i 's/\r$//' /entrypoint.sh && chmod +x /entrypoint.sh \
    && mkdir -p /app/data && chown -R node:node /app

# Environment defaults (Render injects dynamic PORT at runtime)
ENV NODE_ENV=production \
    HOST=0.0.0.0 \
    PORT=3000 \
    DATA_DIR=/app/data

# Expose default HTTP port
EXPOSE 3000

# Container health probe respecting runtime PORT
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD sh -c 'curl -fsS "http://127.0.0.1:${PORT:-3000}/health" || exit 1'

ENTRYPOINT ["/entrypoint.sh"]
CMD ["node", "server.js"]
