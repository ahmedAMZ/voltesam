## v3.4.0 (تجريبي)
- تجديد مؤقت المكالمة (Session Timer) لما نكون المسؤولين عنه، وفي المكالمة الواردة المتصل هو اللي يجدد لو يقدر.
- معالجة إشعار `reg`: لو الشبكة لغت التسجيل نسجل من جديد.
- تجديد التسجيل بدري لو الشبكة دّت مدة أقصر من المنبّه.

**English**
- Refreshes the SIP session timer when we are the refresher; on incoming calls the caller refreshes if it can.
- Handles the `reg` event: registers again if the network ends the registration.
- Re-registers earlier when the granted lifetime is shorter than the periodic alarm.

## v3.3.0 (تجريبي)
- SRVCC: دعم تحويل المكالمة من IMS لـ 3G/2G لما 4G تضعف (محتاج المودم والشبكة يدعموه).

**English**
- SRVCC support in the IMS service: hand a call over to CS when LTE gets weak (needs modem and network support).

## v3.2.2 (تجريبي)
- مكالمات الطوارئ بقت تمشي على الشبكة العادية (CS): Floss مبقاش يعلن دعم الطوارئ عبر IMS لأنه مش منفذه.

**English**
- Emergency calls stay on CS: Floss no longer declares IMS emergency support, which it does not implement.

## v3.2.1 (تجريبي)
- كود USSD أثناء مكالمة VoLTE / الواي فاي مبقاش ينزل لـ 3G ويفصل المكالمة: بيتجرب على IMS بس، ولو الشبكة مش بتدعمه بيفشل والمكالمة تفضل.

**English**
- A USSD code dialled during an IMS call no longer falls back to CS and drops the call.

## v3.2.0 (تجريبي)
- دعم أكواد USSD على VoLTE / الواي فاي (3GPP TS 24.390). مقفول افتراضيًا، ويتفعل بـ `resetprop -p persist.voltekeeper.ussi 1` وبعدها ريبوت.

**English**
- USSD over IMS (USSI), opt-in with persist.voltekeeper.ussi=1.

## v3.1.1 (تجريبي)
- دمج المكالمات بقى يستنى نتيجة كل REFER من NOTIFY قبل ما يعتبر الطرف انضم، ولو فشل مكالمته الأصلية متتقفلش.
- المكالمة المنتظرة بتتنقل الأول، وانتظار حفظ بيانات المؤتمر بدل المهلة الثابتة، ونتيجة واحدة بس للنظام.

**English**
- Merge waits for each REFER's NOTIFY result; a participant that was not moved keeps its own call.

## v3.1.0 (تجريبي) — 2026-12-29
- تفعيل إعلان دعم IMS Conference في CarrierConfig حتى يظهر مسار دمج المكالمات في إطار أندرويد.
- تضمين وفحص تنفيذ Floss IMS لدمج مكالمتين صوتيتين عبر 3GPP conference factory وSIP REFER.
- الإضافة تجريبية وتعتمد على دعم سيرفر المؤتمر لدى المشغل؛ دعم Vodafone Egypt لم يتم التحقق منه بعد.
- لا يوجد دعم لإدارة المشاركين أو Conference Event Package.

**English**
- Advertise IMS conference calling through CarrierConfig.
- Verify the Floss IMS two-audio-call merge implementation using the 3GPP conference factory and SIP REFER.
- Experimental and carrier-dependent; Vodafone Egypt support is not yet verified.
- Conference participant management and conference event-package parsing are not supported.

# سجل التغييرات / Changelog


## v3.0.0 (تجريبي) — إصدار رئيسي
- رفع رقم إصدار التطبيق والموديول إلى 3.0.0 وتحديث versionCode إلى 46.
- يتضمن إصلاح Call Waiting ودعم multipart/mixed ويفصل إعدادات UT كما في الإصدار السابق.

**English**
- Major version bump to 3.0.0 (versionCode 46). Includes the existing multipart/mixed call-waiting fix and separated UT configuration.

## v2.1.4 (تجريبي)
- فصل إعدادات UT عن إعدادات VoLTE العامة داخل Keeper لتوضيح مسؤولية كل جزء، مع الإبقاء على القيمتين اللتين ثبت احتياجهما على PixelOS 16 GSI: `carrier_supports_ss_over_ut_bool=true` و`carrier_ut_provisioning_required_bool=false`.
- توضيح أن CarrierConfig يعلن دعم UT ويسمح للـ Framework باستخدامه، لكنه لا ينفذ XCAP؛ تنفيذ `ImsUt` وطلبات XCAP ما زال من Floss IMS (`PhhUt`).
- إصلاح استقبال المكالمة المنتظرة عندما يصل SIP INVITE بنوع `multipart/mixed`: استخراج جزء `application/sdp` وتمريره لمحلل SDP.
- الحفاظ على إصلاحات Call Waiting وHold/Resume السابقة، وإضافة فحوصات بناء للتأكد من تضمين دعم multipart.

