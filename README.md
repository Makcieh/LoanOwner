# LoanOwner — Gamified Debt & Savings Tracker

Turn everyday loans and savings goals into ownable, living pixel-art lands (**Farm**, **House**, **Hotel**, and **Savings Orchard**) that evolve across 4 development stages (**Poor → Developing → Growing → Done**) as you log payments and build payoff streaks with co-owners.

## Repository Structure

```text
LoanOwner/
├── app/       # Responsive Flutter app (Mobile + Web) — Orchard Amber design system
└── backend/   # Cloudflare Workers + Hono + D1 SQLite API
```

## Quick Start

### 1. Cloudflare Workers + D1 Backend (`backend/`)

```bash
cd backend
npm install
npm run db:migrate:local
npm run db:seed:local
npm run dev
```

Run tests and type-checks:

```bash
cd backend
npm run typecheck
npm test
```

Deploy to Cloudflare:

```bash
cd backend
npx wrangler d1 create loanowner-db
# Update database_id in wrangler.jsonc, then set your JWT secret:
npx wrangler secret put JWT_SECRET
npm run db:migrate:remote
npm run deploy
```

### 2. Flutter App (`app/`)

```bash
cd app
flutter pub get
# Run on Web (defaults to local demo mode if backend isn't running, or pass API URL):
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8787
```

Run static analysis, tests, and web build:

```bash
cd app
dart analyze
flutter test
flutter build web
```

## Screens Implemented (Mobile & Web Responsive)

1. **Sign In** & **Sign Up** (email/password auth + quick demo entry)
2. **Land Map Overview** (active loan/savings/milestone KPIs, category tabs, structure filters, animated floating pixel-art plots, development stage previewer, quick Add Payment modal)
3. **Create Land (Claim New Land)** (3-step wizard with loan presets, custom loan, structure picker, SLoan product itemizer, co-owner share splitter, and live preview)
4. **Land Detail** (stage progression, inline payment logger, co-owner contribution bars, payment history)
5. **Land Owners** (caretaker metrics, invite co-owner/saver, caretaker cards with role progress)
6. **Payoff Quests** (World Level & XP bar, streak tracker, All/Active/Claimed filters, interactive XP claiming)
7. **Payoff Calendar** (interactive monthly calendar with paid/due badges, upcoming installments, due reminder toggles)
8. **World Upgrades** (spend XP to unlock & equip Caretaker Crew members and Island Landmarks)
9. **Monthly Insights** (monthly paid/saved KPIs, debt-free projection, 6-month payoff & savings trend chart, contribution by land)
10. **Log Payment** (3-step payment form with live payoff `%` and `+XP` preview, owner attribution, payment method chips, reference note)
11. **Notifications & Reminders** (category filters, mark-all-read, quick actions, system alert banner, reminder preference toggles)
