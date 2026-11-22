# تفعيل شراء الكتب والمحتوى على الآيفون (Apple In‑App Purchase) — المطلوب من الـ Backend

> الهدف: أن يدفع القارئ على الآيفون ثمن السلة (كتب، مقالات، أعداد، باقات، وهدايا) عبر Apple بدلاً من `simulated_payment`.
> الاشتراكات مفعّلة مسبقاً (راجع `backend-subscriptions-ios.md`)، وهذا المستند يبني على نفس المفاتيح والـ Webhook.

---

## 1. الفكرة: «شرائح أسعار» لكل طلب

Apple لا يقبل مبلغاً متغيراً، فكل عملية دفع يجب أن تكون **منتجاً مسجلاً مسبقاً بسعر ثابت** في App Store Connect.
لذلك نُنشئ مجموعة منتجات من نوع **Consumable** بأسعار ثابتة (شرائح)، ويُدفع كل طلب بشريحة واحدة يختارها الـ Backend حسب إجمالي الطلب.

```
التطبيق ──(1) POST /reader/cart/checkout { payment_method: "apple_iap" }
Backend ──(2) ينشئ طلباً Pending ويحدد الشريحة ← { order..., apple_product_id }
التطبيق ──(3) يدفع الشريحة عبر Apple (StoreKit 2)، و appAccountToken = order_id
        ──(4) POST /reader/payments/apple/verify { order_id, receipt_data: <JWS>, ... }
Backend ──(5) يتحقق من JWS ──(6) يعتبر الطلب مدفوعاً ويسلّم المحتوى ويفرغ السلة ──(7) يرد بالطلب
Apple   ──(8) إشعارات الاسترداد (REFUND) على نفس Webhook الاشتراكات
```

- التطبيق **لا يُنهي معاملة Apple** إلا بعد أن يرد `verify` بنجاح. إذا فشل الرد، يعيد التطبيق إرسال نفس المعاملة عند فتح التطبيق التالي أو عند الضغط على «استعادة المشتريات».
- **المحتوى مرتبط بحساب القارئ عندنا** (وليس بـ Apple)، فاستعادته على جهاز آخر تتم بتسجيل الدخول فقط.

---

## 2. جدول الشرائح

### المعرّفات
- كل `product_id` **يجب أن يبدأ بـ `albayan.order.`**. التطبيق يعتمد على هذه البادئة ليميّز معاملات الطلبات عن معاملات الاشتراكات.
- الصيغة المقترحة: `albayan.order.sar_<السعر>`، مثل `albayan.order.sar_5` و `albayan.order.sar_10` و `albayan.order.sar_15`.

### جدول جديد `apple_price_tiers`
| الحقل | الوصف |
|---|---|
| `product_id` | مثل `albayan.order.sar_10` (unique) |
| `price` | السعر بالريال **كما اختير فعلياً في App Store Connect** (السعر الأساسي، Saudi Arabia) |
| `is_active` | لإيقاف شريحة دون حذفها |

> يُعبّأ الجدول بعد أن يُنشئ صاحب حساب Apple المنتجات، لأن الأسعار المتاحة عند Apple محددة مسبقاً (Price Points)، وقد لا يتوفر السعر الذي تريده بالضبط.

### اختيار الشريحة
- الشريحة = **أصغر شريحة فعّالة سعرها ≥ `total_amount`** (الإجمالي بعد العروض والكوبون والضريبة).
- **الأفضل أن تُسعَّر الكتب والأعداد بحيث تطابق الإجماليات الشائعة شريحة بالضبط**، حتى لا يدفع القارئ أكثر مما يراه.
- إذا كان الإجمالي أكبر من أعلى شريحة → ارفض الـ checkout برسالة واضحة (مثلاً: «قسّم الطلب إلى أكثر من طلب»).
- إذا كان الإجمالي `0` (كوبون 100%) → اعتبر الطلب مدفوعاً مباشرة وأرجع `payment_status: "Paid"` بدون `apple_product_id`. التطبيق يتعامل مع هذه الحالة.

---

## 3. `GET /reader/cart` — إضافة حقل واحد

أضف `apple_product_id` داخل `summary` (الشريحة المناسبة للإجمالي الحالي). يستخدمه التطبيق ليعرض سعر Apple المحلي على زر الدفع قبل أن يضغط القارئ.

```json
"summary": {
  "subtotal": 50, "offer_discount": 5, "coupon_discount": 0,
  "tax_rate": 15, "tax_amount": 6.75, "total_amount": 51.75, "currency": "SAR",
  "apple_product_id": "albayan.order.sar_55"
}
```
- الحقل اختياري. إن لم يُرسل، يعمل الدفع ويظهر الزر بنص «الدفع عبر App Store» بدون السعر.
- يمكن إرجاعه `null` إن لم توجد شريحة مناسبة.

---

