# LoanOwner Gamified Debt Tracker — Build Progress

STATUS: IN_PROGRESS
LAST_UPDATED: 2026-12-14T14:53:00Z
STITCH_PROJECT: projects/10755134269993566124
REPOSITORY: https://github.com/Makcieh/LoanOwner.git

## Architecture Overview
- `backend/`: Cloudflare Workers + Hono + D1 SQLite API (TypeScript, Web Crypto PBKDF2 + HMAC-SHA256 JWT, Zod validation, Vitest Cloudflare Workers tests)
- `app/`: Responsive Flutter app (Mobile + Web) faithfully implementing the LoanOwner — Orchard Amber Design System, all 15 Stitch pixel-art assets, and all 12 views (24 Mobile + Web layouts) with MVVM architecture, `go_router`, live Cloudflare API client, and seamless local demo fallback.

## Milestone Checklist

### Phase 1: Discovery & Monorepo Setup
- [x] Inspect Google Stitch Design System (`LoanOwner — Orchard Amber`) and all 24 screen layouts
- [x] Extract inventory of all 15 pixel-art Stitch assets (land stages, caretakers, logo)
- [x] Initialize monorepo `.gitignore`, `README.md`, `PROGRESS.md`, and push initial commit to `origin`

### Phase 2: Cloudflare Workers + D1 Backend (`backend/`)
- [x] Scaffold `backend/` (`package.json`, `tsconfig.json`, `wrangler.jsonc`, `vitest.config.ts`) and run `npm install` + `wrangler types`
- [x] Author D1 SQLite schema migration (`migrations/0001_init.sql`) and seed data (`seed.sql` + per-user starter seeder)
- [x] Implement Web Crypto auth (PBKDF2 password hashing + HMAC-SHA256 JWT + `timingSafeEqual`) and auth routes (`/api/auth/*`)
- [x] Implement gamification engine and CRUD API routes:
  - [x] Lands (`/api/lands`, `/api/lands/:id`, `/api/lands/:id/owners`)
  - [x] Payments (`/api/payments` — updates balances, stages, owner shares, XP, streak, quests, notifications)
  - [x] Land Owners / Caretakers (`/api/owners`)
  - [x] Payoff Quests (`/api/quests`, `/api/quests/:id/claim`)
  - [x] Payoff Calendar (`/api/calendar`, `/api/calendar/preferences`)
  - [x] World Upgrades (`/api/upgrades`, `/api/upgrades/:id/unlock`, `/api/upgrades/:id/equip`)
  - [x] Monthly Insights (`/api/insights`)
  - [x] Notifications (`/api/notifications`, `/api/notifications/read-all`, `/api/notifications/:id/read`, `/api/notifications/preferences`)
- [x] Write and pass full Workers runtime tests (`npm test`) and TypeScript type-check (`npm run typecheck`)
- [x] Commit and push Phase 2 to `origin`

### Phase 3: Flutter App Scaffold & Design System (`app/`)
- [ ] Create Flutter project in `app/` (mobile + web) and extract all 15 Stitch pixel-art images into `app/assets/images/`
- [ ] Configure `pubspec.yaml` (`go_router`, `http`, `google_fonts`, `intl`, `shared_preferences`) and run `flutter pub get`
- [ ] Implement Orchard Amber Design System (`lightTheme` & `darkTheme`, Fredoka / Varela Round / JetBrains Mono typography, spacing & radius tokens)
- [ ] Implement Domain models, HTTP API client (`CloudflareApiService`), Local demo store (`DemoWorldStore`), and `LoanOwnerRepository` + `LoanOwnerAppController`
- [ ] Implement shared tactile components (`AppShell` responsive bottom nav + web rail, `FloatingLandIsland` animated pixel-art plot + caretakers, `OwnerAvatarStack`, `StageBadge`, `MetricCard`)
- [ ] Commit and push Phase 3 to `origin`

### Phase 4: All 12 Flutter Views (Responsive Mobile + Web)
- [ ] 1. Sign In (Mobile + Web two-column showcase)
- [ ] 2. Sign Up (Mobile + Web two-column showcase)
- [ ] 3. Land Map Overview (Mobile + Web, metrics, tabs, structure filters, floating plots, Possible Lands previewer, Add Payment modal)
- [ ] 4. Create Land / Claim New Land (Mobile + Web, 3-step form, presets, product itemizer, co-owner share splitter, live preview)
- [ ] 5. Land Detail (Mobile + Web, stage progress, inline quick payment, co-owner breakdown, payment history)
- [ ] 6. Land Owners (Mobile + Web, caretaker KPIs, invite caretaker, caretaker cards with pixel-art avatars)
- [ ] 7. Payoff Quests (Mobile + Web, World Level XP bar, streak, filters, Claim XP interaction)
- [ ] 8. Payoff Calendar (Mobile + Web, interactive December/monthly calendar grid, upcoming due dates, due reminder toggles)
- [ ] 9. World Upgrades (Mobile + Web, available XP, Caretaker Crew unlock/equip, Island Landmarks)
- [ ] 10. Monthly Insights (Mobile + Web, monthly KPIs, debt-free projection, 6-month trend chart, contribution by land)
- [ ] 11. Log Payment (Mobile + Web, 3-step payment logger with live XP/progress preview, owner attribution, method chips, receipt note)
- [ ] 12. Notifications & Reminders (Mobile + Web, unread badge, Mark all read, category filters, system notifications card, alert preferences)
- [ ] Commit and push Phase 4 to `origin`

### Phase 5: Verification, Tests, Web Build & Final Push
- [ ] Write unit tests (models, gamification, repository) and comprehensive widget tests across all 12 views (Mobile & Web viewports)
- [ ] Run `dart analyze`, `flutter test`, and `flutter build web` — fix all warnings/errors
- [ ] Run backend `npm run typecheck` and `npm test` — confirm all green
- [ ] Mark `STATUS: COMPLETE`, remove `.build.lock`, commit and push final state to `origin`
