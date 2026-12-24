# إنشاء منتجات المتاجر تلقائياً من لوحة التحكم (Google Play + App Store Connect) — المطلوب من الـ Backend

> **القرار:** منتج مستقل في المتجر لكل عنصر يُباع (Option A)، أي لكل نسخة كتاب ولكل عدد ومقال وعرض. الـ Backend ينشئ هذه المنتجات ويحدّثها تلقائياً في Google Play و App Store Connect عندما يحفظ المسؤول العنصر في لوحة التحكم.
>
> هذا المستند **مكمّل** لـ `backend-iap-orders-ios.md` و `backend-iap-orders-android.md`. دورة الطلب والتحقق من الدفع (checkout ← verify) تبقى كما هي، وهنا فقط **إنشاء المنتجات ومزامنتها**.
>
> **لا يحتاج التطبيق أي حقول جديدة في الـ API.**

---

## 1. القرارات الثابتة

| البند | القرار |
|---|---|
| نوع المنتج | **Consumable** في المتجرين. القارئ (حساب البيان) يملك المحتوى في الـ Backend، وليس حساب المتجر. حسابان مختلفان في البيان على نفس الهاتف ونفس Apple ID أو حساب Google يستطيع كل منهما الشراء |
| منع الشراء المكرر | مسؤولية الـ Backend (موجودة حالياً): لا checkout لعنصر يملكه القارئ |
| Apple | `inAppPurchaseType: "CONSUMABLE"` |
| Google | منتج One-time، مع Purchase option واحدة: `purchaseOptionId: "buy"` و `legacyCompatible: true` (**إلزامي**) |
| الاستهلاك في Google | التطبيق يعمل Consume بعد نجاح `verify`. Consume من الـ Backend **بعد التسليم** مسموح وموصى به كاحتياط (راجع `backend-iap-orders-android.md` §5). **لا تعمل Consume قبل التسليم أبداً** |
| الإرسال لمراجعة Apple | **ممنوع تلقائياً حالياً**. التوقف عند `READY_TO_SUBMIT` (تفاصيله في §5.7) |
| العملة الأساسية | عملة الـ Backend نفسها (حقل `currency` في السلة). إذا كانت SAR فالدولة الأساسية **SAU** |

### لماذا `legacyCompatible: true` إلزامي؟
التطبيق يستخدم `in_app_purchase_android 0.5.0`، وهي تقرأ فقط `oneTimePurchaseOfferDetails`، أي خيار الشراء المتوافق مع الإصدارات القديمة. منتج بدون هذا الخيار يرجع للتطبيق بلا سعر، ويفشل الشراء.

---

## 2. معرّفات المنتجات

الصيغة الموجودة حالياً على staging (مثال: كتاب `sku-102`، النسخة الإنجليزية):

| المتجر | الصيغة | مثال |
|---|---|---|
| Apple | `com.albyan.app.<type>.<code>_<lang>` | `com.albyan.app.book.bkenc6297_en` |
| Google | `albyan_<type>_<code>_<lang>` | `albyan_book_bkenc6297_en` |

`<type>`: `book` / `issue` / `article` / `offer`.

**قواعد:**
- **المعرّف لا يتغيّر ولا يُعاد استخدامه أبداً**، لأن المتجرين يمنعان ذلك حتى بعد الحذف. ولّده **مرة واحدة** عند أول مزامنة واحفظه، ولا تولّده من بيانات قابلة للتعديل مثل العنوان أو الـ slug.
- كل **نسخة لغة** منتج مستقل (`_ar` و `_en`).
- **ممنوع** أن يبدأ المعرّف بـ `albayan.magazine.`، لأن التطبيق يعتبر كل ما يبدأ بها اشتراكاً.
- Google: أحرف صغيرة وأرقام و `_` و `.`، ويبدأ بحرف أو رقم.
- Apple: أحرف وأرقام و `.` و `_`، ويجب أن يكون فريداً على مستوى حساب المطوّر كله.
- اترك كلمة `albyan` كما هي (بدون a) في المنتجات الموجودة. يمكن تصحيحها للمنتجات الجديدة فقط إذا أردتم، لكن لا تغيّروا معرّفاً أُنشئ فعلاً.

---

## 3. البيانات (Database)

أضف جدولاً مستقلاً، أو أعمدة على `iap` الموجود، لكل عنصر ولكل متجر:

```
store_products
  id
  sellable_type / sellable_id      -- book_version | issue | article | offer
  platform                         -- ios | android
  product_id                       -- immutable
  store_internal_id                -- Apple: inAppPurchase id (رقمي) ، Google: null
  status                           -- انظر الجدول أدناه
  base_currency, base_price        -- السعر الذي أُرسل للمتجر
  store_price                      -- السعر الفعلي بعد التقريب (Apple Price Point)
  last_synced_at, last_error (text), attempts
  unique (platform, product_id)
```