## 4. `POST /reader/cart/checkout` مع `payment_method: "apple_iap"`

أضف `apple_iap` إلى قيم `payment_method` المسموحة. هذه القيمة يرسلها التطبيق **دائماً على iOS**.

### المعالجة
1. احسب الإجمالي واختر الشريحة (القسم 2).
2. أنشئ الطلب بـ `payment_status: "Pending"` و `payment_method: "apple_iap"`، واحفظ `apple_product_id` والأسعار وقت الإنشاء.
3. **لا تسلّم المحتوى، ولا تفرغ السلة، ولا تنشئ كود الهدية، ولا تستهلك الكوبون** — كل هذا يحدث عند `verify`.
4. إذا كان للقارئ طلب `apple_iap` ما زال Pending لنفس السلة (أغلق شاشة الدفع ثم ضغط مرة أخرى)، **أعد استخدامه أو ألغِه** وأنشئ غيره، لكي لا تتراكم الطلبات المعلّقة.
5. أرجع الطلب بنفس الشكل الحالي، مع إضافة `apple_product_id`:

```json
{
  "data": {
    "id": "9b1f0c3e-7a51-4d1a-9a0e-2f9c1c7d4e11",
    "order_number": "ORD-2026-000123",
    "payment_method": "apple_iap",
    "payment_status": "Pending",
    "apple_product_id": "albayan.order.sar_55",
    "total_amount": 51.75, "currency": "SAR",
    "items": [ ... ], "invoice": null
  }
}
```

> يُفضَّل أن يكون `id` الطلب **UUID**. يضعه التطبيق في `appAccountToken`، فيصل داخل الـ JWS الموقّع من Apple ويربط المعاملة بالطلب ربطاً لا يمكن تزويره.

---

## 5. Endpoint جديد: `POST /reader/payments/apple/verify`

يتطلب مستخدماً مسجلاً (Bearer token).

### الطلب
```json
{
  "order_id": "9b1f0c3e-7a51-4d1a-9a0e-2f9c1c7d4e11",
  "platform": "ios",
  "product_id": "albayan.order.sar_55",
  "provider_transaction_id": "2000000812345678",
  "original_transaction_id": "2000000812345678",
  "receipt_data": "eyJhbGciOiJFUzI1NiIsIng1YyI6Wy4uLl19..."
}
```
- `receipt_data` = **JWS Signed Transaction** من StoreKit 2. يُتحقق منه بنفس مكتبة الاشتراكات (App Store Server Library).
- `order_id` قد يصل `null` في حالات نادرة (مثلاً معاملة أُعيد إرسالها بعد إعادة تثبيت التطبيق). عندها اعتمد على `appAccountToken` من الـ JWS.

### خطوات المعالجة
1. **تحقق من توقيع الـ JWS** (سلسلة x5c حتى Apple Root CA G3)، كما في الاشتراكات.
2. تحقق من:
   - `bundleId == com.albayan.digitalmagazine`
   - `type == "Consumable"` وأن `productId` يبدأ بـ `albayan.order.`
   - عدم وجود `revocationDate`
3. **حدّد الطلب** بهذا الترتيب: `appAccountToken` من الـ JWS ← ثم `order_id` من الطلب ← ثم آخر طلب `apple_iap` Pending لنفس المستخدم بنفس `productId`.
   الطلب يجب أن يكون **لنفس المستخدم الحالي**.
4. تحقق أن `productId` في الـ JWS == `apple_product_id` المحفوظ في الطلب.
5. **منع إعادة الاستخدام (Idempotent):** Unique index على `(platform, store_transaction_id)`.
   - المعاملة سبق استخدامها لنفس الطلب → أرجع الطلب كما هو (200). نفس الطلب قد يصل أكثر من مرة.
   - المعاملة سبق استخدامها لطلب آخر → ارفض (409/422).
6. اعتبر الطلب مدفوعاً: `payment_status = "Paid"`، و `payment_reference = transactionId`، و `paid_at`، و `environment` من الـ JWS.
   ثم نفّذ **نفس ما يحدث حالياً بعد checkout ناجح**: إضافة المحتوى للمكتبة، إنشاء كود الهدية للطلبات الهدية، استهلاك الكوبون، إنشاء الفاتورة، وتفريغ السلة.
7. أرجع الطلب بنفس شكل رد `checkout` الحالي (مع `items` و `invoice` و `gift_code`).

### حالات مهمة
- **الطلب Pending انتهت صلاحيته أو أُلغي، لكن Apple خصم المبلغ فعلاً** → **سلّم المحتوى ولا ترفض**. القارئ دفع، ورفضك سيجعل التطبيق يعيد المحاولة إلى الأبد.
- **تغيّر سعر عنصر بعد إنشاء الطلب** → اعتمد أسعار الطلب المحفوظة، لا أسعار اليوم.
- عند أي خطأ: أرجع 4xx مع `message` واضح يُعرض للقارئ كما هو. **لكن** لا تُرجع خطأ دائماً لمعاملة صحيحة؛ التطبيق لن يُنهي المعاملة وسيعيد إرسالها.

