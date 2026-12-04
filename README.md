# AgriTrack Pro — Firebase Flutter POS

A Flutter source project for an agricultural supply store: email/password staff sign-in, product catalog and editing, stock adjustments, checkout with atomic Firestore transactions, sales history, operating expenses, and profit reporting.

## Firebase setup (required before running)
1. Install Flutter and Dart SDK; run `flutter doctor`.
2. Create a Firebase project at https://console.firebase.google.com and enable **Authentication → Email/Password** and **Cloud Firestore**.
3. Platform folders are included. Connect an Android/iOS device or emulator, or enable a supported desktop/web target.
4. Install Firebase CLI and FlutterFire CLI (`dart pub global activate flutterfire_cli`), log in, then run `flutterfire configure` for your Firebase project. Startup already initializes Firebase with `DefaultFirebaseOptions.currentPlatform` from the generated `firebase_options.dart`.
5. Run `flutter pub get`.
6. Install the backend dependencies with `npm.cmd --prefix functions ci`, then deploy the functions and rules together with `firebase.cmd deploy --only functions,firestore:rules --project agritrackpro-73030`. See [backend deployment](functions/README.md) for billing/runtime requirements and existing-store migration.
7. In Firebase Authentication, manually create an owner account (email/password). Copy its UID and create `users/{uid}` in Firestore with fields `role: "owner"` and `active: true`. For staff, create their Auth user and `users/{uid}` with `role: "staff"` and `active: true`. Never expose a self-service role assignment in the client.
8. Run `flutter run` on a connected Android/iOS device or emulator.

## Role-based workspaces

Owner, staff, cashier, inventory, and customer screens share the AgriTrack Pro
green-and-white theme. Staff have a daily-operations home and can view stock.
Owners can grant individual staff members **Inventory management** in Accounts;
this enables product edits, restocking, and stock movement history. Staff without
the grant can only view inventory. The owner and dedicated inventory role retain
their inventory permissions. Sales, stock adjustments, orders, and product changes
use the `storeOperation` callable function, while Firestore rules deny direct
business writes. Deploy the callable function and rules together before using
this client build:

```powershell
firebase.cmd deploy --only functions,firestore:rules --project agritrackpro-73030
```

## Registration and Google sign-in

The authentication screen supports email/password registration and Google sign-in.
New accounts receive a pending `users/{authUid}` profile with `role: "staff"`
and `active: false` on their first app sign-in. Administrators approve or disable
access from the Accounts tab and can send password reset emails. Passwords are never
displayed or changed directly by an administrator. Disabled access blocks store data;
it does not disable the Firebase Authentication login account. Existing accounts
sync their email when they next sign in. Bootstrap the first owner manually in
Firestore with `role: "owner"` and `active: true`; users cannot assign their own roles.
Deploy the updated rules to enable pending profiles and administrator account management:

```powershell
firebase.cmd deploy --only functions,firestore:rules --project agritrackpro-73030
```

Enable Email/Password and Google in Firebase Console > Authentication > Sign-in
method, and choose a project support email for Google. For Android, run
`./gradlew.bat signingReport` from the `android` directory. Add the debug SHA-1
and SHA-256 fingerprints to the Firebase Android app settings. Add release or
Play App Signing fingerprints before distributing the app.

Download the updated Android configuration from Firebase into
`android/app/google-services.json`. It must include a web OAuth client entry
(`client_type: 3`). Rerun `dart pub global run flutterfire_cli:flutterfire configure`
after enabling Google, then fully stop and rebuild the app. Hot reload cannot
install a new native plugin. Enable Windows Developer Mode if Flutter reports
that plugin symlinks are unavailable, and rerun `flutter pub get`.

