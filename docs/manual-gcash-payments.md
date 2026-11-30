# Manual GCash payments

AgriTrack Pro never moves money, opens a payment session, validates a GCash screenshot automatically, or requests a password, OTP or MPIN. Customers pay independently in GCash; only the receiving business owner verifies receipt of funds.

## Deployment

Deploy the callable, security rules, and indexes together before distributing the updated Android app:

```powershell
npm.cmd --prefix functions ci
firebase.cmd deploy --only functions:store:storeOperation,firestore:rules,firestore:indexes
flutter build apk --release
```

Deployment uses the configured Firebase project and the project's existing billing/configuration. No payment gateway or paid payment processing dependency is added. These changes have not been deployed by the coding agent.

The application retains the existing single-store architecture. The first saved GCash configuration binds the receiving business to its owner's Firebase UID. Other owner accounts cannot replace that configuration or approve its payments.

## Owner setup and verification

1. Open **GCash QR**. Upload the existing QR from the gallery, enter the account name, Philippine mobile number, business/farm name, and owner's name. Enable payments and save. Preview, replacement, removal, and disabling are supported. Removal disables new GCash payments.
2. Open **Verify payments** to review pending submissions. Open an order to inspect the customer, server-validated items and amount, reference number, submission timestamp and zoomable private proof.
3. Independently check incoming funds in GCash. **Confirm Payment** requires explicit confirmation and creates the paid sale, stock movements, immutable digital receipt, verification timestamp and verifier UID in one Firestore transaction.
4. **Reject Payment** requires a reason and allows the customer to submit a new proof. All proof submissions are retained for audit.
5. After approval, use **Process Order**, **Mark Ready for Pickup or Delivery**, and **Complete Order** in sequence. Unverified payments cannot unlock these actions.

Inventory is deducted at approval, not at the time a cart is created. If stock has run out before approval, replenish it or resolve the order directly with the customer before confirming. Payment and order statuses remain separate. Cash purchases keep their existing cash collection workflow; GCash cannot bypass owner verification through POS checkout or staff confirmation.

## Customer use

1. In **Shop**, review quantities, unit prices and total; enter the real customer name and delivery address if applicable. Choose GCash when enabled.
2. The saved order shows the owner-uploaded QR, account name/mobile and authoritative payable amount. **Save QR Code** saves to Pictures/AgriTrackPro on Android 10+; earlier Android versions use the system file picker.
3. Open GCash independently and scan the QR or select its saved image. Verify the receiving account and exact amount before paying.
4. Return to the order, select the successful transaction screenshot, enter the numeric GCash reference, and **Submit Payment**. A screenshot never sets the payment to Paid.
5. Reopen **Orders**, **Transactions**, or **Notifications** for real-time verification and processing updates. Notifications are persistent in-app notifications, not external push/SMS messages. Rejected payments show the reason and permit resubmission.

Both parties open the same receipt record through order details/history. **View Receipt**, **Print Receipt**, **Download PDF**, and **Share Receipt** are available after approval. Printing is optional and uses Android's print dialog. PDF download uses the system destination picker. Receipt confirmation times are shown in UTC for consistent copies.

## Persistence and access

- `store_settings/gcash`: enabled state, account details, QR, bound owner UID.
- `customer_orders/{id}`: public-to-authorized-parties order summary and separate payment/order states. Prices and totals are computed from private product data on the server.
- `customer_orders/{id}/payment_instructions/gcash`: account and QR snapshot taken at checkout. Later setting changes apply to new orders only.
- `customer_orders/{id}/payment_proofs/{submissionId}`: immutable submitted image/reference with owner review results. Only that customer and its bound active owner can read proofs/instructions. No public image URLs are created.
- `order_financials/{id}`: server-only purchase-cost snapshot. Later product price changes do not alter a GCash order's payable amount.
- `gcash_references/{SHA256(account:reference)}`: server-only reference claim, normalized across spaces/hyphens and mobile formats. Rejected references remain claimed; the same order can resubmit them.
- `receipts/{deterministicId}` and `sales/{deterministicId}`: one receipt and sale per approved order; client writes are denied. Approval retries return the existing receipt and never deduct stock again.
- `users/{customerUid}/notifications/{id}`: persisted verification and processing notifications. Read state changes use the authenticated callable.
- `operations/{uid_requestId}`: mutation retry deduplication. Uncertain network retries reuse the same request and payload.

Images reuse the application's existing base64-in-Firestore image storage. QR files are limited to 120 KB and payment screenshots to 600 KB after gallery resizing. PNG/JPEG headers and size are validated server-side. Screenshots are stored separately from broadly readable staff order summaries, and image fields are excluded from indexing.

Old simulated GCash orders have no real evidence or verified receipt. They are deliberately blocked from the old staff approval path; they must not be treated as actual paid transactions.

## Verification

```powershell
flutter analyze --no-pub
flutter test --no-pub
npm.cmd --prefix functions test
# Use Java 21+ for the Firebase emulators.
firebase.cmd emulators:exec --project demo-agritrack --only firestore,auth,functions "npm.cmd --prefix functions run test:integration"
```

The emulator suite uses a demo project only. It exercises permissions, private image access, invalid input, reference reuse, rejected-proof resubmission, stale proof rejection, concurrent approval, stock deduction, receipt immutability, frozen prices/account instructions, notifications and processing gates. Android gallery/file-picker, physical printing and sharing should also be smoke-tested on a device before release.