### الحالات (`status`)
| الحالة | المعنى | يُرجَع `*_product_id` للتطبيق؟ |
|---|---|---|
| `pending` | بانتظار المزامنة | لا |
| `syncing` | المهمة تعمل الآن | لا |
| `failed` | فشلت المزامنة (التفاصيل في `last_error`) | لا |
| `active` | Google: مفعّل وجاهز | **نعم** |
| `ready_to_submit` | Apple: مكتمل البيانات، لم يُرسل للمراجعة | **staging فقط** (Sandbox يعمل) |
| `waiting_for_review` / `in_review` | Apple: قيد المراجعة | staging فقط |
| `approved` | Apple: معتمد وقابل للبيع | **نعم** |
| `rejected` / `developer_action_needed` | Apple: مرفوض | لا |
| `inactive` | أُوقف البيع (إلغاء نشر) | لا |

> **مهم:** أرجع `apple_product_id` أو `google_product_id` في السلة والـ checkout **فقط** عندما يكون المنتج قابلاً للبيع حسب الجدول. إذا أرجعتم معرّفاً غير جاهز، سيعرض التطبيق للقارئ رسالة «المنتج غير متوفر».

---

## 4. Google Play

### 4.1 إعداد لمرة واحدة
- نفس Service Account المستخدم للتحقق من المشتريات.
- في Play Console ← Users and permissions، أضف للحساب صلاحية **Manage store presence**، وهي صلاحية إدارة المنتجات، بجانب الصلاحيات الموجودة.
- قد تحتاج الصلاحية الجديدة حتى 24 ساعة لتعمل.
- شرط من Google: لا يمكن إنشاء منتجات قبل رفع نسخة من التطبيق فيها صلاحية Billing على أي track. هذا تم، لأن النسخة موجودة على Internal testing.

### 4.2 إنشاء المنتج أو تحديثه (طلب واحد، Idempotent)
```
PATCH https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.albayan.digitalmagazine/oneTimeProducts/{productId}
      ?allowMissing=true
      &updateMask=listings,purchaseOptions
      &regionsVersion.version=<أحدث نسخة في المرجع>
```
```json
{
  "packageName": "com.albayan.digitalmagazine",
  "productId": "albyan_book_bkenc6297_en",
  "listings": [
    { "languageCode": "ar", "title": "عنوان الكتاب", "description": "وصف قصير" },
    { "languageCode": "en-US", "title": "Book title", "description": "Short description" }
  ],
  "purchaseOptions": [{
    "purchaseOptionId": "buy",
    "buyOption": { "legacyCompatible": true },
    "regionalPricingAndAvailabilityConfigs": [
      { "regionCode": "SA", "price": { "currencyCode": "SAR", "units": "19", "nanos": 990000000 }, "availability": "AVAILABLE" }
    ]
  }]
}
```
- `allowMissing=true` ينشئ المنتج إن لم يكن موجوداً، ويحدّثه إن كان موجوداً. لذلك نفس الطلب يصلح للإنشاء ولتغيير السعر أو العنوان.
- **اللغة الافتراضية للتطبيق في Play Console هي العربية**، فيجب أن يحتوي `listings` على `ar` دائماً.
- حدود الطول تقريباً: العنوان 55 حرفاً والوصف 200 حرف. قصّ النص قبل الإرسال.
- **أسعار باقي الدول:** استدعِ
  `POST .../applications/com.albayan.digitalmagazine/pricing:convertRegionPrices`
  بالسعر الأساسي، وضع الناتج في `regionalPricingAndAvailabilityConfigs`. بهذا يتوفر المنتج في كل الدول بأسعار محلية.

### 4.3 التفعيل
المنتج يُنشأ غير مفعّل. فعّل خيار الشراء:
```
POST .../applications/com.albayan.digitalmagazine/oneTimeProducts/{productId}/purchaseOptions:batchUpdateStates
{ "requests": [{ "activatePurchaseOptionRequest": {
    "packageName": "com.albayan.digitalmagazine", "productId": "{productId}", "purchaseOptionId": "buy" } }] }
```
بعد نجاحه: `status = active`. Google **لا يراجع** المنتجات، ويظهر المنتج للتطبيق خلال دقائق.

### 4.4 إيقاف البيع
عند إلغاء نشر العنصر أو إيقاف `iap.enabled`، أرسل نفس الطلب مع `deactivatePurchaseOptionRequest`، ثم `status = inactive`. **لا تحذف المنتج**، لأن معرّفه لا يُعاد استخدامه، وقد تصل عليه استردادات قديمة.

