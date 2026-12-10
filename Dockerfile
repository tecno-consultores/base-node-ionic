ARG NODE_VERSION=26
ARG BASE_RUNTIME_DISTRO=slim

FROM node:${NODE_VERSION}-${BASE_RUNTIME_DISTRO}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG NODE_VERSION
ARG TARGETARCH
ARG PNPM_VERSION=latest
ARG IONIC_VERSION=latest
ARG CACHE_BUST=""

ENV PNPM_HOME="/pnpm" \
    QA11X_GLOBAL_DIR="/opt/qa11x" \
    NODE_PATH="/opt/qa11x/node_modules:/usr/local/lib/node_modules" \
    PROMPTFOO_DISABLE_TELEMETRY=1 \
    DO_NOT_TRACK=1 \
    SCARF_ANALYTICS=false \
    PATH="/pnpm/bin:/pnpm:/opt/qa11x/node_modules/.bin:$PATH"

WORKDIR /app

RUN --mount=type=cache,id=apt-cache-${NODE_VERSION}-${TARGETARCH},target=/var/cache/apt,sharing=locked \
    --mount=type=cache,id=apt-lists-${NODE_VERSION}-${TARGETARCH},target=/var/lib/apt/lists,sharing=locked \
    : "${CACHE_BUST}" \
    && if [[ -f /etc/apt/apt.conf.d/docker-clean ]]; then mv /etc/apt/apt.conf.d/docker-clean /tmp/docker-clean.bak; fi \
    && DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && DEBIAN_FRONTEND=noninteractive apt-get -y -o APT::Keep-Downloaded-Packages=true dist-upgrade \
    && DEBIAN_FRONTEND=noninteractive apt-get -y -o APT::Keep-Downloaded-Packages=true install --no-install-recommends --no-install-suggests \
        ca-certificates tzdata s3fs awscli wget nano curl git \
    && DEBIAN_FRONTEND=noninteractive apt-get -y autoremove --purge \
    && if [[ -f /tmp/docker-clean.bak ]]; then mv /tmp/docker-clean.bak /etc/apt/apt.conf.d/docker-clean; fi \
    && rm -rf /tmp/*

RUN --mount=type=cache,id=npm-${NODE_VERSION}-${TARGETARCH},target=/root/.npm,sharing=locked \
    --mount=type=cache,id=pnpm-${NODE_VERSION}-${TARGETARCH},target=/cache/pnpm-store,sharing=locked \
    : "${CACHE_BUST}" \
    && groupadd -g 10001 appgroup \
    && useradd -u 10001 -g appgroup -m -d /home/appuser -s /usr/sbin/nologin appuser \
    && mkdir -p "$PNPM_HOME" "$QA11X_GLOBAL_DIR" /home/appuser/.config/pnpm /etc/profile.d \
    && printf "minimum-release-age=1440\n" > /home/appuser/.config/pnpm/rc \
    && npm install -g --no-fund --no-audit "pnpm@${PNPM_VERSION}" \
    && IONIC_VERSION="$IONIC_VERSION" node -e 'const fs=require("fs"); const overrides={typescript:"^5.9.3",tar:"^8.0.2","basic-ftp":"^6.2.6",tmp:"^0.2.7","brace-expansion":"^5.0.13",undici:"^8.12.4",axios:"^1.21.1",ws:"^8.23.0",semver:"^7.8.6","cross-spawn":"^7.0.6"}; fs.writeFileSync("/opt/qa11x/package.json", JSON.stringify({name:"qa11x-v2-global-tools",private:true,dependencies:{"@ionic/cli":process.env.IONIC_VERSION||"latest",promptfoo:"latest","@finos/calm-cli":"latest","@axe-core/playwright":"latest",appium:"latest","@pact-foundation/pact":"latest","@pact-foundation/pact-cli":"latest","markdownlint-cli2":"latest",prettier:"latest","@cyclonedx/cyclonedx-npm":"latest",eslint:"latest","vue-tsc":"latest",typescript:"^5.9.3"},overrides}, null, 2)); fs.writeFileSync("/opt/qa11x/pnpm-workspace.yaml", "overrides:\n" + Object.entries(overrides).map(([k,v]) => `  "${k}": "${v}"`).join("\n") + "\n")' \
    && pnpm_config_store_dir=/cache/pnpm-store pnpm_config_node_linker=hoisted pnpm_config_network_concurrency=4 pnpm_config_child_concurrency=2 pnpm --dir "$QA11X_GLOBAL_DIR" install --prod --ignore-scripts --no-lockfile \
    && for bin in ionic promptfoo pf calm appium pact pact-broker pact-verifier pact-mock-server pact-stub-server pact-plugin pactflow markdownlint-cli2 prettier cyclonedx-npm eslint vue-tsc tsc; do \
         if [[ -e "${QA11X_GLOBAL_DIR}/node_modules/.bin/${bin}" ]]; then \
           ln -sf "${QA11X_GLOBAL_DIR}/node_modules/.bin/${bin}" "/usr/local/bin/${bin}"; \
         fi; \
       done \
    && printf 'export PATH="/pnpm/bin:/pnpm:/opt/qa11x/node_modules/.bin:$PATH"\nexport NODE_PATH="/opt/qa11x/node_modules:/usr/local/lib/node_modules"\nexport PROMPTFOO_DISABLE_TELEMETRY=1\nexport DO_NOT_TRACK=1\nexport SCARF_ANALYTICS=false\n' > /etc/profile.d/qa11x.sh \
    && chmod 0644 /etc/profile.d/qa11x.sh \
    && chmod -R a+rX "$QA11X_GLOBAL_DIR" /usr/local/bin /usr/local/lib/node_modules "$PNPM_HOME" \
    && rm -rf /root/.cache /root/.local/share/pnpm /tmp/* /tmp/.[!.]* /tmp/..?* \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx \
    && chown -R 10001:10001 /app "$PNPM_HOME" /home/appuser

COPY --chmod=0755 npm-shield.sh /usr/local/bin/npm

ENV HOME="/tmp"

ARG BUILD_DATE=""
LABEL org.opencontainers.image.title="sinfallas/base-node-ionic" \
      org.opencontainers.image.authors="Jesus Palencia <sinfallas@gmail.com> (Creado en Tecno Consultores)" \
      org.opencontainers.image.description="Base Node.js ${NODE_VERSION} QA-11X v2 image with pnpm, Ionic CLI, Promptfoo, CALM, Appium, Axe-Core, Pact, markdownlint-cli2, Prettier, CycloneDX, ESLint and vue-tsc" \
      org.opencontainers.image.source="https://github.com/tecno-consultores/base-node-ionic" \
      org.opencontainers.image.url="https://hub.docker.com/r/sinfallas/base-node-ionic" \
      org.opencontainers.image.licenses="GPL-2.0-only" \
      org.opencontainers.image.version="${NODE_VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}"

USER 10001:10001
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
  CMD node --version >/dev/null && pnpm --version >/dev/null && ionic --version >/dev/null && prettier --version >/dev/null && eslint --version >/dev/null && vue-tsc --version >/dev/null && markdownlint-cli2 --version >/dev/null && cyclonedx-npm --version >/dev/null || exit 1
CMD ["/bin/bash"]
