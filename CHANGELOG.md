# سجل التغييرات / Changelog

## v2.0.7 (تجريبي)

- إصلاح باتش UT: اسم العنصر الصح في الـ XCAP هو `communication-waiting` والـ `active` بيكون attribute. النسخة اللي فاتت كانت بتدور على `call-waiting`، فمكانش ممكن تقرأ النتيجة حتى لو السيرفر رد.
- عنوان XCAP الافتراضي بقى `xcap.ims.mnc<MNC>.mcc<MCC>.pub.3gppnetwork.org` (مع `pub`) حسب 3GPP، والعنوان القديم بيتجرب كاحتياطي.
- طلبات XCAP بتبعت `X-3GPP-Intended-Identity`.
- تشغيل وإيقاف انتظار المكالمة من إعدادات المكالمات بقى بيبعت PUT للسيرفر (قبل كده كان بيترفض دايماً).
- اللوج (`PhhUt`) بيطبع كود رد السيرفر و`WWW-Authenticate` من غير رقم الخط، عشان نعرف لو السيرفر عايز مصادقة.

## v2.0.5 (تجريبي)

- رقم إصدار Floss IMS بقى بيتختم في كل بيلد (مثلاً `1.0-vk13-b42`)، عشان تعرف إن الفلاش اتعمل صح.
- ما تغيّرش في سلوك الاتصال أو UT عن v2.0.4.

## v2.0.4 (تجريبي)

- واجهة UT تتفعّل تلقائياً: الموبايل بيعلن قدرة الخدمات التكميلية (UT) للنظام، فحالة UT في IMS Status بقت متاحة بعد التسجيل.
- عنوان XCAP بيتحسب تلقائياً من الشبكة الأصلية للخط (`xcap.<home domain>`)، ومفيش إعداد يدوي مطلوب.
- لو عنوان XCAP التلقائي ما اشتغلش، ممكن تحطه يدوياً بالـ property `persist.voltekeeper.xcap_root`.
- استعلام call waiting عن طريق XCAP. تعديل call waiting وتحويل المكالمات لسه مش متنفذ.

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