---

## 5. App Store Connect

### 5.1 إعداد لمرة واحدة
- App Store Connect ← Users and Access ← Integrations ← **App Store Connect API** ← أنشئ مفتاح Team بصلاحية **App Manager**.
- هذا المفتاح **مختلف** عن مفتاح In-App Purchase (`.p8`) المستخدم للتحقق من المشتريات.
- احفظ في env: `ASC_ISSUER_ID` و `ASC_KEY_ID` و `ASC_PRIVATE_KEY` (محتوى `.p8`) و `ASC_APP_ID` (الـ Apple ID الرقمي للتطبيق).
- **المصادقة:** كل طلب يحمل `Authorization: Bearer <JWT>`. الـ JWT موقّع بـ ES256 من الـ `.p8`، وفيه:
  - header: `kid = ASC_KEY_ID`.
  - payload: `iss = ASC_ISSUER_ID` و `aud = "appstoreconnect-v1"`، و `exp` لا يتجاوز 20 دقيقة.
  - أعد استخدام الرمز حتى قرب انتهائه.

### 5.2 إنشاء المنتج
```
POST https://api.appstoreconnect.apple.com/v2/inAppPurchases
```
```json
{ "data": { "type": "inAppPurchases",
  "attributes": {
    "name": "Book bkenc6297 EN",
    "productId": "com.albyan.app.book.bkenc6297_en",
    "inAppPurchaseType": "CONSUMABLE",
    "reviewNote": "Digital book. After purchase it is added to the reader's Albayan account library and can be read on any device after signing in. An account can't buy the same item twice."
  },
  "relationships": { "app": { "data": { "type": "apps", "id": "<ASC_APP_ID>" } } } } }
```
- احفظ `data.id` من الرد في `store_internal_id`، فكل الخطوات التالية تحتاجه.
- `name` اسم مرجعي داخلي لا يراه القارئ.
- **قبل الإنشاء** ابحث إن كان المنتج موجوداً، بنفس `productId`، عبر `GET /v1/apps/{ASC_APP_ID}/inAppPurchasesV2?filter[productId]=...`. هكذا تبقى المهمة آمنة عند إعادة تشغيلها.

### 5.3 الترجمات
```
POST /v1/inAppPurchaseLocalizations
{ "data": { "type": "inAppPurchaseLocalizations",
  "attributes": { "locale": "ar-SA", "name": "عنوان الكتاب", "description": "وصف قصير" },
  "relationships": { "inAppPurchaseV2": { "data": { "type": "inAppPurchases", "id": "<store_internal_id>" } } } } }
```
- كرّر الطلب لـ `en-US`.
- الحدود تقريباً: الاسم 30 حرفاً والوصف 45 حرفاً. قصّ النص قبل الإرسال.
- للتحديث استخدم `PATCH /v1/inAppPurchaseLocalizations/{id}`.

### 5.4 السعر (Price Points)
Apple لا تقبل أي سعر، بل قائمة أسعار ثابتة.
1. اجلب الأسعار المتاحة للدولة الأساسية:
   `GET /v2/inAppPurchases/{store_internal_id}/pricePoints?filter[territory]=SAU&limit=8000`
2. اختر **أقرب Price Point** للسعر، مع قاعدة ثابتة نقترح أن تكون «أصغر سعر ≥ سعر الـ Backend».
3. أنشئ جدول الأسعار:
   ```
   POST /v1/inAppPurchasePriceSchedules
   { "data": { "type": "inAppPurchasePriceSchedules",
       "relationships": {
         "inAppPurchase": { "data": { "type": "inAppPurchases", "id": "<store_internal_id>" } },
         "baseTerritory": { "data": { "type": "territories", "id": "SAU" } },
         "manualPrices":  { "data": [{ "type": "inAppPurchasePrices", "id": "${price1}" }] } } },
     "included": [{ "type": "inAppPurchasePrices", "id": "${price1}",
       "attributes": { "startDate": null },
       "relationships": { "inAppPurchasePricePoint": { "data": { "type": "inAppPurchasePricePoints", "id": "<pricePointId>" } } } }] }
   ```
   Apple تحسب أسعار باقي الدول تلقائياً من الدولة الأساسية.
4. **احفظ السعر الفعلي في `store_price`، واستخدمه كسعر بيع العنصر داخل التطبيق.**
   - **السبب:** زر الدفع في التطبيق يعرض سعر المتجر، وقائمة العناصر تعرض سعر الـ Backend. الإجمالي (`total_amount`) يجب أن يساوي سعر المتجر.
   - **Google:** أرسل له نفس `store_price` (§4.2) لتتطابق المنصتان.
