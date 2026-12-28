<p align="center">
  <img src="app/assets/images/loanowner_logo.png" alt="" width="88">
</p>

# LoanOwner

Track loans, installments, and savings in Philippine pesos. Each goal gets a pixel-art plot on your map. As you record payments and deposits, the plot grows from an empty site into a finished farm, house, hotel, or orchard.

**[Open LoanOwner](https://loanowner.maxxfrio123.workers.dev/)** · [Create an account](https://loanowner.maxxfrio123.workers.dev/sign-up) · [Import a bill](#import-a-bill) · [Run locally](#run-locally)

![Desktop land map showing the remaining balance, next installment, and two growing plots](docs/screenshots/desktop.png)

## What’s new in v0.9.1

The Land Map highlights the next payment date in the overview and on each active loan, loan planet, and PayLater hub. Blue marks an upcoming payment, amber means it’s due within three days, and red marks an overdue payment. Labels such as **Due tomorrow** and **2 days overdue** appear beside the full date. Tap the overview date to open the Payoff Calendar. Paid plans and savings goals don’t show payment reminders.

## Your first land

1. **Create an account** with your name, email, and password. Your map starts empty.
2. **Add a goal.** Tap **Build** on mobile or **Claim New Land** on desktop. Choose a loan or savings goal, enter the amount and dates, and review the preview before saving.
3. **Record a payment.** Choose **Pay** on mobile or **Log Payment** on desktop. Select the plot, enter the amount, and check the remaining balance before confirming.
4. **Check what’s next.** Open **Payoff Calendar** for upcoming installments or **Monthly Insights** for trends. On mobile, both are under **More**, along with **Land Owners** and reminders.

LoanOwner records payments you make elsewhere. Always pay your lender through its official channels.

| Land map | Log payment | Payoff calendar |
| :---: | :---: | :---: |
| ![Mobile map with a loan balance and next due date](docs/screenshots/mobile.png) | ![Dark mode payment form with amount shortcuts](docs/screenshots/payment.png) | ![Calendar with upcoming installments](docs/screenshots/calendar.png) |

*Previews use sample data and a fallback font. [View Monthly Insights in dark mode](docs/screenshots/insights.png).*

## Choose how you save

Open **Build → Savings** and enter a goal amount. Choose the pace that fits you.

- **Save anytime** is the default for new goals. Add any amount when you have money to set aside. There’s no deadline or scheduled deposit.
- **Monthly target** suggests a deposit based on your timeline. You can change the amount, skip a month, or make several smaller deposits.

Tap **Save** on the map to record a deposit. To switch plans, open the goal and choose **Edit land**. Your existing deposits and progress stay with the goal. Neither option creates overdue bills or automatic transfers.

## Track a loan for someone else

If a friend uses your SLoan or GLoan account, choose **Loan owner** when you create the loan or review an import. Select the person or use **Add a person**. Each loan can have a different owner, even when you scan several together.

To correct an existing loan, open it from its planet, tap **Loan owner**, and choose **Save owner**. The full balance and progress move to that person. Repeated imports keep the saved assignment unless you change it. The original payer stays on each payment record. Use **Pay** to choose a different payer when you cover an installment.

## Choose a PayLater provider

Open **Build → PayLater**. Choose **Shopee** for SPayLater, **TikTok** for TikTok PayLater, or **Other** and enter a provider name. Use the same name for future orders. Letter case and extra spaces don’t matter.

Each provider has a separate hub on the **PayLater** tab. Existing SPayLater orders and payments stay in the Shopee hub. For TikTok and custom providers, bills are grouped by the month payment is due. You can enter orders manually for any provider. Shopee and TikTok also support screenshots and pasted text.

You remain the account owner. Assign individual orders to the people who used your account. These choices affect tracking in LoanOwner only and do not change your account with the lender.

## Record a shared PayLater bill

Open the provider’s hub and choose **All paid** beside **Who paid?**. Check the month, each person's unpaid share, and the total. Tap **Confirm all paid** to record everyone's contributions for the earliest unpaid bill. Later installments stay open.

The Hub saves a separate history entry for each person. Removing one entry reopens that person's share. If older payments or imported amounts don’t match the item breakdown, check the bill and record payments individually.

## Import a bill

From **Build** or **Create Land**, choose **Scan / Import Bill**. Select the matching provider and open **Guide** for an example.

| Provider | What to include |
| --- | --- |
| GCash GLoan | Expand the loan breakdown. Keep the principal, interest, due date, and installments paid visible in one clear screenshot. |
| Shopee SLoan | Capture the loan details and repayment schedule for the loan you want to track. |
| Shopee SPayLater | Include the billing month, item amounts, and installment counts such as `2/12`. |
| TikTok PayLater | Capture **Amount due**, **Due date**, **Total statement** and the rows under **All transactions**. Include the installment numbers and refund labels. |

**Before uploading**, cover your name, account IDs, phone number, and other personal details. The API sends uploaded screenshots to Google Gemini for text extraction. **Paste text** lets you import without sending an image. When signed in to the hosted app, pasted text may be processed by the LoanOwner API.

Use **Upload** to select your screenshots, then scan. Check the extracted amounts, dates, and installment counts against your statement before saving. If a scan stalls, cancel and retry with a clearer crop, switch to **Paste text**, or enter the details manually.

### Upload progress and scanner limits

The web app shows image transfer progress, then switches to scanning. You can cancel without losing the selected screenshots. **Upload** shows the shared project limits and daily reset in local time. The count covers requests recorded by LoanOwner since the displayed time, including retries. Google can count requests differently, and other apps may share the same project.

If Gemini reports a wait time or a daily limit, image scans pause across the app. **Paste text** remains available and uses no image requests. When hosting your own instance, check [Google AI Studio](https://aistudio.google.com/rate-limit) and set the displayed limits in [scanner_usage.ts](backend/src/utils/scanner_usage.ts) to match your model and tier.

### Scan a TikTok statement across multiple screenshots

1. Open **Build → PayLater → TikTok → Scan / Import Bill** or **Scan Bill** in your TikTok hub.
2. Start at the top of one statement. Scroll down for the next screenshot, keeping one complete row visible in both images. You can select up to four screenshots together or add them individually. The scanner reads each page separately and retries a stalled page once. If it still times out, the images remain selected so you can replace that page and try again.
3. Check the review. The scanner matches overlapping rows and excludes transactions marked **Refund**. Check similar purchases and any cut-off rows before importing.
4. The current bill uses **Amount due**. If **Total statement** differs, review the difference. Selected products also add their remaining installments. Assign owners or clear the product checkboxes to track only the current bill.

On repeat scans, matching installments in your TikTok hub start unchecked. Bills with payments already recorded keep their saved amounts. If your shared items don’t add up to the amount due, verify each person’s share before recording payments.

## Explore your world

- **Shared goals** let you assign contributions to different owners and review who paid each installment.
- **PayLater hubs** group orders into monthly bills by provider. **SLoan** and **GLoan** each have a planet where you can review individual loans.
- **Payoff Quests** award XP for milestones. Spend it on caretakers and landmarks in **World Upgrades**.
- **Light Orchard** and **Dark Orchard** are available from the account menu or desktop sidebar.

## Run locally

The [Flutter client](app/) runs on web and Android. The [API](backend/) uses TypeScript, Hono, Cloudflare Workers, and D1. Use Flutter with Dart 3.11.5 or a compatible later 3.x version, Node.js 22.19+ and npm.

### Try the interface without a backend

```sh
git clone https://github.com/Makcieh/LoanOwner.git
cd LoanOwner/app
flutter pub get
flutter run -d chrome
```

Without `API_BASE_URL`, the app uses demo mode. Use sample details here. Pasted text works without a Gemini key. Screenshot scanning requires a signed-in API session.

### Connect a local API

From the repository root, prepare the backend in a second terminal.

```sh
cd backend
npm ci
npm run db:migrate:local
```

Copy [`.dev.vars.example`](backend/.dev.vars.example) to `backend/.dev.vars` and set the following values. Keep this file local.

| Variable | Purpose |
| --- | --- |
| `JWT_SECRET` | A random secret of at least 32 bytes for signing sessions. |
| `CORS_ORIGIN` | Set to `http://localhost:5100` for the Chrome command below. |
| `GEMINI_API_KEY` | Optional. Enables screenshot extraction on the Worker. |

Run `npm run dev` in `backend/`. Check [the local health endpoint](http://127.0.0.1:8787/api/health), then run the client from `app/`.

```sh
flutter run -d chrome --web-hostname=localhost --web-port=5100 --dart-define=API_BASE_URL=http://127.0.0.1:8787
```

### Verify changes

From `app/`, run `dart analyze --fatal-infos` and `flutter test`. From `backend/`, run `npm run typecheck` and `npm test`.

### Deploy your own instance

1. Sign in with `npx wrangler login` from `backend/`. Choose your own Worker names in the [backend](backend/wrangler.jsonc) and [web](app/wrangler.jsonc) configurations.
2. Create a D1 database with `npx wrangler d1 create loanowner-db`. Replace the example deployment’s database ID with yours, keep the binding named `DB`, and set `CORS_ORIGIN` to your web origin without a trailing slash.
3. In `backend/`, run `npm run db:migrate:remote` and `npm run deploy`. Set the Worker secret with `npx wrangler secret put JWT_SECRET` and optionally `npx wrangler secret put GEMINI_API_KEY`. Keep both values out of the client build.
4. From `app/`, replace the example API origin below with your deployed API URL. The web Worker serves the Flutter build and routes deep links back to the app.

```sh
flutter build web --release --dart-define=API_BASE_URL=https://your-api.example.com
cd ../backend
npx wrangler deploy --config ../app/wrangler.jsonc
```

For Android, run `flutter build apk --release --dart-define=API_BASE_URL=https://your-api.example.com` from `app/`. To point the web download button and QR code to your own hosted APK, add `--dart-define=APK_DOWNLOAD_URL=https://your-site.example.com/app.apk` to the web build. APK files are excluded from the web deployment.

## Feedback and license

[Report a bug or suggest a feature](https://github.com/Makcieh/LoanOwner/issues). Include the device, screen, and steps to reproduce. Use made-up amounts and redact personal information in screenshots.

Released under the [MIT License](LICENSE).
