# Changelog

All notable changes to `sinfallas/base-node-ionic` are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.6.0] - 2026-12-31

### Added
- Added standalone Docker Hub overview (`DOCKERHUB.md`).

### Security
- Raised hoisted `pnpm` override floors in `Dockerfile` to `tar@^8.1.5` (`CVE-2026-162048`) and `ws@^8.23.4` (`CVE-2026-162250`) and rebuilt the multi-arch matrix (`22`, `24`, `26`, `latest`).

### Removed
- Removed driverless `appium` (mobile E2E runs in `sinfallas/base-mobile-appium`) and browserless `@axe-core/playwright` (browser a11y runs in `mcr.microsoft.com/playwright`) from `Dockerfile`, `build.sh`, and `README.md`.

### Changed
- Restored executable mode (`+x`) on `build.sh`.
- Migrated legacy `changelog` to Keep a Changelog format (`CHANGELOG.md`).

## [2026-12-09]

### Security
- Removed bundled `npm`/`npx` and bumped `tar` override to `^8.0.2` to resolve Trivy `HIGH` CVEs.

## [2026-12-02]

### Added
- Hardened image with `pnpm` hoisted overrides, `HEALTHCHECK`, QA-11X v2 + `linux/arm64` validation, and updated `README.md`.

## [2026-12-01]

### Changed
- Unified Node `22`/`24`/`26` Dockerfiles into a single `Dockerfile` + `docker-bake.hcl` with persistent BuildKit caches.

## [2026-11-13]

### Added
- Preinstalled QA-11X v2 global toolchain (`promptfoo`, `@finos/calm-cli`, `@pact-foundation/pact`, `markdownlint-cli2`, `prettier`, `eslint`, `vue-tsc`, `@cyclonedx/cyclonedx-npm`).
- Hardened `npm-shield.sh` enforcing `pnpm` over `npm`.

## [2024-11-25]

### Added
- Initial release of `sinfallas/base-node-ionic`.
