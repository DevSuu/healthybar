FROM node:24-alpine

RUN apk add --no-cache tzdata
ENV TZ=Asia/Ho_Chi_Minh
ENV NODE_ENV=production
ENV PORT=3456
ENV DATA_DIR=/app/data

WORKDIR /app
COPY server.js seedData.js applyUserTetMenu.js ./
COPY public ./public

RUN mkdir -p /app/data
VOLUME ["/app/data"]

EXPOSE 3456

HEALTHCHECK --interval=20s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3456/api/health || exit 1

CMD ["node", "server.js"]