For iOS/macOS, complete the Google Sign-In URL scheme and client ID setup in
the [plugin documentation](https://pub.dev/packages/google_sign_in_ios).
Web uses Firebase's Google popup flow; configure authorized domains in Firebase.

## Project folders

All roles use responsive workspaces with persistent navigation on wide screens
and role-specific bottom navigation on phones. Sections load on first visit and
retain their state when switching. The owner console includes Overview, Products,
Sales, Reports, Expenses, Stock history, Receipts, GCash QR, Market trends, and
Orders. Owners and administrators can view product costs and profit reports;
inventory personnel can record and read operating expenses.

Administrators have a separate workspace. They can view products and costs,
stock movements, expenses, sales/profit reports, receipts, trends, and customer
orders. From the Sales & Profit tab, they can generate, save, print, or share a
period-based PDF report. They can also assign roles and enable or disable access
for any account, including owners, but cannot change business or financial records.

The Stock tab's Add product button opens a validated product form for name,
classification (stored as `category`), description, selling price, purchase cost,
quantity, unit, and reorder level. Products without descriptions remain readable.
The Add/Edit form supports Add photo, Change photo, and Remove photo. Images are
selected from the gallery, requested at 512px and quality 60, and limited to 120 KB.
Product photos are uploaded with a restricted Cloudinary unsigned upload preset
from the inventory workspace and the returned `imageUrl` is stored with the product.
The preset name is `agritrackPro` and the folder is
`agritrackPro/products`. Existing
`imageBase64` photos remain supported for backwards compatibility, with a
placeholder fallback for missing or invalid images. Fully rebuild after adding
the native image picker plugin. Editing product details preserves stock; use
Adjust stock for changes.

- [lib/app](lib/app) — application entry widget and shared Material 3 theme
- [lib/models](lib/models) — Firebase entities and report/dashboard calculations
- [lib/services](lib/services) — Firebase repository, report queries, and demo seeding
- [lib/viewmodels](lib/viewmodels) — product performance state and subscriptions
- [lib/views/workspace](lib/views/workspace) — access routing and role navigation
- [lib/views/owner](lib/views/owner) — owner overview, accounts, reports, and payment settings
- [lib/views/cashier](lib/views/cashier) — checkout and receipts
- [lib/views/inventory](lib/views/inventory) — product inventory and stock movement history
- [lib/views/orders](lib/views/orders) — shared customer order tracking and confirmation
- [lib/views/customer](lib/views/customer) — customer home, shopping, and guest catalog
- [lib/views/staff](lib/views/staff), [lib/views/expenses](lib/views/expenses), [lib/views/auth](lib/views/auth) — daily operations, expenses, and sign-in
- [lib/widgets](lib/widgets) — reusable page headers, panels, cards, forms, and feedback
- [lib/utils](lib/utils) — shared currency and date formatting
- [test](test) — widget, calculation, permissions, and checkout regression tests
- [functions](functions) and [firestore.rules](firestore.rules) — trusted business mutations and access rules

Unused in-memory prototype screens and their duplicate models have been removed.
Use `StoreRepository` for business data; do not introduce a second local store.

### Local verification

```powershell
flutter analyze --no-pub
flutter test --no-pub
npm.cmd --prefix functions test
npm.cmd --prefix functions run check
```

The dashboard tests cover phone/desktop layouts, owner order navigation, retry,
receipt details, and weekly sales spanning a month/year boundary. Expense tests
verify validation and preservation of form data after a failed save. Tests use
fake repositories; they do not modify live Firebase records.

## Operational notes / limits
- **No real GCash or bank payment gateway is integrated.** The cashier records the method only after verifying external payment. This is not an automatic payment collection service.
- Sale prices and product costs are copied into each sale when checkout occurs; future product price changes do not rewrite historical gross profit.
- Checkout uses a Firestore transaction to update product stocks and save the sale atomically, preventing concurrent overselling when all writes use this app's transaction path.
- Business writes now use an authenticated Firebase callable with role and input validation. Rules deny direct client business writes. Deploy both functions and rules before using the updated app; see [backend deployment](functions/README.md).
- Reports query the selected period and calculate gross profit and estimated net profit without the previous 500-record cutoff. Add server aggregates before scaling to very large transaction volumes.
- Local analyzer and widget tests verify the client without live Firebase writes. Validate real sign-in, image selection, printing, and callable operations on your target device with your deployed Firebase configuration before release.
- Firestore may require indexes depending on future query changes; check console prompts.
- Role assignment, stock history, detailed digital receipts, and printing/sharing confirmed order receipts are available. Expiry/batch tracking, refunds, durable offline checkout, and tax computation remain outside scope.

## Seed sample products and expenses

Sign in as an active owner and click **Seed sample data** (cloud upload icon) in the Owner console, then **Seed Firebase**. This writes 8 products with generated illustrated PNG thumbnails and 5 expenses to the configured Firestore database. Seed thumbnails continue to use the legacy `imageBase64` field. Prices and expenses are sample Philippine peso amounts. Sample expenses affect profit reports.

The seeder uses stable demo- document IDs and a single transaction. Repeated runs skip existing records, preserving stock changes, product edits, and expense history. Nothing is seeded automatically at startup or during tests. Deploy the callable backend and rules first; the seeder uses the owner-authorized backend.

## Role workspaces and backend deployment

See [functions/README.md](functions/README.md) for deployment, existing-store catalog/receipt migration, role assignment, permissions and emulator checks. Guests can browse the public safe catalog; approved customer accounts can submit pickup or cash-on-delivery preorders with cash or GCash selected as the payment method.
