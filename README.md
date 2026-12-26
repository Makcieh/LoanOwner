# LoanOwner — Gamified Debt & Savings Tracker (`v0.1.0`)

Turn everyday loans and savings goals into ownable, living pixel-art lands (**Farm**, **House**, **Hotel**, and **Savings Orchard**) that evolve across 4 development stages (**Poor → Developing → Growing → Done**) as you log payments and build payoff streaks with co-owners.

## Repository Structure

```text
LoanOwner/
├── app/       # Responsive Flutter app (Mobile + Web) — Orchard Amber design system
└── backend/   # Cloudflare Workers + Hono + D1 SQLite API
```

## Official `v0.1.0` Release Highlights

- **Clean Production Start (Zero Sample Data):** New accounts open at World Level 1 (`0 XP`, `0 Lands`, `0 Payments`, `0 Notifications`) with onboarding quests and the World Upgrades catalog ready to unlock as you log real payments.
- **Exact Centavo Precision (`₱5,746.99`):** Full 2-decimal peso support across loans, SPayLater products, monthly bills, payments, and calendar totals.
- **SPayLater Hub, `[k/n]` Mid-Term Progress & `My Bills` Schedule:** Track mid-term installments (e.g. `[2/12]` Cash Advance converted to SLoans, `[6/6]` final installment), stepping-down monthly `My Bills` (`Overdue` / `Unpaid` / `Partial` / `Paid`), per-month `Bill Details` breakdown with per-owner subtotals, and 1-tap `Pay This Bill`.
- **Guided Screenshot & Bill Text Importer:** In-app **How to Screenshot** guide (2-screen scrolling capture tutorial + privacy checklist), optional Gemini vision OCR (`POST /api/scanner/parse-bill`), and instant offline pasted-text parsing for Shopee SPayLater, SLoan, and GCash GLoan.
- **Optimized Pixel-Art Lands & Anchored Caretakers:** Tightly cropped, halo-cleaned island and caretaker sprites with pixel-art caretakers positioned directly on each isometric land plot.
- **Stitch Pixel-Art Brand Logo:** Official pixel-art logo applied consistently across Sign In/Sign Up, top bars, navigation rail, web favicon/PWA icons, and Android launcher icons.

## Quick Start

### 1. Cloudflare Workers + D1 Backend (`backend/`)

```bash
cd backend
npm install
npm run db:migrate:local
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
# Update database_id in wrangler.jsonc, then set your secrets:
npx wrangler secret put JWT_SECRET
# Optional: enable automatic screenshot OCR via Gemini Interactions API (`gemini-helium`):
npx wrangler secret put GEMINI_API_KEY
npm run db:migrate:remote
npm run deploy
```

### 2. Flutter App (`app/`)

```bash
cd app
flutter pub get
# Point to your local or deployed Cloudflare Worker API:
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8787
```

Run static analysis, tests, Android APK build, and web build:

```bash
cd app
dart analyze --fatal-infos
flutter test
flutter build apk --release
# Copy built APK for local web QR serving:
#   copy build\app\outputs\flutter-apk\app-release.apk web\downloads\loanowner-v0.1.0.apk
# Or point the Web QR code to a public GitHub Release / Cloudflare R2 URL:
flutter build web --dart-define=APK_DOWNLOAD_URL=https://github.com/Makcieh/LoanOwner/releases/latest/download/loanowner-v0.1.0.apk
```

## Screens Implemented (Mobile & Web Responsive)

1. **Sign In** & **Sign Up** (email/password auth with Stitch pixel-art brand mark and onboarding showcase)
2. **Land Map Overview** (active loan/savings/milestone KPIs, category tabs, structure filters, animated floating pixel-art plots with anchored caretakers, development stage previewer, quick Add Payment modal)
3. **Create Land (Claim New Land)** (3-step wizard with quick presets, custom loan, structure picker, product itemizer, co-owner share splitter, and live preview)
4. **Land Detail** (stage progression, inline payment logger, co-owner contribution bars, payment history)
5. **Land Owners** (caretaker metrics, invite co-owner/saver, caretaker cards with role progress)
6. **Payoff Quests** (World Level & XP bar, streak tracker, All/Active/Claimed filters, interactive XP claiming)
7. **Payoff Calendar** (interactive monthly calendar with paid/due badges, upcoming installments, due reminder toggles)
8. **World Upgrades** (spend XP to unlock & equip Caretaker Crew members and Island Landmarks)
9. **Monthly Insights** (monthly paid/saved KPIs, debt-free projection, 6-month payoff & savings trend chart, contribution by land)
10. **Log Payment** (3-step payment form with live payoff `%` and `+XP` preview, owner attribution, payment method chips, reference note)
11. **Notifications & Reminders** (category filters, mark-all-read, quick actions, system alert banner, reminder preference toggles)
