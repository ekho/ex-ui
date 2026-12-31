# ========================================================
# Stage: Frontend (Vite)
# ========================================================
FROM --platform=$BUILDPLATFORM node:26-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS frontend
WORKDIR /src/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci
COPY frontend/ ./
COPY internal/web/translation /src/internal/web/translation
RUN npm run build

# ========================================================
# Stage: Builder
# ========================================================
FROM golang:1.27-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS builder
WORKDIR /app
ARG TARGETARCH
ARG TARGETVARIANT

RUN --mount=type=bind,source=deploy/image,target=/inputs sh /inputs/install-apk.sh /inputs/builder.apk.lock

COPY . .
COPY --from=frontend /src/internal/web/dist ./internal/web/dist

ENV CGO_ENABLED=1
ENV CGO_CFLAGS="-D_LARGEFILE64_SOURCE"
ARG EX_UI_VERSION
ARG BUILD_COMMIT
ARG BUILD_DATE
RUN flags="$(sh internal/config/build-flags.sh)" && \
  go build -ldflags "-w -s $flags" -o build/x-ui .
RUN ./DockerInit.sh "$TARGETARCH" "$TARGETVARIANT"

# ========================================================
# Stage: Final image of ex-ui
# ========================================================
FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
ARG EX_UI_VERSION
ARG BUILD_COMMIT
ARG BUILD_DATE
LABEL org.opencontainers.image.title="ex-ui" \
      org.opencontainers.image.source="https://github.com/ekho/ex-ui" \
      org.opencontainers.image.licenses="GPL-3.0-only" \
      org.opencontainers.image.revision="$BUILD_COMMIT" \
      org.opencontainers.image.version="${EX_UI_VERSION:-dev}" \
      org.opencontainers.image.created="$BUILD_DATE" \
      io.github.ekho.ex-ui.upstream.revision="8557685aa14feee51c69e1668890678bd0292380"
ENV TZ=Asia/Tehran
WORKDIR /app

RUN --mount=type=bind,source=deploy/image,target=/inputs sh /inputs/install-apk.sh /inputs/runtime.apk.lock

COPY LICENSE /app/LICENSE
COPY deploy/image/downloads.lock /app/licenses/geodata/downloads.lock
COPY deploy/image/geodata/ /app/licenses/geodata/
COPY --from=builder /app/build/ /app/
COPY --from=builder /app/DockerEntrypoint.sh /app/
COPY --from=builder /app/x-ui.sh /usr/bin/x-ui
COPY --from=builder /app/internal/web/translation /app/internal/web/translation


# Configure fail2ban
RUN rm -f /etc/fail2ban/jail.d/alpine-ssh.conf \
  && cp /etc/fail2ban/jail.conf /etc/fail2ban/jail.local \
  && sed -i "s/^\[ssh\]$/&\nenabled = false/" /etc/fail2ban/jail.local \
  && sed -i "s/^\[sshd\]$/&\nenabled = false/" /etc/fail2ban/jail.local \
  && sed -i "s/#allowipv6 = auto/allowipv6 = auto/g" /etc/fail2ban/fail2ban.conf

RUN chmod +x \
  /app/DockerEntrypoint.sh \
  /app/x-ui \
  /usr/bin/x-ui

ENV XUI_IN_DOCKER="true"
ENV XUI_MAIN_FOLDER="/app"
ENV XUI_ENABLE_FAIL2BAN="true"
ENV XUI_DB_TYPE=""
ENV XUI_DB_DSN=""
EXPOSE 2053
VOLUME [ "/etc/x-ui" ]
CMD [ "./x-ui" ]
ENTRYPOINT [ "/app/DockerEntrypoint.sh" ]
