FROM node:22-slim

WORKDIR /app

# Copy only production backend files (zero external npm dependencies needed!)
COPY package.json ./
COPY src ./src
COPY db ./db
COPY public ./public

# Persistent directory for SQLite database (mount Render Disk at /var/data)
RUN mkdir -p /var/data && chown -R node:node /app /var/data

USER node

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=4000
ENV DB_PATH=/var/data/chalo_go.sqlite
ENV EXPOSE_DEV_OTP=false

EXPOSE 4000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || 4000) + '/api/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["node", "src/server.js"]