**English**
- Kept UT carrier policy separated from general VoLTE settings.
- Fixed waiting-call INVITEs using `multipart/mixed` by extracting the `application/sdp` MIME part before SDP negotiation.
- Preserved existing call-waiting and Hold/Resume patches and added build-time checks for multipart support.

## v2.1.3 (تجريبي)
- تفعيل Ut في إعدادات الشبكة: `carrier_supports_ss_over_ut_bool`.

**English**
- Enable supplementary services over Ut in the carrier config.

## v2.1.2 (تجريبي)

- إصلاح bootloop على الرومات غير PixelOS: Floss بقى تطبيق privileged عادي من غير system UID، فتوقيع الروم مبقاش يفرق.
- لو جاي من نسخة أقدم: امسح الموديول، اعمل ريبوت، وبعدين ثبّت دي.

**English**
- No more boot loop on other ROMs: Floss IMS no longer shares the system uid.
- Upgrading: remove the old module, reboot, then install.

## v2.1.1 (تجريبي)
- إرجاع APN الـ `hos` لـ IPV4V6 لأن الشبكة بترفض IPv6 بس، وتسجيل عناوين وDNS شبكة XCAP.

**English**
- The `hos` APN is IPV4V6 again (the network refuses IPv6 only), and the XCAP link's addresses and DNS are logged.

## v2.1.0 (تجريبي)
- إعدادات المكالمات (Ut): الاتصال بسيرفر XCAP بـ HTTP زي روم سامسونج، ومصادقة GBA من خلال الشريحة، وAPN الـ `hos` على IPv6.

**English**
- Call settings (Ut): XCAP over plain HTTP like the stock firmware, GBA_ME authentication with the SIM, and the `hos` APN on IPv6.

## v2.0.9 (تجريبي)

- إصلاح XCAP: طلب شبكة XCAP كان بيتلغي قبل ما الاتصال يستخدمها فالنظام يقفل الـ APN. دلوقتي الطلب بيفضل شغال لحد ما GET/PUT يخلص، واللوج بيوضح الشبكة المستخدمة.

**English**
- Fixed XCAP releasing its network request before using the network.

## v2.0.8 (تجريبي)

- دعم APN الخاص بـ XCAP لفودافون مصر (`60202`) بناءً على لوج الروم الأصلي One UI 7:
  - `module/service.sh`: إضافة دالة `ensure_xcap_apn()` لإضافة APN باسم **`hos`** ونوع **`xcap`** (`protocol=IPV6`, `roaming_protocol=IP`) لشريحة `60202` لو مش موجود.
  - `patches/floss-ut-xcap.patch`: تحديث `SipHandler.xcapNetwork()` لطلب شبكة **`NET_CAPABILITY_XCAP`** على بيانات الشريحة (بمهلة 5 ثوانٍ) مع الرجوع إلى `imsNetwork` كاحتياطي لو غير متاحة.

## v2.0.7 (تجريبي)

- إصلاح خطأ `Call settings error: Network or SIM card error` في صفحة *Additional settings* (`patches/floss-ut-xcap.patch`):
  - السبب: AOSP `ImsPhone.isCsRetryException()` لا يفعّل الرجوع إلى CS (`mDefaultPhone`) إلا مع `ImsReasonInfo.CODE_LOCAL_CALL_CS_RETRY_REQUIRED` (`146`). الكود القديم `CODE_UT_NOT_SUPPORTED` (`801`) كان يتحول إلى `REQUEST_NOT_SUPPORTED` من غير CSFB ويظهر الخطأ في الصورة.
  - تم تغيير `PhhUt.kt` ليرجع `CODE_LOCAL_CALL_CS_RETRY_REQUIRED` (`146`) عند فشل XCAP (لـ `queryCallWaiting`/`updateCallWaiting`) ولكل الخدمات التي يغطيها `ImsPhone.sendResponseOrRetryOnCsfbSs()` (`CallForward`, `CallBarring`, `CallWaiting`, `CLIR`, `queryCLIP`).
  - الإبقاء على `CODE_UT_NOT_SUPPORTED` (`801`) للعمليات التي لا تملك فرع CSFB في `ImsPhone` (`updateCLIP`, `COLR`, `COLP`) لمنع تعليق الاستعلام.

