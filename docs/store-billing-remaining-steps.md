# Albayan: store billing, backend tasks

Plans on sale: Quarterly, Semi-annual, Annual. No monthly plan.

## Backend

### Cart orders
1. Allow `payment_method` values `apple_iap` and `google_play_iap` in `POST /reader/cart/checkout`. Each creates a pending order. This currently returns 422.
2. Return `apple_product_id` and `google_product_id`:
   - in `summary` of `GET /reader/cart`, and in the checkout response;
   - for a one-item cart, use that item's `iap` ids;
   - for any other cart, return `null`.
3. Store orders must not add VAT or apply coupons. `total_amount` must equal the store price.
4. Implement `POST /reader/payments/apple/verify` and `POST /reader/payments/google/verify`. Each must:
   - verify the transaction with the store;
   - mark the order paid and deliver the content;
   - be idempotent;
   - not consume Google purchases on the server.
5. Revoke the content on a refund (Apple `REFUND`, Google `voidedPurchaseNotification`).

### Subscriptions
6. Set `has_trial: false` unless free trials are created in both stores.
7. Delete the test subscription row (quarterly, `platform: ios`, started 2026-11-09).
8. `purchase`:
   - **verify with the store (not done now):** a local Xcode test transaction (`environment: "Xcode"`, `transactionId: "0"`, self-signed) was accepted and activated a subscription. Verify the JWS chain to Apple Root CA, reject `environment: Xcode`, and store `provider_transaction_id`, `original_transaction_id` and `environment` (all saved as `null` now);
   - be idempotent on the original transaction id / purchase token;
   - accept Sandbox and test purchases on every server, including production;
   - always return `platform`.
9. `restore`:
   - support both `ios` and `android`;
   - for a transaction already processed, return the active subscription, not `null`.
10. `cancel-auto-renew`: refuse `ios` and `android` subscriptions.
11. Always return `platform` (`ios` / `android` / `web`) in `current` and `history`.
12. Apple webhook (`/webhooks/apple-storekit`):
    - Version 2, registered for both Production and Sandbox;
    - handle `SUBSCRIBED`, `DID_RENEW`, `DID_CHANGE_RENEWAL_STATUS`, `DID_CHANGE_RENEWAL_PREF`, `DID_FAIL_TO_RENEW`, `EXPIRED`, `REFUND` and `REVOKE`.
13. Google webhook:
    - update state from `subscriptionsv2.get`;
    - enable OIDC authentication on the Pub/Sub push subscription.
14. Confirm the Apple `.p8` key, Key ID and Issuer ID are configured on the server.

## App Store Connect
- [ ] Paid Apps Agreement is Active.
- [ ] Add a review screenshot to each of the three subscriptions.
- [ ] Delete the monthly subscription (`albayan.magazine.monthly`).
- [ ] Set subscription levels: Annual 1, Semi-annual 2, Quarterly 3.
- [ ] Create a Consumable in-app purchase for each book. Its id must equal the backend `iap.apple_product_id` and its price must equal the backend price.
- [ ] Attach the subscriptions and book products to the app version on first submission.

## Google Play Console
- [ ] Create three subscriptions (`albayan.magazine.quarterly`, `.semiannual`, `.annual`), each with an auto-renewing base plan.
- [ ] Create an in-app product for each book. Its id must equal the backend `iap.google_product_id`, and the product must be Active.
- [ ] Set up license testers and an Internal testing release.
