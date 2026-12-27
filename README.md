# VoLTE Keeper

تفعيل VoLTE على **PixelOS 16 GSI (phh / TrebleDroid)** فوق vendor سامسونج One UI 7 (Galaxy A05s، فودافون مصر).
الناتج: **موديول Magisk / KernelSU / APatch** واحد بيثبّت:

| المكوّن | الدور |
|---|---|
| **Floss IMS** (`com.langsdorff.flossims`) كـ priv-app | محرك IMS/SIP الفعلي (فورك من `phhusson/ims`). الـ workflow بيسحب **أحدث إصدار** من `clangsdorff/ims` بعد فحص أمان، ولو فشل بيستخدم v67 المرفق في `prebuilt/`. |
| **VoLTE Keeper** (`com.ahmad.voltekeeper`) كـ priv-app مخفي | يراقب تسجيل IMS على كل خط ويعالجه لو وقع. **مفيش أيقونة** في الـ app drawer. |
| overlay + permissions + `system.prop` | نفس إعدادات موديول Floss الأصلي (`config_use_voip_mode_for_ims` إلخ). |
| `apn-ims.conf` + `service.sh` | يضيف APN اسمه `ims` (IPv6) لفودافون مصر 60202 لو مش موجود (مأخوذ من لوج سامسونج الأصلي). بدونه مفيش شبكة IMS. |
| `service.sh` (root) | يربط خدمة IMS بالخطين (`cmd phone ims set-ims-service`) ويعيد الربط لو عملية `com.android.phone` اتعملها restart. |

## توافق Galaxy A05s / كوالكم (نتيجة البحث)
- الجهاز كوالكم (bengal) **لكن الـ RIL سامسونج** (`SEM_RILJ`/`libsec-ril` في اللوج الأصلي، ومفيش `vendor.qti.ims` ولا `qcril`). لذلك مسار **QTI-IMS** (موديول `khrj/volte-fix` وخاصية `persist.sys.phh.ims.caf`) **مش مناسب** هنا؛ ده بيفترض IMS HAL من كوالكم.
- صفحة A05s في TrebleDroid بتقول صراحةً: لازم **FLOSS IMS** عشان المكالمات والرسائل الواردة، وVoLTE الرسمي مش شغال. فالمسار ده هو الصح.
- شبكة IMS على سامسونج الأصلي بتتطلب عن طريق Android العادي (`NetworkRequest` بقدرة `IMS`) على APN اسمه `ims`؛ يعني الداتا ستاك سليم والناقص هو الـAPN والربط.

## إزاي الـ ROM بيعرف إنه هيستخدم IMS بتاعنا
1. `android.hardware.telephony.ims` feature (ملف في `/system/etc/permissions`).
2. `persist.dbg.volte_avail_ovr` و`persist.dbg.allow_ims_off` (من `system.prop`).
3. ربط الخدمة بالخطين `cmd phone ims set-ims-service ... com.langsdorff.flossims` (بيتعاد بعد أي restart لـ `com.android.phone`).
4. overlay `config_use_voip_mode_for_ims=true` (الـ IMS بيشتغل بوضع صوت VoIP).
5. carrier config على كل SIM (من تطبيق VoLTE Keeper، تحت).

## carrier config لكل الشبكات
مفيش قاعدة بيانات carrier config ينفع تتعدل systemless، فالتطبيق بيطبّق **نفس المفاتيح على أي SIM تتحط** (`carrier_volte_available_bool`=true، `provisioning_required`=false، `gba_required`=false... إلخ) عن طريق `CarrierConfigManager.overrideConfig`، ويعيد التطبيق عند كل reload. وكمان الـAPN: لكل SIM مفيش لها APN من نوع `ims` بيضيف واحد: المؤكد من لوج سامسونج (فودافون مصر: IPv6) أو الافتراضي المعياري `ims` (IPv4v6) لباقي الشبكات (`persist.voltekeeper.generic_apn=0` لإيقافه). الإضافة الافتراضية تخمين معقول مش مؤكد؛ لو غلط، شبكة IMS بتفشل وبترجع المكالمات CS عادي.

## التوافق مع موديول إصلاح المكالمات v5.7
الموديولين مستقلين (id مختلف) ويشتغلوا مع بعض. نفس فكرة v5.4 (استثناء Doze) اتضافت لـ Floss وVoLTE Keeper. **تنبيه:** v5.7 بيرسل بارامترات الصوت (`g_call_sim_slot`/`g_call_state`) عند بداية *أي* مكالمة، وده لمكالمات CS. مكالمة VoLTE عن طريق Floss بتشتغل بوضع VoIP، وممكن البارامترات دي تتعارض معاها. لم أغيّر v5.7. لو أول مكالمة VoLTE طلعت من غير صوت، ابعتلي `callfix.log` وهنضيف شرط (يتخطى v5.7 لما الخط مسجّل VoLTE).

## البناء (كله أوتوماتيك على GitHub)
1. ارفع المشروع كله على repo جديد (فرع `main`).
2. تاب **Actions** ← *Build module* بيشتغل لوحده (أو Run workflow).
3. بعد ما يخلص: **Artifacts ← VolteKeeper-module** ← نزّل الزيب.
4. لو عملت tag بصيغة `v1.0.0` الزيب بيتنشر في **Releases**.

الـ workflow بيعمل: فحص أمان (`scripts/check.py`) ← تثبيت JDK 17 وAndroid SDK وGradle ← بناء التطبيق ← تجميع الموديول. مفيش أي خطوة يدوية.
الافتراضي `flossims = latest`. قبل الاستخدام `scripts/check_floss.py` بيتأكد (بـ aapt2) إن الإصدار الجديد مش بيطلب صلاحية مميّزة خارج الـ whitelist (وده اللي ممكن يعمل bootloop)، ولو فشل بيرجع لـ v67 المرفق. تقدر تختار `bundled` يدوياً.

**ملاحظة:** من إعدادات تطبيق Floss IMS نفسه، الخيارين اللي قلت إنهم بيثبّتوا VoLTE عندك ("Request IMS network" و"Force the presence of 4G Calling setting") لازم تكون ON؛ الموديول مش بيغيّرهم.

## التثبيت
1. ثبّت الزيب من FolkPatch/Magisk ← **Reboot**.
   الموديول بيعطّل موديول `langsdorff_flossims` القديم تلقائياً (لأن نفس الحزمة مرفقة جوّا الموديول الجديد). التعطيل قابل للتراجع: احذف ملف `disable` من مجلده.
2. بعد الريبوت بدقيقة أو اتنين، افحص:

```
su -c 'cat /data/local/tmp/voltekeeper.log'                              # جانب الـ root
su -c 'cat /data/user_de/0/com.ahmad.voltekeeper/files/status.txt'       # حالة كل خط
su -c 'tail -n 60 /data/user_de/0/com.ahmad.voltekeeper/files/keeper.log' # تاريخ الأحداث
logcat -d -s VolteKeeper                                                  # نفس اللوج من logcat
```
`status.txt` بيقول لكل SIM: `REGISTERED` أو `NOT-REGISTERED`، ومنذ إمتى، وفي أي درجة علاج.

## إزاي بيعالج (محافظ عن قصد)
التطبيق **ما بيلمسش** مسار المكالمات ولا الصوت ولا الـ HAL. بيتدخل بس لما:
الخط `NOT-REGISTERED` **و** مفيش مكالمة **و** مش في وضع الطيران **و** في خدمة LTE/NR.

| بعد كام | الإجراء |
|---|---|
| 45 ث | إعادة تطبيق carrier config + تشغيل خيار VoLTE (مرة واحدة لكل SIM، وبعدها بيحترم اختيارك) |
| 150 ث | إطفاء/تشغيل خيار VoLTE (بس لو إنت مفعّله) |
| 300 ث | إيقاف تطبيق Floss IMS (Telephony بيعيد ربطه لوحده) |
| 15 د | إعادة السلم من الأول، بحد أقصى 3 مرات، وبعدها يقف لحد تغيّر الشبكة/الـ SIM/الريبوت |

مستوى التشغيل (`persist.voltekeeper.level`): `0` مراقبة بس (لوج فقط) — `1` + carrier config — `2` السلم كامل (الافتراضي).
```
su -c 'resetprop persist.voltekeeper.level 0'   # مراقبة فقط، من غير أي تدخل
```

## التراجع
احذف الموديول من FolkPatch وأعمل ريبوت. (ولو عايز موديول Floss القديم: احذف ملف `disable` من `/data/adb/modules/langsdorff_flossims/`.)