## v2.0.6 (تجريبي)

- إصلاح مشكلة `Ut interface not available` وانتظار المكالمات على VoLTE (`patches/floss-ut-xcap.patch`):
  - الإعلان عن قدرة `CAPABILITY_TYPE_UT` في `PhhMmTelFeatureProtected.java` (`capabilityMask` و`defaults`) وقبولها في `queryCapabilityConfiguration(...)`، وإرسال تحديث القدرات عند نجاح تسجيل IMS عبر `notifyCurrentCapabilities()`.
  - حفظ نسخة واحدة من `PhhUt` في `PhhMmTelFeature.kt` بدل إنشاء كائن جديد مع كل استدعاء لـ `getUt()` (حتى لا يضيع الـ `listener`).
  - ترقية `PhhUt.kt` ليتوافق مع 3GPP TS 24.623 / TS 24.615:
    - استنتاج عنوان XCAP تلقائياً من `realm` (`https://xcap.ims.mnc<MNC>.mcc<MCC>.pub.3gppnetwork.org` ثم بدون `.pub`) مع دعم التجاوز اليدوي بـ `persist.voltekeeper.xcap_root`.
    - قراءة عنصر `<communication-waiting active="..."/>` (attribute أولاً ثم child أو `<call-waiting>` كاحتياطي) وإرسال `X-3GPP-Intended-Identity`.
    - إضافة `updateCallWaiting` (PUT) بجانب `queryCallWaiting` (GET).
    - إرجاع `CODE_UT_NOT_SUPPORTED` (بدلاً من `CODE_UT_NETWORK_ERROR` أو `INVALID_RESULT = -1`) عند تعذر XCAP أو طلب مصادقة (401/403) أو لبقية خدمات UT غير المنفّذة (`CallForward`/`CallBarring`/`CLIR`/`CLIP`/`COLR`/`COLP` بنسختيها) للسماح للنظام بالرجوع النظيف إلى CS/GSM.
    - استخدام `Executors.newSingleThreadExecutor()` والحفاظ عليه حيّاً في `close()` وعدم طباعة رقم الخط أو الـ token في اللوج.

## v2.0.4 (تجريبي)

- إصلاحات في انتظار المكالمة (`patches/floss-call-waiting-fix.patch`، Floss `1.0-vk14`):
  - قبول `Content-Type: application/sdp` حتى لو معه بارامترات (مثل `charset=...`) وحماية قراءة `From`/`P-Asserted-Identity` وSDP لمنع إرجاع `404`/`500` اللي قد يدفع الشبكة لتحويل المكالمة التانية لـ CS/3G.
  - منع ضياع المكالمة الأولى لو حصل استثناء في `onIncomingCall`، ومنع الكتابة فوق `currentCall` للمكالمة الأولى لو التانية اتقفلت أو اتبدّلت أثناء التهيئة.
  - عدم إرسال `re-INVITE` resume عند إنهاء أو رفض مكالمة مركونة، وتحديث حالة `held` بأمان لو فشل الـ resume، والحفاظ على `a=sendonly` في ردود `re-INVITE` للمكالمة اللي على Hold.
  - انتظار نتيجة `acceptCall` (hold للمكالمة الأولى + إرسال `200 OK`) قبل إبلاغ Android بـ `callSessionInitiated`، وإضافة انتظار قصير لو المستخدم رد أثناء مهلة التهيئة.
  - إسقاط كل المكالمات (النشطة والمركونة) عند انقطاع الاتصال (`reconnect()`) زي `shutdown()`.
  - إضافة سطور لوج تشخيصية بدون أرقام أو IMSI/IMEI لتأكيد هل المكالمة التانية بتوصل كـ SIP `INVITE` على IMS ولا بتنزل مباشرة على 3G (CSFB).

## v2.0.3 (تجريبي)

- بداية إصلاح واجهة UT (الخدمات التكميلية): استعلام call waiting عن طريق XCAP على شبكة IMS.
- محتاج تحديد عنوان XCAP بتاع الشبكة: `su -c "setprop persist.voltekeeper.xcap_root https://..."`. من غير العنوان ده، UT هيفضل غير متاح.
- التعديل وتعديل call waiting وتحويل المكالمات لسه مش متنفذ.

## v2.0.2 (تجريبي)

- انتظار المكالمة (call waiting) على IMS: لما تيجي مكالمة تانية والأولى شغالة، الأولى تفضل شغالة وترن الجديدة من غير ما تتقفل.
- لما تقبل المكالمة التانية، الأولى بتتحط on hold بطلب من الشبكة. لو الشبكة ما وافقتش، المكالمة التانية بتترفض والأولى تفضل زي ما هي.
- لما المكالمة التانية تخلص، الأولى ترجع تاني بعد ما تتعمل لها resume.

## v2.0.1 (تجريبي)
- رفع بسيط لصوت المكالمات في VoLTE والواي فاي (3 dB افتراضياً) مع limiter يمنع التشويش. بيتطبق على السماعة والسماعة الخارجية والسماعات السلكية فقط، ومفيش تأثير على الرنين أو البلوتوث. للتحكم: `setprop persist.voltekeeper.call_boost_db 0` يرجّعه زي ما كان، ويتقبل من 0 لـ 6.

**English**
- Slightly louder call audio on VoLTE and Wi-Fi calls (3 dB by default) with a limiter against clipping. Applies to earpiece, speaker and wired headsets only; ringtones and Bluetooth are not touched. Control: `setprop persist.voltekeeper.call_boost_db 0` restores the old level; range 0 to 6.

## v2.0.0 (تجريبي)
- أزرار الصوت بقت تعلي وتوطي في مكالمات VoLTE ومكالمات الواي فاي.

**English**
- The volume keys now work on VoLTE and Wi-Fi calls.

## v1.4.23 (تجريبي)
- تقليل تقطيع الصوت المستقبَل: jitter buffer، وbuffer أكبر للسماعة، وأولوية أعلى لـ threads الصوت.

**English**
- Experimental: less choppy incoming audio (jitter buffer, larger playback buffer, audio thread priority).

## v1.4.22 (تجريبي)
- رسالة على الشاشة لما الشخص اللي بتتصل بيه يكون معاه مكالمة تانية.

**English**
- A message when the person you call is on another call.

## v1.4.21 (تجريبي)
- دمج مكالمتين في مكالمة جماعية من خلال سيرفر الشبكة.

**English**
- Experimental network conference: merge two calls.

## v1.4.20 (تجريبي)
- انتظار المكالمات: الرد على مكالمة تانية مع وضع الأولى على Hold، والتبديل بينهم.

**English**
- Experimental call waiting: answer a second call with the first one on hold, and swap between them.

## v1.4.19 (تجريبي)
- زرار Hold والرجوع للمكالمة. أول مرحلة من انتظار المكالمات.

**English**
- Experimental: Hold and resume. First step towards call waiting.

## v1.4.18
- تطبيق الـ root بيعرض إن فيه تحديث للموديول.

**English**
- The root manager now shows when a module update is available.

## v1.4.17 (Floss 1.0-vk10)
- علامة الواي فاي في شاشة المكالمة لما تكون المكالمة على IWLAN.
- تحديث التوثيق، ونشر Release تلقائي مع كل بناء.

**English**
- Wi-Fi mark on the call screen for calls over IWLAN.
- Updated docs and an automatic release on every build.

## v1.4.10 – v1.4.14
- استقبال كل معدلات AMR العادي، مش 12.2 بس.
- إخفاء الأرقام وIMSI وIMEI من لوج Floss.
- تحسين إصلاح الصدى: التركيب وقت الإقلاع، وعدم إعادة تشغيل الصوت أثناء مكالمة.

**English**
- Receives every AMR narrowband mode, not only 12.2.
- Masks numbers, IMSI and IMEI in the Floss log.
- Better echo fix: mounted at boot, no audio restart during a call.

## v1.4.8 – v1.4.9
- إصلاح علامة HD في المكالمات الصادرة.

**English**
- Fixed the HD mark on outgoing calls.

## v1.4.6
- إرسال أزرار الأرقام أثناء المكالمة (DTMF، RFC 4733).

**English**
- Keypad tones during a call (DTMF, RFC 4733).

## v1.4.5
- صوت HD بكودك AMR-WB.

**English**
- HD voice with the AMR-WB codec.

## v1.4.4
- تنفيذ إعادة التسجيل المؤجلة بعد انتهاء المكالمة.

**English**
- A re-registration deferred during a call now runs afterwards.

## v1.4.3
- دعم VoWiFi: فصل صلاحيات LTE وIWLAN، واكتشاف نفق الواي فاي، وإعدادات carrier config الخاصة به.

**English**
- VoWiFi support: separate LTE and IWLAN capabilities, Wi-Fi tunnel detection and its carrier config.

## v1.4.2
- إصلاح صيغة `tel:` وقراءة رقم الشريحة من `P-Associated-URI`.

**English**
- Fixed the `tel:` URI format and reads the SIM number from `P-Associated-URI`.

## v1.4.0
- إصلاح صدى الصوت.

**English**
- Call echo fix.