5. لتغيير السعر لاحقاً: أرسل جدول أسعار جديداً بنفس الطريقة، فهو يستبدل السابق.

### 5.5 التوفر (الدول)
```
POST /v1/inAppPurchaseAvailabilities
{ "data": { "type": "inAppPurchaseAvailabilities",
  "attributes": { "availableInNewTerritories": true },
  "relationships": {
    "inAppPurchase": { "data": { "type": "inAppPurchases", "id": "<store_internal_id>" } },
    "availableTerritories": { "data": [ { "type": "territories", "id": "SAU" }, "..." ] } } } }
```
استخدم نفس قائمة دول التطبيق. يمكن جلبها من `GET /v1/territories`.

### 5.6 صورة المراجعة (إلزامية)
صورة من داخل التطبيق. نقترح غلاف الكتاب على صفحة الكتاب داخل التطبيق، أو صورة ثابتة واحدة تُعاد لكل المنتجات، مقاسها مقاس شاشة iPhone.
1. احجز مكاناً للصورة: `POST /v1/inAppPurchaseAppStoreReviewScreenshots` مع `fileName` و `fileSize` وعلاقة `inAppPurchaseV2`.
2. ارفع الأجزاء حسب `uploadOperations` في الرد، بطلبات `PUT` للروابط المعطاة.
3. أكّد الرفع: `PATCH /v1/inAppPurchaseAppStoreReviewScreenshots/{id}` مع `uploaded: true` و `sourceFileChecksum` (MD5).

بعد اكتمال 5.2 إلى 5.6 تصبح حالة المنتج في Apple **`READY_TO_SUBMIT`**. خزّن `status = ready_to_submit`.

### 5.7 الإرسال للمراجعة: لا تفعّله الآن
- **أول المنتجات** يجب أن تُرفق **يدوياً** مع أول نسخة من التطبيق تُرسل للمراجعة. يتم ذلك من صفحة النسخة في App Store Connect ← In-App Purchases and Subscriptions.
- بعد أن تُقبل أول نسخة مع منتجاتها، يُفعّل الإرسال التلقائي:
  ```
  POST /v1/inAppPurchaseSubmissions
  { "data": { "type": "inAppPurchaseSubmissions",
    "relationships": { "inAppPurchaseV2": { "data": { "type": "inAppPurchases", "id": "<store_internal_id>" } } } } }
  ```
- اجعل ذلك **مفتاح إعداد** (`ASC_AUTO_SUBMIT=false` افتراضياً) حتى نبلغكم بتفعيله.
- **متابعة الحالة:** اقرأ `GET /v2/inAppPurchases/{id}` (`attributes.state`) دورياً، مثلاً كل ساعة للمنتجات قيد المراجعة، وحدّث `status`. القيم الأهم: `WAITING_FOR_REVIEW` و `IN_REVIEW` و `APPROVED` و `REJECTED` و `DEVELOPER_ACTION_NEEDED`.
- **ملاحظة:** الـ Sandbox يعمل في حالة `READY_TO_SUBMIT`، فالتجربة على staging لا تنتظر المراجعة.

### 5.8 إيقاف البيع
Apple لا تسمح بحذف منتج معتمد. لإيقاف البيع أزل كل الدول من التوفر (§5.5)، أو استخدم *Remove from sale*، ثم `status = inactive`.

---

## 6. مهمة المزامنة (Queue Job)

### متى تعمل
- حفظ عنصر مع `iap.enabled = true` لأول مرة.
- تغيير السعر أو العنوان أو الوصف.
- إلغاء النشر أو `iap.enabled = false`: تعمل لإيقاف البيع (§4.4 و §5.8).
- زر **«إعادة المزامنة»** في لوحة التحكم.

### التسلسل لكل عنصر
```
SyncStoreProduct(sellable, platform)
  status = syncing
  android: PATCH oneTimeProducts (allowMissing) → batchUpdateStates(activate) → active
  ios:     find-or-create → localizations → price schedule → availability → screenshot
           → (ASC_AUTO_SUBMIT ? submit : ready_to_submit)
  نجاح → last_synced_at = now, last_error = null
  فشل  → status = failed, last_error = رسالة المتجر, إعادة محاولة مع backoff (مثلاً 1m, 5m, 30m, 2h)
```