## حدود معروفة (بصراحة)
- **الكود ما اتجربش على جهاز ولا اتبنى قبل التسليم**؛ البناء الأول يحصل على GitHub. لو فشل، الصق لي لوج Actions.
- ثبات VoLTE نفسه بيعتمد على محرك Floss IMS. التطبيق يعالج الأعراض (تسجيل وقع، عملية متجمدة) ويجمع بيانات؛ مش بيصلح عيوب جوّا المحرك. لو `keeper.log` أظهر نمط معيّن (مثلاً `IMS unregistered code=...`) هنستخدمه لتحديد السبب.
- إضافة APN بتتم لفودافون مصر بس (البيانات الوحيدة المؤكدة من اللوج). لشركة تانية أضف سطر في `module/apn-ims.conf` من لوج سامسونج الأصلي.
- بعد كل ريبوت الموديول بيدوّر على الـ APN بالأمر `content query`؛ لو جهازك أصلاً ضايف الصف يدوياً مش هيضيف تاني.

## الترخيص
Floss IMS مبني على `phhusson/ims` (GPL-2.0)، والملفات الجاهزة في `prebuilt/` منه. كود VoLTE Keeper حر.

## v1.4.2 — إصلاح صيغة `tel:` URI + تمرير رقم الشريحة (`P-Associated-URI`) وإزالة باتش الـ 8 ثواني

- `patches/floss-rfc3966-tel-uri.patch`:
  - ينضّف الرقم باستخدام `PhoneNumberUtils.stripSeparators(phoneNumber).trim()`.
  - للأرقام الدولية اللي بتبدأ بـ `+` يبعت `tel:$dial` من غير `phone-context` (وفق RFC 3966 §5.1.5).
  - للأرقام المحلية يبعت `tel:$dial;phone-context=ims.mnc$mnc.mcc$mcc.3gppnetwork.org`.
- `patches/floss-associated-uri.patch`:
  - يستخرج الـ URIs (`tel:` ثم `sip:`) من هيدر `P-Associated-URI` في رد `REGISTER 200 OK` (مع تنظيف المسافات والأقواس `< >`).
  - يبلّغ نظام Android بها بعد `onRegistered(REGISTRATION_TECH_LTE)` عن طريق `ImsRegistrationImplBase.onSubscriberAssociatedUriChanged(uris)` حتى يتعرف النظام على رقم الشريحة من IMS.
- رقم إصدار Floss المعدّل: `1.0-vk3`.
- تم حذف باتش `patches/floss-invite-timeout.patch` (مهلة الـ 8 ثواني والتحويل التلقائي إلى 3G/CS).
- التوقيع بمفتاح platform الاختباري (نفس مفتاح بناء Floss الأصلي).
- لو بناء النسخة المعدّلة فشل لأي سبب، الـ workflow بيرجع تلقائيًا لـ v67 الجاهز من غير تعديل (المديول بيتبني في كل الأحوال) — شوف سطر `falling back` في لوج الخطوة "Pick the Floss IMS files".
- اختيار المصدر من تشغيل الـ workflow يدويًا: `patched` (الافتراضي) / `latest` / `bundled`.

## إصلاح صدى الصوت (audiofix) — v1.4.0

**المشكلة:** الطرف التاني بيسمع صدى صوته. خيار TrebleApp ← *Use alternate audio policy* بيصلحه لكن بيبوّظ البلوتوث.

**الحل:** بناخد ملف سامسونج `audio_policy_configuration_sec.xml` كله (المجرّب إنه بيشيل الصدى)، ونشيل منه سطر
`bluetooth_audio_policy_configuration.xml` بس، ونضيف ملفات الـ volume لو ناقصة، ونعمل له bind-mount بعد الإقلاع.
لو `audioserver` وقع، أو مسار VoIP ما اتحمّلش، أو A2DP اختفى، بيرجع تلقائيًا للملف الأصلي.

```
# لازم خيار TrebleApp يكون OFF
su -c 'sh /data/adb/modules/voltekeeper/audiofix.sh status'
su -c 'sh /data/adb/modules/voltekeeper/audiofix.sh report'    # /sdcard/audiofix-report.tgz
su -c 'resetprop -p persist.voltekeeper.audiofix off; sh /data/adb/modules/voltekeeper/audiofix.sh revert'
```

**لسه ما اتجربش على الجهاز.**

## v1.4.3 — إضافة دعم VoWiFi (Wi-Fi Calling / IWLAN)

بناءً على اللوج المرفق، روم PixelOS 16 GSI فيه فعلاً `com.google.android.iwlan` و`com.android.telephony.qns` و`persist.dbg.wfc_avail_ovr=1`، لكن مسار `transportType=WLAN` كان واقف على `NOT_REG_SEARCHING` و`mIsIwlanPreferred=false`، بالإضافة إن Floss IMS v67 كان بيثبّت التسجيل على `LTE` فقط.

- `patches/floss-vowifi-iwlan.patch` (إصدار Floss المعدّل: **`1.0-vk4`**):
  - `PhhMmTelFeatureProtected.java`: يفصل صلاحيات `LTE` عن `IWLAN` (`lteCapabilities` و`iwlanCapabilities`) بدل ما يمسح `VOICE` عند التحويل لـ Wi-Fi.
  - `SipHandler.kt`:
    - يكتشف تلقائياً إذا كان اتصال IMS على `IWLAN` (إنترفيس `ipsec*` أو `TRANSPORT_WIFI`) أو `LTE`.
    - يختار `localAddr` بنفس عائلة IP بتاعة `P-CSCF` (IPv4/IPv6) مع تجاهل العناوين غير الصالحة.
    - يبعت `P-Access-Network-Info: IEEE-802.11` وقت التسجيل والمكالمات على `IWLAN`.
    - يعيد التسجيل تلقائياً في `onLinkPropertiesChanged` عند التحويل بين `LTE` و`IWLAN` (ويؤجلها لو فيه مكالمة شغالة).
    - يفضّل 3GPP DNS fallback على العنوان الثابت القديم لو الـ P-CSCF مفقود.
  - `PhhMmTelFeature.kt`: يبلّغ النظام بالتقنية الفعلية (`REGISTRATION_TECH_IWLAN` أو `REGISTRATION_TECH_LTE`).
- **VoLTE Keeper (`Keeper.kt` v1.4.3)**:
  - يضيف مفاتيح CarrierConfig الخاصة بـ VoWiFi وIWLAN (`carrier_wfc_ims_available_bool`, `carrier_wfc_supports_wifi_only_bool`, `editable_wfc_mode_bool`, `editable_wfc_roaming_mode_bool`, `carrier_default_wfc_ims_enabled_bool`, `carrier_default_wfc_ims_mode_int=2`, `iwlan.epdg_address_priority_int_array=[1,2]`, `iwlan.supports_ike_session_multiple_sa_proposals_bool`, `iwlan.supports_child_session_multiple_sa_proposals_bool`).
  - يشغّل خيار Wi-Fi Calling مرة واحدة لكل شريحة (ويحترم اختيارك بعدها). لإيقاف تعديلات VoWiFi: `resetprop persist.voltekeeper.wfc 0`.
  - يعرض نوع التسجيل في `status.txt` واللوج (`REGISTERED(WLAN)` أو `REGISTERED(WWAN)`).
  - يسمح للواتش دوج بالعمل على Wi-Fi (حتى في وضع الطيران) لو VoWiFi مفعّل.
- `module/system.prop`: يضيف `persist.dbg.wfc_avail_ovr=1`.
- `module/service.sh`: يستثني `com.google.android.iwlan` و`com.android.telephony.qns` من Doze ويسجل حالتهم في `voltekeeper.log`.

**أوامر الفحص بعد التثبيت والريبوت:**
```
su -c 'cat /data/local/tmp/voltekeeper.log'
su -c 'cat /data/user_de/0/com.ahmad.voltekeeper/files/status.txt'
su -c 'dumpsys telephony.registry | grep -iE "transportType=WLAN|mIsIwlanPreferred"'
su -c 'logcat -d -b main,radio | grep -iE "PHH SipHandler|PHH MmTelFeature|Iwlan|Qns|VolteKeeper" | tail -n 100'
```
> **ملحوظة لفودافون مصر (60202):** `apn-ims.conf` الحالي `60202|ims|IPV6|IPV6` (مؤكد لـ VoLTE). لو ظهر في لوج `Iwlan` خطأ `INTERNAL_ADDRESS_FAILURE` أو فشل اتصال ePDG، ابعتلي سطور `Iwlan` عشان نضبط بروتوكول/إعدادات IKE الخاصة بها.

## تركيب ملف الصوت وقت الإقلاع (إصلاح ViPER4Android)

الملف بيتركب من `post-fs-data.sh` قبل `audioserver`، من غير restart. ولو `persist.sys.phh.caf.audio_policy=0`
(أثر خيار TrebleApp) الموديول بيمسحها، لأنها بتخلّي TrebleDroid يشيل الملف أثناء الإقلاع ويحصل restart يفصل ViPER.
