# تفعيل اشتراكات المتاجر (Apple App Store + Google Play) — المطلوب من الـ Backend

> الهدف: أن يشتري القارئ الاشتراك من داخل التطبيق عبر متجر جهازه (Apple على الآيفون، Google Play على الأندرويد)، فيتحقق الـ Backend من الشراء مع المتجر ويفعّل الاشتراك، ويتابع التجديد والإلغاء تلقائياً.
> التطبيق جاهز للمنصتين ويستخدم **نفس الـ endpoints**؛ الفرق فقط في قيمة `platform` وطريقة التحقق.

---

## 1. الصورة العامة

```
التطبيق ──(1) يدفع عبر المتجر (Apple StoreKit 2 / Google Play Billing)
        ──(2) POST /reader/subscriptions/purchase  { plan_id, platform, product_id, receipt_data, ... }
Backend ──(3) يتحقق مع المتجر ──(4) ينشئ/يحدّث الاشتراك ──(5) يرد بالاشتراك
المتجر  ──(6) يرسل لاحقاً إشعارات (تجديد/إلغاء/انتهاء/استرداد) إلى Webhook عندنا
```

- التطبيق **لا يعتبر الشراء ناجحاً** إلا إذا رد الـ Backend بنجاح. إذا فشل الرد، يعيد التطبيق إرسال نفس الشراء لاحقاً (عند فتح التطبيق أو عند "استعادة المشتريات").
- على الأندرويد: التطبيق يؤكّد الشراء عند Google (**Acknowledge**) فقط بعد نجاح رد الـ Backend. Google **يسترد المبلغ تلقائياً** لأي شراء لا يُؤكَّد خلال 3 أيام.
- **مصدر الحقيقة لتاريخ الانتهاء هو المتجر** (وليس حساب `duration_months` يدوياً).
- المشترك من أي متجر يجب أن يصل للمحتوى من أي منصة (الاشتراك مرتبط بحساب القارئ عندنا).

---

## 2. البيانات الثابتة

| البند | Apple | Google Play |
|---|---|---|
| معرف التطبيق | Bundle ID: `com.albayan.digitalmagazine` | Package name: `com.albayan.digitalmagazine` |
| المجموعة | Subscription Group ID: `22486451` | — |
| مفاتيح الـ Backend | ملف `.p8` + `Key ID` + `Issuer ID` (من *Users and Access → Integrations → In‑App Purchase*) | ملف JSON لـ **Service Account** (Google Cloud) لديه صلاحية على التطبيق في Play Console |
| الإشعارات | App Store Server Notifications V2 (HTTP) | Real‑time Developer Notifications عبر **Google Cloud Pub/Sub** |

| الخطة | `apple_product_id` | `google_product_id` | Base plan (Google) | المدة |
|---|---|---|---|---|
| شهري | `albayan.magazine.monthly` | `albayan.magazine.monthly` | `monthly` | 1 شهر |
| ربع سنوي | `albayan.magazine.quarterly` | `albayan.magazine.quarterly` | `quarterly` | 3 أشهر |
| نصف سنوي | `albayan.magazine.semiannual` | `albayan.magazine.semiannual` | `semiannual` | 6 أشهر |
| سنوي | `albayan.magazine.annual` | `albayan.magazine.annual` | `annual` | 1 سنة |

> معرفات Google يجب أن تطابق ما يُنشأ فعلياً في Play Console (المقترح أعلاه نفس معرفات Apple).
> كل منتج Google له **Base plan واحدة** متجددة تلقائياً، وقد يكون عليها Offer تجربة مجانية اختيارياً.

كل المفاتيح تُحفظ كمتغيرات بيئة (env)، وليس في الكود.

---

## 3. تعديلات قاعدة البيانات

### جدول الخطط `subscription_plans`
- `apple_product_id` (nullable)
- `google_product_id` (nullable)
- `platforms` تحتوي `ios` و/أو `android`.

> ⚠️ التطبيق **يُخفي على الآيفون أي خطة بلا `apple_product_id`، وعلى الأندرويد أي خطة بلا `google_product_id`** (أو غير مفعّلة في المتجر).
> `GET /public/subscriptions/plans` يجب أن يُرجع الحقلين.

### جدول اشتراكات القرّاء (أو جدول مرتبط به) — حقول عامة لكل المتاجر
| الحقل | Apple | Google Play |
|---|---|---|
| `platform` | `ios` | `android` |
| `store_product_id` | `productId` | `productId` |
| `store_original_transaction_id` | `originalTransactionId` | `purchaseToken` |
| `store_transaction_id` | `transactionId` لآخر تجديد | `latestOrderId` (مثل `GPA.1234-5678-9012-34567..2`) |
| `store_linked_id` | — | `linkedPurchaseToken` (عند تغيير الخطة) |
| `environment` | `Sandbox` / `Production` | `Sandbox` إن وُجد `testPurchase` وإلا `Production` |
| `expires_at` | `expiresDate` | `lineItems[].expiryTime` |
| `is_auto_renew` | من renewal info | `lineItems[].autoRenewingPlan.autoRenewEnabled` |
| `status` | `active` / `expired` / `cancelled` / `pending` | نفسها |
| `revoked_at` | عند الاسترداد | عند الاسترداد / `REVOKED` |

- **Unique index** على `(platform, store_original_transaction_id)`.
- يُنصح بجدول سجل `store_transactions` لحفظ كل طلب/إشعار خام (للتدقيق وحل المشاكل).

---

## 4. Endpoint الشراء: `POST /reader/subscriptions/purchase`

(موجود حالياً — المطلوب تحديث منطقه.) يتطلب مستخدماً مسجلاً (Bearer token).

### الطلب الذي يرسله التطبيق

**iOS**
```json
{
  "plan_id": "uuid-of-plan",
  "platform": "ios",
  "product_id": "albayan.magazine.monthly",
  "provider_transaction_id": "2000000812345678",
  "original_transaction_id": "2000000800000001",
  "receipt_data": "eyJhbGciOiJFUzI1NiIsIng1YyI6Wy4uLl19..."
}
```
- `receipt_data` = **JWS Signed Transaction** من StoreKit 2 (لا تستخدم `verifyReceipt` القديم فهو deprecated).

**Android**
```json
{
  "plan_id": "uuid-of-plan",
  "platform": "android",
  "product_id": "albayan.magazine.monthly",
  "provider_transaction_id": "GPA.1234-5678-9012-34567",
  "receipt_data": "kmnoelfpmhjk...AO-J1Ox..."
}
```
- `receipt_data` = **`purchaseToken`** من Google Play.
- لا يوجد `original_transaction_id` على الأندرويد؛ المعرف الدائم هو `purchaseToken` نفسه.
- `provider_transaction_id` (orderId) قد يكون فارغاً في بعض مشتريات الاختبار — لا تعتمد عليه كمفتاح.

> ملاحظة: إن لم يطابق `product_id` خطة `plan_id`، اعتمد الخطة حسب `product_id` القادم من المتجر بعد التحقق (هو الأصح).

### خطوات المعالجة — `platform = ios`
1. **تحقق من توقيع الـ JWS** (سلسلة شهادات x5c حتى Apple Root CA G3) — لا تكتفِ بفك الـ base64.
   مكتبة Apple الرسمية **App Store Server Library** (Node / Python / Java / Swift)، أو لـ PHP مكتبة مجتمعية مثل `readdle/app-store-server-api`.
2. تحقق أن `bundleId == com.albayan.digitalmagazine`، و`productId` معروف، و`expiresDate` في المستقبل، و`revocationDate` غير موجود.
3. **(موصى به)** استدعِ App Store Server API → `Get All Subscription Statuses` بالـ `originalTransactionId` للحالة الأحدث.
4. خزّن `environment` من الـ JWS.

### خطوات المعالجة — `platform = android`
1. استدعِ **Google Play Developer API** بالـ Service Account:
   ```
   GET https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.albayan.digitalmagazine/purchases/subscriptionsv2/tokens/{purchaseToken}
   ```
   مكتبات: `google/apiclient` (PHP)، `googleapis` (Node)، `google-api-python-client` (Python).
2. من الرد (`SubscriptionPurchaseV2`) تحقق أن:
   - `lineItems[].productId` يطابق `google_product_id` لخطة معروفة.
   - `subscriptionState` واحد من: `SUBSCRIPTION_STATE_ACTIVE` أو `SUBSCRIPTION_STATE_IN_GRACE_PERIOD`
     (أو `SUBSCRIPTION_STATE_CANCELED` مع `expiryTime` في المستقبل — ألغى التجديد لكنه ما زال مدفوعاً).
   - `SUBSCRIPTION_STATE_PENDING` → أرجع اشتراكاً بحالة `pending` (دفع نقدي/بنكي لم يكتمل) — سيصل إشعار عند اكتماله.
   - `externalAccountIdentifiers.obfuscatedExternalAccountId` (إن وُجد) = معرف المستخدم الحالي عندنا.
3. `expires_at` = `lineItems[].expiryTime`، `is_auto_renew` = `lineItems[].autoRenewingPlan.autoRenewEnabled`.
4. إن وُجد `testPurchase` → `environment = Sandbox`.
5. إن وُجد `linkedPurchaseToken` → هذا **تغيير خطة** (ترقية/تخفيض): علِّم الاشتراك صاحب التوكن القديم كمُستبدل (لا يمنح وصولاً) وأنشئ/حدّث الجديد.
6. **(احتياطي، موصى به)** إن كان `acknowledgementState = ACKNOWLEDGEMENT_STATE_PENDING`، أكّد الشراء من الـ Backend أيضاً:
   ```
   POST .../purchases/subscriptions/{productId}/tokens/{purchaseToken}:acknowledge
   ```
   (التطبيق يؤكد بنفسه بعد ردكم؛ تأكيد الـ Backend يحمي من فقدان الشراء إن أُغلق التطبيق. تجاهل خطأ "already acknowledged".)

### بعد التحقق (المنصتين)
- ابحث بـ `(platform, store_original_transaction_id)`:
  - غير موجود → أنشئ اشتراكاً للمستخدم الحالي.
  - موجود لنفس المستخدم → حدّثه وأرجعه (**Idempotent** — نفس الطلب قد يصل أكثر من مرة، خصوصاً مع "استعادة المشتريات").
  - موجود لمستخدم آخر → نفس حساب المتجر يحاول التفعيل على حساب آخر. السياسة الموصى بها: الرفض برسالة واضحة (أو نقل الاشتراك حسب قرار الإدارة).
- أرجع الاشتراك بنفس شكل `GET /reader/subscriptions/current`.

### شكل الرد (الحقول التي يقرأها التطبيق)
```json
{
  "data": {
    "id": "...", "plan_id": "...", "plan_name": {"ar": "...", "en": "..."},
    "duration": "monthly", "duration_months": 1,
    "platform": "android", "status": "active", "is_auto_renew": true,
    "start_date": "2026-11-22T10:00:00Z", "end_date": "2026-12-22T10:00:00Z",
    "renewal_date": "2026-12-22T10:00:00Z", "remaining_days": 30,
    "covered_issue_count": 1, "has_archive_access": true,
    "price": 19.99, "currency": "SAR"
  }
}
```
- `platform` في الرد مهم: التطبيق يُظهر زر "إدارة الاشتراك" فقط إذا كان `platform` يطابق منصة الجهاز.
- عند الخطأ: status 4xx مع `message` واضح (يُعرض للمستخدم كما هو).
- إذا رد الـ Backend بخطأ **لن يُنهي/يؤكد التطبيق الشراء** وسيعيد إرساله لاحقاً — الأخطاء المؤقتة (5xx) مقبولة لكن يجب ألا تكون دائمة لشراء صحيح (على الأندرويد يُسترد المبلغ بعد 3 أيام).

---

## 5. إشعارات Apple: `POST /webhooks/apple/subscriptions` (جديد)

- **بدون Auth** (Apple هو من يستدعيه)، لكن **تحقق من توقيع `signedPayload`** بنفس المكتبة.
- الرابط يُضاف في App Store Connect → App Information → **App Store Server Notifications** (Version 2): رابط Production ورابط Sandbox (يمكن أن يكون نفس الرابط).
- أرجع `200` بسرعة بعد الحفظ؛ Apple يعيد المحاولة إن لم يستلم 200.
- اربط الإشعار بالاشتراك عن طريق `originalTransactionId` (و`appAccountToken` إن وُجد = معرف المستخدم عندنا إذا كان UUID).
- تجاهل الإشعارات المكررة (`notificationUUID`).

| `notificationType` | الإجراء |
|---|---|
| `SUBSCRIBED` | تفعيل (غالباً وصل مسبقاً من endpoint الشراء) |
| `DID_RENEW` | تمديد `expires_at`، الحالة `active` |
| `DID_CHANGE_RENEWAL_STATUS` | تحديث `is_auto_renew` (ألغى التجديد — يبقى فعّالاً حتى `expires_at`) |
| `DID_CHANGE_RENEWAL_PREF` | غيّر الخطة — تُطبّق عند التجديد القادم |
| `DID_FAIL_TO_RENEW` | فشل الدفع — إن وُجد `GRACE_PERIOD` أبقِ الوصول حتى `gracePeriodExpiresDate` |
| `EXPIRED` | الحالة `expired` |
| `REFUND` / `REVOKE` | سحب الوصول فوراً، `revoked_at` |
| `TEST` | للتجربة — سجّله وأرجع 200 |

> يمكن طلب إشعار `TEST` من App Store Server API (`Request a Test Notification`).

---

## 6. إشعارات Google Play: `POST /webhooks/google/subscriptions` (جديد)

### الإعداد
1. في Google Cloud: أنشئ **Pub/Sub Topic** وامنح `google-play-developer-notifications@system.gserviceaccount.com` صلاحية **Pub/Sub Publisher** عليه.
2. أنشئ **Push subscription** على الـ Topic تشير إلى رابط الـ Webhook، ويُفضّل تفعيل **Authentication (OIDC token)** للتحقق أن الطلب من Google.
3. ضع اسم الـ Topic في Play Console → Monetize → **Monetization setup** → Real‑time developer notifications، واضغط "Send test notification".

### المعالجة
- الطلب يحتوي `message.data` (base64) وبعد فكه:
  ```json
  {
    "version": "1.0",
    "packageName": "com.albayan.digitalmagazine",
    "eventTimeMillis": "1732270000000",
    "subscriptionNotification": { "version": "1.0", "notificationType": 2, "purchaseToken": "..." }
  }
  ```
  وقد يأتي بدلاً منه `voidedPurchaseNotification` (استرداد) أو `testNotification`.
- **لا تعتمد على الإشعار وحده**: عند أي `subscriptionNotification` استدعِ `subscriptionsv2.get` بالـ `purchaseToken` وحدّث الاشتراك من الرد (نفس منطق القسم 4).
- اربط بالاشتراك عن طريق `purchaseToken` (وإن كان جديداً وفيه `linkedPurchaseToken` → تغيير خطة). `obfuscatedExternalAccountId` = معرف المستخدم عندنا.
- أرجع `200` بعد الحفظ (وإلا يعيد Pub/Sub الإرسال). تجاهل المكرر حسب `message.messageId`.

| `notificationType` | الاسم | الإجراء |
|---|---|---|
| 4 | `SUBSCRIPTION_PURCHASED` | تفعيل (غالباً وصل من endpoint الشراء) — تأكد من الـ Acknowledge |
| 2 | `SUBSCRIPTION_RENEWED` | تمديد `expires_at` |
| 1 | `SUBSCRIPTION_RECOVERED` | عاد من الإيقاف/فشل الدفع — `active` |
| 7 | `SUBSCRIPTION_RESTARTED` | أعاد تفعيل التجديد قبل الانتهاء — `is_auto_renew = true` |
| 3 | `SUBSCRIPTION_CANCELED` | `is_auto_renew = false` — **يبقى فعّالاً حتى `expiryTime`** |
| 6 | `SUBSCRIPTION_IN_GRACE_PERIOD` | فشل الدفع — أبقِ الوصول خلال فترة السماح |
| 5 | `SUBSCRIPTION_ON_HOLD` | أوقف الوصول (فشل الدفع بعد فترة السماح) |
| 10 / 11 | `SUBSCRIPTION_PAUSED` / `PAUSE_SCHEDULE_CHANGED` | أوقف الوصول أثناء الإيقاف المؤقت |
| 9 | `SUBSCRIPTION_DEFERRED` | تحديث `expires_at` |
| 13 | `SUBSCRIPTION_EXPIRED` | `expired` |
| 12 | `SUBSCRIPTION_REVOKED` | سحب الوصول فوراً، `revoked_at` |
| 20 | `SUBSCRIPTION_PENDING_PURCHASE_CANCELED` | إلغاء اشتراك `pending` |
| — | `voidedPurchaseNotification` | استرداد — سحب الوصول، `revoked_at` |

### تحويل `subscriptionState` إلى حالة الاشتراك عندنا
| `subscriptionState` | `status` | وصول للمحتوى؟ |
|---|---|---|
| `SUBSCRIPTION_STATE_ACTIVE` | `active` | نعم |
| `SUBSCRIPTION_STATE_IN_GRACE_PERIOD` | `active` | نعم |
| `SUBSCRIPTION_STATE_CANCELED` | `active` حتى `expiryTime` ثم `expired` (مع `is_auto_renew = false`) | نعم حتى الانتهاء |
| `SUBSCRIPTION_STATE_ON_HOLD` / `PAUSED` | `pending` | لا |
| `SUBSCRIPTION_STATE_PENDING` | `pending` | لا |
| `SUBSCRIPTION_STATE_EXPIRED` | `expired` | لا |
| `SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED` | `cancelled` | لا |

> ملاحظة: `cancelled` في التطبيق تعني اشتراكاً **منتهياً بسبب الإلغاء**. أما من ألغى التجديد وما زال ضمن المدة المدفوعة فهو `active` مع `is_auto_renew = false` (نفس السلوك في Apple).

---

## 7. `GET /reader/subscriptions/current` و `/history`

- `current`: الاشتراك الذي يمنح وصولاً الآن (`expires_at > now`، `revoked_at` فارغ، وليس مُستبدلاً/موقوفاً) — بغض النظر عن المنصة.
- احسب `status` من `expires_at` لحظة الطلب، ولا تعتمد على cron وحده.
- حقل `have_subscription` في بيانات المستخدم يجب أن يتبع نفس المنطق.

---

## 8. بيئة الاختبار مقابل الإنتاج (نقطة تُسبب الرفض كثيراً)

**Apple**
- أثناء التطوير و TestFlight و**أثناء مراجعة Apple** تكون المعاملات **Sandbox** حتى على سيرفر الإنتاج.
- سيرفر الإنتاج **يجب أن يقبل معاملات Sandbox** (يحدد البيئة من حقل `environment` في الـ JWS ويستخدم الـ API المناسب)، وإلا يفشل الشراء عند المراجع ويُرفض التطبيق.
- التجديد في Sandbox: شهر = 5 دقائق، 3 أشهر = 15 دقيقة، 6 أشهر = 30 دقيقة، سنة = ساعة.

**Google**
- مشتريات **License testers** (حتى من نسخة المتجر الحقيقية) تُرجع حقل `testPurchase` ولا يُدفع عليها مال — اقبلها وعلّمها `Sandbox`.
- نفس الـ API ونفس الـ Service Account للاختبار والإنتاج (لا يوجد رابط منفصل).
- التجديد في الاختبار: شهر = 5 دقائق، 3 أشهر = 10 دقائق، 6 أشهر = 15 دقيقة، سنة = 30 دقيقة (ويتجدد حتى 6 مرات).
- بعد دعوة الـ Service Account في Play Console قد تحتاج الصلاحيات **حتى 24 ساعة** لتعمل (خطأ 401/403 في البداية طبيعي).

