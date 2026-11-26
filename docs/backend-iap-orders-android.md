# تفعيل شراء الكتب والمحتوى على أندرويد (Google Play Billing) — المطلوب من الـ Backend

> هذا المستند **مكمّل** لـ `backend-iap-orders-ios.md`: نفس فكرة «شرائح الأسعار» ونفس دورة حياة الطلب.
> هنا فقط ما يختلف في Google Play.
> سياسة Google Play (Payments policy) تفرض الدفع عبر Play Billing للمحتوى الرقمي داخل التطبيق، مثل الكتب والمقالات والأعداد.
> الـ Service Account و Pub/Sub موجودان مسبقاً من الاشتراكات (راجع `backend-subscriptions.md`).

---

## 1. الصورة العامة

```
التطبيق ──(1) POST /reader/cart/checkout { payment_method: "google_play_iap" }
Backend ──(2) ينشئ طلباً Pending ويحدد الشريحة ← { order..., google_product_id }
التطبيق ──(3) يدفع الشريحة عبر Google Play، و obfuscatedAccountId = order_id
        ──(4) POST /reader/payments/google/verify { order_id, product_id, receipt_data: <purchaseToken>, ... }
Backend ──(5) يتحقق عبر Play Developer API ──(6) يعتبر الطلب مدفوعاً ويسلّم المحتوى ──(7) Consume ──(8) يرد بالطلب
Google  ──(9) RTDN عبر Pub/Sub: شراء مكتمل (للدفع المعلّق) / استرداد
```

**الفروق عن Apple:**

| | Apple | Google Play |
|---|---|---|
| `payment_method` | `apple_iap` | `google_play_iap` |
| حقل الشريحة | `apple_product_id` | `google_product_id` |
| Endpoint التحقق | `/reader/payments/apple/verify` | `/reader/payments/google/verify` |
| `receipt_data` | JWS موقّع | `purchaseToken` |
| التحقق | توقيع JWS | استدعاء `purchases.products.get` |
| ربط الطلب | `appAccountToken` | `obfuscatedExternalAccountId` (= `order_id`) |
| خطوة إضافية | — | **Consume** بعد التسليم، وإلا يسترد Google المبلغ تلقائياً بعد 3 أيام، ولا يستطيع القارئ شراء نفس الشريحة مرة أخرى |
| الأسعار | Price Points محددة مسبقاً | **أي سعر تريده** (يمكن مطابقة الشرائح بالضبط) |
| الدفع المعلّق | Ask to Buy (نادر) | **شائع**: دفع نقدي أو تحويل بنكي يكتمل بعد ساعات أو أيام |

---

## 2. الشرائح

- استخدم **نفس المعرفات** في المتجرين قدر الإمكان، مثل `albayan.order.sar_10`. Google يقبل الأحرف الصغيرة والأرقام و `_` و `.`.
- يجب أن يبدأ المعرف بـ **`albayan.order.`**، لأن التطبيق يميّز بها منتجات الطلبات عن الاشتراكات.
- في Google يمكن تحديد السعر بالضبط (مثلاً 10.00 ريال)، لذلك أدخل نفس الأسعار المختارة في Apple لتتطابق القائمتان.
- عمّم جدول الشرائح ليصبح للمنصتين:

| `platform` | `product_id` | `price` | `is_active` |
|---|---|---|---|
| `ios` | `albayan.order.sar_10` | 10.00 | ✓ |
| `android` | `albayan.order.sar_10` | 10.00 | ✓ |

  مع Unique على `(platform, product_id)`. قاعدة الاختيار نفسها: **أصغر شريحة ≥ الإجمالي**.

---

## 3. `GET /reader/cart`

أضف `google_product_id` إلى `summary`، بجانب `apple_product_id`، ليعرض التطبيق سعر Google Play المحلي على زر الدفع.
```json
"summary": { "...": "...", "apple_product_id": "albayan.order.sar_55", "google_product_id": "albayan.order.sar_55" }
```

---

## 4. `POST /reader/cart/checkout` مع `payment_method: "google_play_iap"`