### سجل المعاملات
احفظ كل JWS خام في جدول `store_transactions` (نفس الجدول المقترح للاشتراكات إن وُجد): `platform`، `store_transaction_id`، `product_id`، `order_id`، `environment`، `price` من الـ JWS، `currency`، `storefront`، `raw_jws`.

---

## 6. Webhook: الاسترداد (Refund)

نفس Webhook الاشتراكات (`POST /webhooks/apple/subscriptions`) سيستقبل إشعارات الطلبات أيضاً، لأن App Store Connect يسمح برابط واحد فقط. عند وصول إشعار لمنتج يبدأ بـ `albayan.order.`:

| `notificationType` | الإجراء |
|---|---|
| `REFUND` | ابحث عن الطلب بالـ `transactionId`، واجعله `Refunded`، واسحب المحتوى من المكتبة (والهدية إن لم تُستخدم بعد) |
| `REFUND_REVERSED` | أعد الطلب `Paid` وأعد المحتوى |
| `CONSUMPTION_REQUEST` | (اختياري) Apple يسأل عن استهلاك المحتوى قبل قرار الاسترداد. يمكن الرد عبر App Store Server API → *Send Consumption Information*. إن لم ترد، يقرر Apple وحده |

> يُنصح بإعادة تسمية المسار لاحقاً إلى `/webhooks/apple` لأنه صار عاماً، مع الإبقاء على المسار القديم.

---

## 7. الضريبة والفاتورة (للمحاسب)

- في مبيعات App Store، **Apple هو البائع (Merchant of Record)**، وهو من يحصّل ضريبة القيمة المضافة ويوردها في الدول التي يغطيها، ومنها السعودية. تحققوا من ذلك مع المحاسب ومن *Agreements → Schedule 2*.
- يترتب على ذلك أسئلة يجيب عنها المحاسب:
  - هل تُصدر فاتورة ZATCA للقارئ عن طلبات `apple_iap`؟ أم تُصدر "إيصالاً" فقط وتُفوتر Apple؟
  - ما المبلغ الذي يُسجّل كإيراد؟ Apple يدفع لكم بعد خصم العمولة (15% في Small Business Program أو 30%).
- القارئ خارج السعودية يرى سعراً بعملته تحدده Apple. لذلك **سجّل `price` و `currency` من الـ JWS** إلى جانب سعر الطلب بالريال.

---

## 8. Sandbox مقابل Production

نفس قاعدة الاشتراكات: **سيرفر الإنتاج يجب أن يقبل معاملات Sandbox**، لأن المراجع في Apple يشتري بحساب Sandbox. احفظ `environment` واستبعد Sandbox من التقارير المالية. وإن رُفضت هذه المعاملات، يفشل الشراء عند المراجع ويُرفض التطبيق.

---

## 9. Android (لاحقاً)

Google Play يفرض أيضاً Play Billing على المحتوى الرقمي. يمكن استخدام نفس التصميم: منتجات `inapp` (Consumable) بنفس المعرفات، و `platform: "android"`، و `receipt_data = purchaseToken`، والتحقق عبر `purchases.products.get`، ثم **Consume** بعد التسليم. الـ endpoint نفسه يختار المحقق حسب `platform`.

---

## 10. قائمة التحقق قبل التسليم

- [ ] جدول `apple_price_tiers` معبّأ بنفس المعرفات والأسعار الموجودة في App Store Connect.
- [ ] `GET /reader/cart` يُرجع `summary.apple_product_id`.
- [ ] `checkout` يقبل `apple_iap`، وينشئ طلباً Pending مع `apple_product_id`، ولا يفرغ السلة ولا يسلّم المحتوى.
- [ ] الإجمالي = 0 → طلب Paid مباشرة.
- [ ] `/reader/payments/apple/verify` يتحقق من توقيع JWS، ومن `bundleId` و `type` و `productId`، ومن ملكية الطلب.
- [ ] Idempotent حسب `transactionId`، ورفض استخدام نفس المعاملة لطلب آخر.
- [ ] بعد `verify`: المحتوى في المكتبة، والسلة فارغة، وكود الهدية موجود للهدايا، والفاتورة موجودة.
- [ ] طلب Pending قديم أو ملغى يُسلَّم إن وصلت معاملة صحيحة له.
- [ ] Webhook يعالج `REFUND` للطلبات.
- [ ] سيرفر الإنتاج يقبل Sandbox.
- [ ] تجربة: الدفع ثم قتل التطبيق قبل وصول الرد ثم فتحه → يكتمل الطلب تلقائياً ولا يُكرر.
