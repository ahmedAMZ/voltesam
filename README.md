# VoLTE Keeper

**[العربية](#العربية) | [English](#english)**

## العربية

موديول **Magisk / KernelSU / APatch** بيشغّل **VoLTE وVoWiFi** على رومات GSI (phh / TrebleDroid) باستخدام نسخة معدّلة من Floss IMS.

**اتعمل واتجرّب على:** Samsung Galaxy A05s، روم PixelOS 16 GSI فوق vendor سامسونج One UI 7، شبكة فودافون مصر. أي جهاز أو شبكة تانية لسه ما اتجربوش.

## إعدادات UT (الخدمات التكميلية)

على PixelOS 16 GSI المستخدم في الاختبار، ظهور UT Interface يعتمد على قيمتي CarrierConfig التاليتين، لذلك يحتفظ بهما Keeper بشكل مستقل عن إعدادات VoLTE العامة:

- `carrier_supports_ss_over_ut_bool=true`: يعلن للـ Android CarrierConfig أن خدمات الشبكة التكميلية مدعومة عبر UT، فيسمح للـ Framework بإظهار/استخدام مسار UT.
- `carrier_ut_provisioning_required_bool=false`: يمنع اشتراط provisioning إضافي قبل إتاحة مسار UT.

**مهم:** القيمتان لا تنفذان XCAP ولا تتصلان بسيرفر الشبكة. Android Framework يدير واجهة UT وطلبات الخدمات، لكن تنفيذ `ImsUt` وطلبات XCAP الفعلية يظل مقدماً بواسطة Floss IMS (`PhhUt`) والباتشات الموجودة في `patches/floss-ut-xcap.patch` و`patches/floss-ut-gba.patch`. لذلك لا يمكن حذف Floss UT/XCAP implementation والاعتماد على CarrierConfig وحده.

هذه النسخة تفصل القيمتين برمجياً داخل Keeper فقط؛ لم يتم إنشاء RRO/CarrierConfig overlay مستقل، لأن المشروع الحالي لا يحتوي على آلية بناء أو تثبيت overlay متحقق منها لهذا الروم.

## الحالة

| الميزة | الحالة |
|---|---|
| مكالمات VoLTE | ✅ شغالة |
| صوت HD (AMR-WB) في الصادر والوارد | ✅ شغال |
| أزرار الأرقام أثناء المكالمة (DTMF) | ✅ شغالة |
| مكالمات Wi-Fi (VoWiFi) | ✅ تعمل بكفاءة بدون تقطيع |
| علامة الواي فاي في المكالمات | ✅ تظهر أثناء المكالمة |
| دمج مكالمتين عبر IMS | 🧪 تجريبي؛ يعتمد على دعم سيرفر المؤتمر لدى المشغل |

## دمج المكالمات (تجريبي)

الإصدار ده يفعّل إعلان دعم IMS Conference للـ Android Framework، ويضمّن في Floss IMS تنفيذ دمج مكالمتين عبر 3GPP conference factory وSIP REFER. الميزة مخصصة لمكالمتين صوتيتين قائمتين فقط.

**مهم:** ده مش مجرد إظهار زر Merge. نجاح الدمج يتطلب أن شبكة المشغل توفّر `conf-factory.ims.mnc<MNC>.mcc<MCC>.3gppnetwork.org` وتقبل طلبات REFER للمشاركين. دعم Vodafone Egypt لهذا المسار غير متحقق منه حتى الآن؛ لو السيرفر غير متاح أو رفض الطلب، الدمج هيفشل وتفضل المكالمات منفصلة. إدارة المشاركين وإضافة/إزالة أطراف بعد الدمج وConference Event Package مش مدعومة في هذا الإصدار. اختبر بمكالمات عادية غير طارئة فقط.

**اختبار الدمج بعد تثبيت إصدار مبني:** أنشئ مكالمتين صوتيتين قائمتين (الأولى على الانتظار والثانية نشطة)، واضغط Merge. راقب:
```sh
logcat -b main -b radio -v time | grep -iE 'Merge needs|conf-factory|REFER answered|Merge: conference'
```
النجاح المتوقع في سجل Floss هو `Merge: conference true, 2 of 2 calls moved`. أي نتيجة أقل من 2/2 تعني أن الشبكة لم تنقل الطرفين إلى المؤتمر.

## المكوّنات
- **Floss IMS** (`com.langsdorff.flossims`): محرك IMS/SIP، بيتبني من السورس مع الباتشات اللي في `patches/`.
- **VoLTE Keeper** (`com.ahmad.voltekeeper`): تطبيق مخفي بيضبط إعدادات الشبكة (carrier config) بعد كل ريستارت، ويراقب تسجيل IMS ويعالجه لو وقع.
- **سكربتات الموديول:** إضافة APN `ims`، وربط خدمة IMS بالشريحتين، وإصلاح صدى الصوت.

## التثبيت
1. نزّل `VolteKeeper-vX.Y.Z.zip` من صفحة **Releases**.
2. سطّبه من تطبيق الـ root واعمل ريستارت.
3. خلّي **Wi-Fi Calling** مفعّل من إعدادات الشريحة لو عايز VoWiFi.

التحديثات بتظهر في صفحة الموديولات في تطبيق الـ root (من `v1.4.18`).

مش محتاج تفعّل أي حاجة من Treble App. الموديول بيعطّل موديول `langsdorff_flossims` القديم لو موجود.

## الفحص
```
su -c 'cat /data/user_de/0/com.ahmad.voltekeeper/files/status.txt'
su -c 'cat /data/local/tmp/voltekeeper.log'
su -c 'logcat -d -b main,radio | grep -E "PHH |VolteKeeper" | tail -n 200'
```
`REGISTERED(WLAN)` يعني التسجيل على الواي فاي، و`REGISTERED(WWAN)` على شبكة الموبايل.

## مشاكل معروفة
- الشبكة أحياناً بترفض مكالمة الواي فاي (`403 Forbidden`)، أو بترفض فتح النفق (`IWLAN_AUTHORIZATION_REJECTED`)، خصوصاً بعد إعادة اتصال سريعة. السبب لسه مش معروف. لو حصل، اقفل Wi-Fi Calling مؤقتاً.
- مع وضع الطيران ممكن النفق ما يرجعش على طول.
- علامة الواي فاي ممكن ما تتحدّثش لو المكالمة اتحولت بين الشبكتين وهي شغالة.
- VoWiFi محتاج الشركة تكون مفعّلاه على خطك.

## إعدادات متقدمة
| الأمر | الوظيفة |
|---|---|
| `setprop persist.voltekeeper.level 0` | مراقبة بس (ريستارت بعدها). `1` + carrier config، `2` كامل (الافتراضي) |
| `setprop persist.voltekeeper.wfc 0` | إيقاف تعديلات VoWiFi |
| `setprop persist.voltekeeper.generic_apn 0` | عدم إضافة APN افتراضي للشبكات التانية |
| `setprop persist.voltekeeper.call_boost_db 0` | صوت المكالمات: 0 يلغي الرفع (الافتراضي 3 dB، الحد 6) |
| `sh /data/adb/modules/voltekeeper/audiofix.sh status` | حالة إصلاح الصدى |

## البناء
كل push على `main` بيبني الموديول وينشر **Release** فيه الزيب وتفاصيل التحديث. قبل أي تحديث: غيّر `versionName` و`versionCode` في `app/build.gradle.kts`، واكتب قسم بنفس الرقم أول `CHANGELOG.md`.

التشغيل اليدوي من **Actions** بيسمح تختار `patched` (الافتراضي) أو `latest` أو `bundled`. الاختيارين الأخيرين من غير إصلاحات المشروع.

## الخصوصية
لوج Floss المعدّل بيخفي الأرقام وIMSI وIMEI، بس لوج أندرويد نفسه لأ. راجع أي لوج أو صورة قبل ما تنشرها.

## التراجع
احذف الموديول من تطبيق الـ root واعمل ريستارت.

## الترخيص والشكر
Floss IMS من [phhusson/ims](https://github.com/phhusson/ims) وفورك [clangsdorff/ims](https://github.com/clangsdorff/ims)، ترخيص **GPL-2.0** (شوف `LICENSE-FLOSS-IMS`). تعديلاته موجودة كاملة في `patches/`، والـ commit الأساسي في `scripts/build_floss_patched.sh`.

**استخدمه على مسؤوليتك.** متعتمدش عليه في مكالمات الطوارئ من غير ما تجرّب.

---

## English

A **Magisk / KernelSU / APatch** module that brings **VoLTE and Wi-Fi Calling** to phh / TrebleDroid GSIs using a patched Floss IMS.

**Built and tested on:** Samsung Galaxy A05s, PixelOS 16 GSI on a One UI 7 vendor, Vodafone Egypt. Other devices and carriers are untested.

### UT (supplementary services) configuration

On the tested PixelOS 16 GSI, UT Interface availability depends on these CarrierConfig values, which Keeper keeps separate from the general VoLTE switches:

- `carrier_supports_ss_over_ut_bool=true` advertises supplementary services over UT to Android CarrierConfig and allows the framework UT path.
- `carrier_ut_provisioning_required_bool=false` removes the additional provisioning requirement before the UT path is exposed.

**Important:** these flags do not implement XCAP or contact the operator server. Android Framework manages the UT interface and service requests, while Floss IMS (`PhhUt`) still supplies the `ImsUt` and actual XCAP implementation through the existing `floss-ut-xcap.patch` and `floss-ut-gba.patch`. CarrierConfig alone is not a replacement for that implementation.

This release separates the two flags in Keeper's code; it does not add a standalone RRO/CarrierConfig overlay because this project has no verified overlay build/install path for this ROM.

## Status

| Feature | State |
|---|---|
| VoLTE calls | ✅ Working |
| HD voice (AMR-WB), outgoing and incoming | ✅ Working |
| Keypad tones during a call (DTMF) | ✅ Working |
| Wi-Fi Calling (VoWiFi) | ✅ Works well, with no choppy audio |
| Wi-Fi mark during calls | ✅ Shown |
| IMS two-call conference merge | 🧪 Experimental; requires carrier conference-factory support |

### Experimental conference merging

This release advertises IMS conference support to Android and includes a Floss IMS implementation that attempts a 3GPP conference-factory call followed by SIP REFER for the two established audio calls.

**Important:** this is not just a UI toggle. The carrier must expose and accept the `conf-factory.ims.mnc<MNC>.mcc<MCC>.3gppnetwork.org` conference factory and REFER requests. Vodafone Egypt support for this exact path has not yet been verified. If the factory is unavailable or rejects REFER, merge fails and the calls remain separate. Conference participant management and conference event-package parsing are not implemented. Test with ordinary non-emergency calls only.

**Testing after installing a built release:** establish two audio calls (one held, one active), tap Merge, and monitor:
```sh
logcat -b main -b radio -v time | grep -iE 'Merge needs|conf-factory|REFER answered|Merge: conference'
```
A successful Floss log should report `Merge: conference true, 2 of 2 calls moved`. Anything below 2/2 means the network did not move both participants into the conference.

### Components
- **Floss IMS** (`com.langsdorff.flossims`): the IMS/SIP engine, built from source with the patches in `patches/`.
- **VoLTE Keeper** (`com.ahmad.voltekeeper`): a hidden app that applies the carrier config after each boot, watches IMS registration and recovers it.
- **Module scripts:** add the `ims` APN, bind the IMS service to both SIMs and fix call echo.

### Install
1. Download `VolteKeeper-vX.Y.Z.zip` from **Releases**.
2. Flash it in your root manager and reboot.
3. Turn on **Wi-Fi Calling** in the SIM settings if you want VoWiFi.

From `v1.4.18`, updates show up on the modules page of your root manager.

Nothing needs to be enabled in Treble App. An older `langsdorff_flossims` module is disabled automatically.

### Diagnostics
The commands above work as they are. `REGISTERED(WLAN)` means registered over Wi-Fi, `REGISTERED(WWAN)` over mobile.

### Known issues
- The network sometimes refuses a Wi-Fi call (`403 Forbidden`) or the tunnel (`IWLAN_AUTHORIZATION_REJECTED`), especially after a quick reconnect. The cause is unknown. Turn Wi-Fi Calling off for the time being if it happens.
- In airplane mode the tunnel may not come back right away.
- The Wi-Fi mark may not update if a call moves between networks.
- VoWiFi must be enabled on your line by the carrier.

### Building
Every push to `main` builds the module and publishes a **Release** with the zip and the change notes. Before an update, raise `versionName` and `versionCode` in `app/build.gradle.kts` and add a matching section at the top of `CHANGELOG.md`.

### Privacy
The patched Floss log masks numbers, IMSI and IMEI; Android's own log does not. Check any log or screenshot before sharing it.

### Uninstall
Remove the module in your root manager and reboot.

### License and credits
Floss IMS comes from [phhusson/ims](https://github.com/phhusson/ims) and the [clangsdorff/ims](https://github.com/clangsdorff/ims) fork, under **GPL-2.0** (see `LICENSE-FLOSS-IMS`). All changes are in `patches/`.

**Use at your own risk.** Do not rely on it for emergency calls without testing.

## USSD عبر IMS (تجريبي - غير مكتمل)

الإصدار 3.1.1 يضيف تفضيل CarrierConfig `carrier_ussd_method_int=1` (IMS preferred وليس IMS-only)، ويضيف سورس RRO تجريبي لتغيير `config_allow_ussd_over_ims` إلى true. لكن الـ RRO غير مبني أو مثبت، كما أن سورس Floss الحالي لا يحتوي تنفيذ USSD/USSI signaling متحققًا منه. لذلك **الميزة ليست جاهزة للاستخدام بعد**، ولن يمنع هذا الإصدار وحده هبوط المكالمة إلى CS عند إرسال USSD. لا تفعّل الـ overlay قبل إضافة تنفيذ USSI داخل IMS والتحقق من دعم المودم والشبكة.