- أضف `google_play_iap` إلى القيم المسموحة. يرسلها التطبيق **دائماً على أندرويد**.
- نفس سلوك `apple_iap` حرفياً: طلب `Pending` ← بدون تسليم، وبدون تفريغ السلة، وبدون كود هدية أو استهلاك كوبون، مع إعادة استخدام الطلب المعلّق لنفس السلة. الإجمالي 0 ← `Paid` مباشرة.
- أرجع `google_product_id` في رد الطلب.
- **`id` الطلب يجب ألا يزيد عن 64 حرفاً** (UUID مناسب)، لأنه يوضع في `obfuscatedAccountId`.

---

## 5. Endpoint جديد: `POST /reader/payments/google/verify`

يتطلب مستخدماً مسجلاً (Bearer token).

### الطلب
```json
{
  "order_id": "9b1f0c3e-7a51-4d1a-9a0e-2f9c1c7d4e11",
  "platform": "android",
  "product_id": "albayan.order.sar_55",
  "provider_transaction_id": "GPA.3312-4567-8901-23456",
  "receipt_data": "<purchaseToken>"
}
```
- `provider_transaction_id` (Play order id) قد يكون فارغاً في بعض الحالات، فلا تعتمد عليه كمعرّف. **المعرّف الأساسي هو `purchaseToken`.**
- `order_id` قد يصل `null` في حالات نادرة؛ اعتمد على `obfuscatedExternalAccountId` من رد Google.

### خطوات المعالجة
1. استدعِ Play Developer API بالـ Service Account:
   ```
   GET https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.albayan.digitalmagazine/purchases/products/{productId}/tokens/{purchaseToken}
   ```
2. من الرد (`ProductPurchase`) تحقق من:
   - `purchaseState == 0` (Purchased). `2` = Pending (دفع لم يكتمل) ← أرجع 4xx برسالة «بانتظار اكتمال الدفع»، وسيصل RTDN عند اكتماله. `1` = Canceled ← ارفض.
   - أن `productId` يبدأ بـ `albayan.order.` ويطابق `google_product_id` المحفوظ في الطلب.
   - `quantity == 1`.
3. **حدّد الطلب**: `obfuscatedExternalAccountId` ← ثم `order_id` ← ثم آخر طلب `google_play_iap` Pending للمستخدم بنفس `productId`. يجب أن يكون الطلب **لنفس المستخدم الحالي**.
4. **Idempotent:** Unique على `(platform, store_transaction_id = purchaseToken)`.
   - التوكن سبق استخدامه لنفس الطلب ← أرجع الطلب (200).
   - التوكن سبق استخدامه لطلب آخر ← ارفض.
5. اعتبر الطلب مدفوعاً، ونفّذ نفس منطق التسليم الموجود في Apple (المكتبة، الهدية، الكوبون، الفاتورة، تفريغ السلة).
   خزّن `payment_reference = orderId` (GPA…)، و `regionCode`، و `environment = Sandbox` إن كان `purchaseType == 0` (مشتري اختبار).
6. **Consume من الـ Backend (موصى به بقوة)** بعد التسليم:
   ```
   POST https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.albayan.digitalmagazine/purchases/products/{productId}/tokens/{purchaseToken}:consume
   ```
   التطبيق يعمل Consume بنفسه بعد ردكم، لكن تنفيذه من الـ Backend يضمن ألا يسترد Google المبلغ تلقائياً بعد 3 أيام إن لم يُفتح التطبيق مرة أخرى. تجاهل الخطأ إن كان الشراء مستهلكاً مسبقاً.
7. أرجع الطلب بنفس شكل رد `checkout`.

> نفس قاعدة Apple: **طلب Pending قديم أو ملغى وصله شراء صحيح ← سلّمه ولا ترفض.**

---

## 6. RTDN (نفس Pub/Sub Topic ونفس Webhook الاشتراكات)

في Play Console ← Monetization setup ← Real-time developer notifications، يجب أن يشمل **نوع الإشعارات** المنتجات لمرة واحدة (One-time products) وعمليات الاسترداد (Voided purchases)، وليس الاشتراكات فقط.

الإشعارات الجديدة التي تصل إلى `POST /webhooks/google/subscriptions`:

### `oneTimeProductNotification`
```json
{ "oneTimeProductNotification": { "version": "1.0", "notificationType": 1, "purchaseToken": "...", "sku": "albayan.order.sar_55" } }
```
| `notificationType` | الإجراء |
|---|---|
| `1` ONE_TIME_PRODUCT_PURCHASED | استدعِ `products.get`. إن كان `purchaseState == 0` والطلب (من `obfuscatedExternalAccountId`) ما زال Pending ← **سلّمه ثم Consume من الـ Backend**. هذا يكمل الدفع النقدي المعلّق حتى لو لم يُفتح التطبيق |
| `2` ONE_TIME_PRODUCT_CANCELED | دفع معلّق أُلغي ← أبقِ الطلب Pending أو ألغِه |

### `voidedPurchaseNotification` (استرداد)
```json
{ "voidedPurchaseNotification": { "purchaseToken": "...", "orderId": "GPA....", "productType": 2, "refundType": 1 } }
```
- `productType == 2` (منتج لمرة واحدة) ← ابحث عن الطلب بالـ `purchaseToken`، واجعله `Refunded`، واسحب المحتوى (والهدية إن لم تُستخدم).
- `productType == 1` هو اشتراك، ويُعالج كما هو موجود حالياً.

> يُنصح بإعادة تسمية المسار لاحقاً إلى `/webhooks/google`، لأنه صار عاماً.

---

## 7. الضريبة والعمولة (للمحاسب)

- في Google Play، **Google هو البائع (Merchant of Record)**، وهو من يحصّل الضريبة ويوردها في الدول التي يغطيها. تحققوا من السعودية مع المحاسب ومن Play Console ← *Payments profile*.
- العمولة: 15% على أول مليون دولار سنوياً، ثم 30%. فاتورة ZATCA والإيراد المسجّل: نفس أسئلة Apple في القسم 7 من مستند iOS.
- رد `products.get` **لا يحتوي على السعر**. المبلغ الفعلي بعملة القارئ موجود في تقارير Play Console المالية. لذلك احفظ سعر الشريحة و `regionCode` للمطابقة.

---

## 8. الاختبار

- مشتريات **License testers** تُرجع `purchaseType == 0` ولا يُدفع عليها مال ← اقبلها وعلّمها `Sandbox`، **حتى على سيرفر الإنتاج**.
- بطاقات الاختبار المتاحة للمختبِر: «Test card, always approves»، و«always declines»، و **«Slow test card»** التي تعطي دفعاً معلّقاً يكتمل بعد دقائق. استخدمها لاختبار الدفع المعلّق و RTDN.
- صلاحيات الـ Service Account نفسها (*View financial data* + *Manage orders and subscriptions*)، وهي كافية لـ `products.get` و `:consume`.

---

## 9. قائمة التحقق

- [ ] جدول الشرائح فيه صفوف `android` بنفس المعرفات والأسعار الموجودة في Play Console.
- [ ] `GET /reader/cart` يُرجع `summary.google_product_id`.
- [ ] `checkout` يقبل `google_play_iap` ويرجع `google_product_id`، والطلب Pending.
- [ ] `/reader/payments/google/verify` يستدعي `products.get` ويتحقق من `purchaseState` و `productId` و `obfuscatedExternalAccountId` وملكية الطلب.
- [ ] Idempotent حسب `purchaseToken`.
- [ ] Consume من الـ Backend بعد التسليم.
- [ ] RTDN: `oneTimeProductNotification` يسلّم الطلبات المعلّقة، و `voidedPurchaseNotification` يسترد.
- [ ] مشتريات License testers مقبولة ومعلّمة Sandbox.
- [ ] تجربة «Slow test card»: الطلب يكتمل تلقائياً بعد اكتمال الدفع.
- [ ] تجربة: الدفع ثم إغلاق التطبيق قبل الرد ثم فتحه ← يكتمل الطلب مرة واحدة فقط.

### مراجع
- One-time products / Consume: https://developer.android.com/google/play/billing/integrate#process
- `purchases.products`: https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.products
- RTDN: https://developer.android.com/google/play/billing/rtdn-reference
- Voided purchases: https://developers.google.com/android-publisher/voided-purchases