**قواعد التنفيذ:**
- **مهمة مستقلة لكل منصة.** فشل Apple لا يوقف Google، والعكس صحيح.
- **كل خطوة Idempotent:** ابحث قبل الإنشاء، واستخدم `PATCH` للتحديث. إعادة تشغيل المهمة من أولها يجب ألا تكرّر أي شيء.
- **قفل لكل منتج:** لا تعمل مهمتان على نفس المنتج في نفس الوقت.
- **حدود الطلبات:** المتجران يحدّان عدد الطلبات، فاحترم رد `429` و `Retry-After`. نفّذ المهام عبر queue بعدد عمّال محدود، ولا تشغّلها داخل طلب الحفظ في لوحة التحكم.
- **لا تُرسل أي مزامنة من staging إلى منتجات الإنتاج.** المتجر واحد للبيئتين، فاتفقوا على بيئة واحدة فقط تملك المزامنة، أو بادئة مختلفة للمعرّفات التجريبية.

### المزامنة الأولى للعناصر الموجودة
أمر (Artisan / CLI) يمرّ على كل العناصر المنشورة القابلة للشراء، ويضيف مهامها إلى الطابور على دفعات.

---

## 7. لوحة التحكم

في صفحة كل عنصر (ولكل نسخة لغة):

| Google Play | App Store |
|---|---|
| المعرّف + الحالة (badge) | المعرّف + الحالة (badge) |
| السعر المرسل | السعر الفعلي (Price Point) |
| آخر مزامنة + آخر خطأ | آخر مزامنة + آخر خطأ |
| زر «إعادة المزامنة» | زر «إعادة المزامنة» |

- بجانب سعر البيع، نبّه المسؤول إذا اختلف `store_price` عن السعر الذي أدخله.
- وفّر صفحة عامة «منتجات المتاجر» تعرض كل المنتجات بحالة `failed` أو `rejected`، مع فلترة حسب المنصة.

---

## 8. ما لا يتغيّر

- `checkout` و `verify` والاسترداد كما في `backend-iap-orders-ios.md` و `backend-iap-orders-android.md`.
- **الفرق الوحيد:** المعرّف الذي يُرجَع في `summary` وفي رد الـ checkout هو معرّف **منتج العنصر** نفسه، وليس شريحة سعر، وذلك فقط لسلة فيها عنصر واحد.
  - سلة فيها أكثر من عنصر ← أرجع `null`.
  - عنصر منتجه غير جاهز (§3) ← أرجع `null`.
- في `verify` تحقّق أن `product_id` يطابق منتج العنصر في الطلب.

---

## 9. قائمة التحقق

**الإعداد**
- [ ] صلاحية *Manage store presence* لحساب الخدمة في Play Console.
- [ ] مفتاح App Store Connect API (App Manager) في env، ومعه `ASC_APP_ID`.
- [ ] `ASC_AUTO_SUBMIT=false`.

**Google**
- [ ] حفظ كتاب جديد ينشئ منتجاً `active` يحتوي `listings` بالعربية وخيار `buy` مع `legacyCompatible: true`.
- [ ] تغيير السعر يحدّث المنتج نفسه ولا ينشئ منتجاً جديداً.
- [ ] إلغاء النشر يوقف خيار الشراء.
- [ ] التطبيق يعرض السعر على زر الدفع ويكتمل الشراء بحساب License tester.

**Apple**
- [ ] حفظ كتاب جديد ينشئ منتجاً `CONSUMABLE` يصل إلى `READY_TO_SUBMIT`، مع الترجمات والسعر والتوفر وصورة المراجعة.
- [ ] `store_price` محفوظ ويُستخدم كسعر البيع.
- [ ] إعادة تشغيل المهمة لا تنشئ منتجاً مكرراً.
- [ ] الشراء يكتمل في Sandbox على staging.

**عام**
- [ ] `apple_product_id` و `google_product_id` لا يُرجعان إلا لمنتج قابل للبيع (§3).
- [ ] الأخطاء تظهر في لوحة التحكم، وزر «إعادة المزامنة» يعمل.
- [ ] أمر المزامنة الأولى للعناصر الموجودة.

---

### مراجع
- Google — One-time products API: https://developers.google.com/android-publisher/api-ref/rest/v3/monetization.onetimeproducts
- Google — تحويل الأسعار بين الدول: https://developers.google.com/android-publisher/api-ref/rest/v3/monetization/convertRegionPrices
- Google — صلاحيات Play Console: https://support.google.com/googleplay/android-developer/answer/9844686
- App Store Connect API — In-App Purchases: https://developer.apple.com/documentation/appstoreconnectapi/in-app-purchases
- App Store Connect API — إنشاء JWT: https://developer.apple.com/documentation/appstoreconnectapi/generating-tokens-for-api-requests
- App Store Connect API — رفع الملفات: https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect
