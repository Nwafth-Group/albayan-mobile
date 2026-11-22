# تفعيل اشتراكات الآيفون (Apple In‑App Purchase) — المطلوب من الـ Backend

> الهدف: أن يشتري القارئ الاشتراك من داخل تطبيق الآيفون عبر Apple، فيتحقق الـ Backend من الشراء ويفعّل الاشتراك، ويتابع التجديد والإلغاء تلقائياً.
> التصميم المطلوب يجب أن يكون **عاماً لأكثر من متجر**، لأن Google Play سيُضاف لاحقاً بنفس الـ endpoints.

---

## 1. الصورة العامة

```
التطبيق ──(1) يدفع عبر Apple (StoreKit 2)
        ──(2) POST /reader/subscriptions/purchase  { plan_id, platform: "ios", receipt_data: <JWS>, ... }
Backend ──(3) يتحقق من توقيع JWS ──(4) ينشئ/يحدّث الاشتراك ──(5) يرد بالاشتراك
Apple   ──(6) يرسل لاحقاً إشعارات (تجديد/إلغاء/انتهاء/استرداد) إلى Webhook عندنا
```

- التطبيق **لا يعتبر الشراء ناجحاً** إلا إذا رد الـ Backend بنجاح. إذا فشل الرد، يعيد التطبيق إرسال نفس المعاملة لاحقاً (عند فتح التطبيق أو عند "استعادة المشتريات").
- **مصدر الحقيقة لتاريخ الانتهاء هو Apple** (من الـ JWS والإشعارات)، وليس حساب `duration_months` يدوياً.

---

## 2. البيانات الثابتة

| البند | القيمة |
|---|---|
| Bundle ID | `com.albayan.digitalmagazine` |
| Subscription Group ID | `22486451` |
| App Apple ID | من App Store Connect → App Information (رقم) |

| الخطة | `apple_product_id` | المدة |
|---|---|---|
| شهري | `albayan.magazine.monthly` | 1 شهر |
| ربع سنوي | `albayan.magazine.quarterly` | 3 أشهر |
| نصف سنوي | `albayan.magazine.semiannual` | 6 أشهر |
| سنوي | `albayan.magazine.annual` | 1 سنة |

**مفاتيح يجب أن يستلمها الـ Backend** (يُنشئها صاحب حساب Apple من *Users and Access → Integrations → In‑App Purchase*):
- ملف المفتاح `.p8`
- `Key ID`
- `Issuer ID`

تُحفظ كمتغيرات بيئة (env)، وليس في الكود.

---

## 3. تعديلات قاعدة البيانات

### جدول الخطط `subscription_plans`
- `apple_product_id` (nullable) — من الجدول أعلاه.
- `google_product_id` (nullable) — يُعبّأ لاحقاً لجوجل.
- `platforms` يجب أن تحتوي `ios` للخطط المعروضة على الآيفون.

> ⚠️ التطبيق على iOS **يُخفي أي خطة ليس لها `apple_product_id`** أو غير موجودة في App Store.
> `GET /public/subscriptions/plans` يجب أن يُرجع الحقلين `apple_product_id` و `google_product_id`.

### جدول اشتراكات القرّاء (أو جدول مرتبط به) — حقول عامة لكل المتاجر
| الحقل | الوصف |
|---|---|
| `platform` | `ios` / `android` / `web` |
| `store_product_id` | معرف المنتج في المتجر |
| `store_original_transaction_id` | Apple: `originalTransactionId` — جوجل لاحقاً: `purchaseToken` الأول (أو `linkedPurchaseToken`) |
| `store_transaction_id` | Apple: `transactionId` لآخر تجديد — جوجل: `orderId` |
| `environment` | `Sandbox` / `Production` |
| `expires_at` | تاريخ الانتهاء من المتجر |
| `is_auto_renew` | هل التجديد التلقائي مفعّل |
| `status` | `active` / `expired` / `cancelled` / `pending` |
| `revoked_at` | عند الاسترداد (Refund) |

- **Unique index** على `(platform, store_original_transaction_id)`.
- يُنصح بجدول سجل `store_transactions` لحفظ كل JWS/إشعار خام (للتدقيق وحل المشاكل).

---

## 4. Endpoint الشراء: `POST /reader/subscriptions/purchase`

(موجود حالياً — المطلوب تحديث منطقه.) يتطلب مستخدماً مسجلاً (Bearer token).

### الطلب الذي يرسله التطبيق
```json
{
  "plan_id": "uuid-of-plan",
  "platform": "ios",
  "provider_transaction_id": "2000000812345678",
  "original_transaction_id": "2000000800000001",
  "receipt_data": "eyJhbGciOiJFUzI1NiIsIng1YyI6Wy4uLl19..."
}
```
- `receipt_data` = **JWS Signed Transaction** من StoreKit 2 (ليس الإيصال القديم base64 — لا تستخدم `verifyReceipt` فهو deprecated).

### خطوات المعالجة عند `platform = ios`
1. **تحقق من توقيع الـ JWS** (سلسلة شهادات x5c حتى Apple Root CA G3) — لا تكتفِ بفك الـ base64.
   استخدم مكتبة Apple الرسمية **App Store Server Library** (متوفرة لـ Node / Python / Java / Swift)،
   أو لـ PHP مكتبة مجتمعية مثل `readdle/app-store-server-api`.
2. تحقق أن:
   - `bundleId == com.albayan.digitalmagazine`
   - `productId` يطابق `apple_product_id` للخطة `plan_id` (إن لم يطابق، اعتمد الخطة حسب `productId` — هو الأصح).
   - `expiresDate` في المستقبل، و `revocationDate` غير موجود.
3. **(موصى به)** استدعِ App Store Server API → `Get All Subscription Statuses` بالـ `originalTransactionId` للحصول على الحالة الأحدث (مهم عند الاستعادة).
4. ابحث بـ `(ios, originalTransactionId)`:
   - غير موجود → أنشئ اشتراكاً للمستخدم الحالي.
   - موجود لنفس المستخدم → حدّثه وأرجعه (**Idempotent** — نفس الطلب قد يصل أكثر من مرة).
   - موجود لمستخدم آخر → نفس Apple ID يحاول التفعيل على حساب آخر. اتخذوا سياسة: الرفض برسالة واضحة (موصى به) أو نقل الاشتراك.
5. خزّن `environment` من الـ JWS.
6. أرجع الاشتراك بنفس شكل `GET /reader/subscriptions/current`.

### شكل الرد (الحقول التي يقرأها التطبيق)
```json
{
  "data": {
    "id": "...", "plan_id": "...", "plan_name": {"ar": "...", "en": "..."},
    "duration": "monthly", "duration_months": 1,
    "platform": "ios", "status": "active", "is_auto_renew": true,
    "start_date": "2026-11-22T10:00:00Z", "end_date": "2026-12-22T10:00:00Z",
    "renewal_date": "2026-12-22T10:00:00Z", "remaining_days": 30,
    "covered_issue_count": 1, "has_archive_access": true,
    "price": 19.99, "currency": "SAR"
  }
}
```
- عند الخطأ: status 4xx مع `message` واضح (يُعرض للمستخدم كما هو).
- مهم: إذا رد الـ Backend بخطأ، **لن يُنهي التطبيق المعاملة** وسيعيد إرسالها لاحقاً — لذلك أخطاء مؤقتة (5xx) مقبولة لكن يجب ألا تكون دائمة لمعاملة صحيحة.

---

## 5. Webhook إشعارات Apple: `POST /webhooks/apple/subscriptions` (جديد)

- **بدون Auth** (Apple هو من يستدعيه)، لكن **تحقق من توقيع `signedPayload`** بنفس المكتبة.
- الرابط يُضاف في App Store Connect → App Information → **App Store Server Notifications** (Version 2):
  رابط للـ Production ورابط للـ Sandbox (يمكن أن يكون نفس الرابط).
- أرجع `200` بسرعة بعد الحفظ؛ Apple يعيد المحاولة إن لم يستلم 200.
- اربط الإشعار بالاشتراك عن طريق `originalTransactionId` (و `appAccountToken` إن وُجد = معرف المستخدم عندنا، يرسله التطبيق إن كان UUID).
- تجاهل الإشعارات المكررة (`notificationUUID`).

| `notificationType` | الإجراء |
|---|---|
| `SUBSCRIBED` | تفعيل (غالباً وصل مسبقاً من endpoint الشراء) |
| `DID_RENEW` | تمديد `expires_at`، الحالة `active` |
| `DID_CHANGE_RENEWAL_STATUS` | تحديث `is_auto_renew` (المستخدم ألغى التجديد — يبقى فعّالاً حتى `expires_at`) |
| `DID_CHANGE_RENEWAL_PREF` | المستخدم غيّر الخطة (ترقية/تخفيض) — تُطبّق عند التجديد القادم |
| `DID_FAIL_TO_RENEW` | فشل الدفع — إن وُجد `GRACE_PERIOD` أبقِ الوصول حتى `gracePeriodExpiresDate` |
| `EXPIRED` | الحالة `expired` |
| `REFUND` / `REVOKE` | سحب الوصول فوراً، `revoked_at` |
| `TEST` | للتجربة فقط — سجّله وأرجع 200 |