استبعد اشتراكات `Sandbox` من التقارير المالية.

---

## 9. هيكلة الكود المقترحة

لكل متجر "محقق" منفصل خلف واجهة واحدة:

```
interface StoreVerifier {
    verifyPurchase(user, plan, request) -> StoreSubscriptionInfo
        // productId, originalId, transactionId, linkedId, expiresAt, autoRenew, state, environment
    handleNotification(rawRequest) -> void
}
AppleStoreVerifier       // platform = ios
GooglePlayVerifier       // platform = android
```

- `POST /reader/subscriptions/purchase` يختار المحقق حسب `platform`.
- كل محقق يُرجع `StoreSubscriptionInfo` موحّد، ثم **منطق واحد مشترك** ينشئ/يحدّث الاشتراك ويحسب الحالة.
- الـ Webhooks تستدعي نفس المنطق المشترك بعد جلب الحالة من المتجر.

---

## 10. قائمة التحقق قبل التسليم

**مشترك**
- [ ] `apple_product_id` و `google_product_id` و `platforms` مضافة للخطط الأربع، وتظهر في `/public/subscriptions/plans`.
- [ ] `/reader/subscriptions/purchase` يقبل الحقل `product_id` الجديد.
- [ ] الـ endpoint Idempotent بحسب `(platform, store_original_transaction_id)`.
- [ ] `current` يعيد الاشتراك الصحيح بعد التجديد في بيئة الاختبار، ويتضمن `platform`.
- [ ] "استعادة المشتريات" على جهاز آخر بنفس حساب المتجر لا تُنشئ اشتراكاً مكرراً.

**Apple**
- [ ] مفاتيح `.p8` / Key ID / Issuer ID محفوظة في env.
- [ ] التحقق من توقيع JWS ومطابقة bundleId و productId.
- [ ] سيرفر الإنتاج يقبل معاملات Sandbox.
- [ ] Webhook V2 مسجّل في App Store Connect (Production + Sandbox) واستُلم إشعار `TEST`.
- [ ] `DID_RENEW` يمدد، و `EXPIRED` / `REFUND` يوقفان الوصول.

**Google Play**
- [ ] Service Account JSON في env، ومدعو في Play Console بصلاحيتي *View financial data* و *Manage orders and subscriptions*.
- [ ] Google Play Android Developer API مفعّل في مشروع Google Cloud.
- [ ] التحقق عبر `subscriptionsv2.get` ومطابقة `productId` و `subscriptionState` و `expiryTime`.
- [ ] Acknowledge احتياطي من الـ Backend للمشتريات غير المؤكدة.
- [ ] تغيير الخطة (`linkedPurchaseToken`) يُلغي الاشتراك القديم ولا يمنح وصولاً مزدوجاً.
- [ ] Pub/Sub Topic + Push subscription يعملان، واستُلم "Send test notification" من Play Console.
- [ ] `RENEWED` يمدد، و `CANCELED` يُبقي الوصول حتى الانتهاء، و `EXPIRED` / `REVOKED` / الاسترداد توقف الوصول.

---

### مراجع
- App Store Server Library: https://github.com/apple/app-store-server-library-node (ونسخ Python / Java / Swift)
- App Store Server Notifications V2: https://developer.apple.com/documentation/appstoreservernotifications
- App Store Server API: https://developer.apple.com/documentation/appstoreserverapi
- Google Play — دورة حياة الاشتراك: https://developer.android.com/google/play/billing/lifecycle/subscriptions
- Google Play — التحقق من الشراء على السيرفر: https://developer.android.com/google/play/billing/security
- `purchases.subscriptionsv2`: https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.subscriptionsv2
- Real‑time developer notifications: https://developer.android.com/google/play/billing/rtdn-reference