> يمكن طلب إشعار `TEST` من App Store Server API (`Request a Test Notification`) للتأكد أن الـ Webhook يعمل.

---

## 6. `GET /reader/subscriptions/current` و `/history`

- `current`: الاشتراك الفعّال حيث `expires_at > now` و `revoked_at` فارغ (بغض النظر عن المنصة — المشترك من الآيفون يجب أن يصل للمحتوى من أي مكان).
- لا يُعتمد على cron لحساب الانتهاء فقط؛ احسب `status` من `expires_at` لحظة الطلب.
- حقل `have_subscription` في بيانات المستخدم يجب أن يتبع نفس المنطق.

---

## 7. Sandbox مقابل Production (نقطة تُسبب رفض التطبيق كثيراً)

- أثناء التطوير و TestFlight و**أثناء مراجعة Apple** تكون المعاملات **Sandbox**، حتى على سيرفر الإنتاج.
- لذلك سيرفر الإنتاج **يجب أن يقبل معاملات Sandbox** (يحدد البيئة من حقل `environment` في الـ JWS ويستخدم الـ API المناسب).
  إن رُفضت، سيفشل الشراء عند المراجع ويُرفض التطبيق.
- يُفضّل تمييزها في قاعدة البيانات (`environment`) لاستبعادها من التقارير المالية.
- في Sandbox الاشتراكات تتجدد بسرعة: شهر = 5 دقائق، 3 أشهر = 15 دقيقة، 6 أشهر = 30 دقيقة، سنة = ساعة.

---

## 8. التجهيز لـ Google Play لاحقاً

صمّم الكود بحيث يكون لكل متجر "محقق" منفصل خلف واجهة واحدة:

```
interface StoreVerifier {
    verifyPurchase(user, plan, payload) -> StoreSubscriptionInfo   // productId, originalId, transactionId, expiresAt, autoRenew, environment
    handleNotification(rawRequest)      -> void
}
AppleStoreVerifier   (الآن)
GooglePlayVerifier   (لاحقاً)
```

ونفس الـ endpoint `POST /reader/subscriptions/purchase` يختار المحقق حسب `platform`.

ما سيختلف مع جوجل (للعلم فقط، لا يُنفّذ الآن):
| | Apple | Google Play |
|---|---|---|
| `receipt_data` | JWS Signed Transaction | `purchaseToken` |
| التحقق | توقيع JWS + App Store Server API | Google Play Developer API → `purchases.subscriptionsv2.get` (Service Account) |
| الإشعارات | Webhook HTTP مباشر | Real‑time Developer Notifications عبر Google Cloud Pub/Sub |
| المعرف الدائم | `originalTransactionId` | `purchaseToken` (+ `linkedPurchaseToken` عند الترقية) |
| خطوة إضافية | — | يجب **Acknowledge** الشراء خلال 3 أيام وإلا يُسترد تلقائياً |
| Product ID | `apple_product_id` | `google_product_id` (+ base plan id) |

---

## 9. قائمة التحقق قبل التسليم

- [ ] `apple_product_id` و `platforms: ["ios", ...]` مضافة للخطط الأربع، وتظهر في `/public/subscriptions/plans`.
- [ ] مفاتيح `.p8` / Key ID / Issuer ID محفوظة في env.
- [ ] `/reader/subscriptions/purchase` يتحقق من توقيع JWS ويطابق bundleId و productId.
- [ ] الـ endpoint Idempotent بحسب `originalTransactionId`.
- [ ] سيرفر الإنتاج يقبل معاملات Sandbox.
- [ ] Webhook الإشعارات V2 يعمل ومسجّل في App Store Connect (Production + Sandbox)، واستُلم إشعار `TEST`.
- [ ] `DID_RENEW` يمدد الاشتراك، و `EXPIRED` / `REFUND` يوقفان الوصول.
- [ ] `current` يعيد الاشتراك الصحيح بعد التجديد في Sandbox (انتظر 5 دقائق لخطة شهرية).
- [ ] تجربة "استعادة المشتريات" على جهاز آخر بنفس حساب Apple لا تُنشئ اشتراكاً مكرراً.

### مراجع
- App Store Server Library: https://github.com/apple/app-store-server-library-node (وتوجد نسخ Python / Java / Swift)
- App Store Server Notifications V2: https://developer.apple.com/documentation/appstoreservernotifications
- App Store Server API: https://developer.apple.com/documentation/appstoreserverapi
- Google Play subscriptions (لاحقاً): https://developer.android.com/google/play/billing/lifecycle/subscriptions
