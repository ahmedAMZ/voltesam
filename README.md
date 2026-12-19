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

## v1.2.0 — تحويل المكالمة للشبكة العادية لو الشبكة ما ردتش (Floss المعدّل)

- المشكلة: لما الرقم اللي بتكلمه مفيهوش VoLTE، الشبكة كانت بتستلم الـ INVITE ومبترجعش أي رد (حتى 100 Trying)، فالمكالمة بتفضل "جاري الاتصال".
- الحل: الـ workflow بيبني Floss IMS v67 من الكود المصدري (`clangsdorff/ims` على commit ثابت) ويطبّق عليه `patches/floss-invite-timeout.patch`: لو مفيش أي رد على الـ INVITE خلال 8 ثواني، يبعت CANCEL ويبلّغ Android بـ `CODE_LOCAL_CALL_CS_RETRY_REQUIRED` فالمكالمة تتعمل تلقائيًا على الشبكة العادية (CS).
- التوقيع بمفتاح platform الاختباري (نفس مفتاح بناء Floss الأصلي).
- لو بناء النسخة المعدّلة فشل لأي سبب، الـ workflow بيرجع تلقائيًا لـ v67 الجاهز من غير تعديل (المديول بيتبني في كل الأحوال) — شوف سطر `falling back` في لوج الخطوة "Pick the Floss IMS files".
- اختيار المصدر من تشغيل الـ workflow يدويًا: `patched` (الافتراضي) / `latest` / `bundled`.
- ملاحظة صريحة: ده بيعالج التعليق، مش سبب صمت الشبكة نفسه، ولسه ماتجربش على الجهاز.

## إصلاح صدى الصوت بدون ما البلوتوث يبوظ (audiofix) — جديد في v1.3.0

**المشكلة:** الطرف التاني بيسمع صدى صوته. خيار TrebleApp ← Samsung ← *Use alternate audio policy* بيصلحه لكن بيبوّظ البلوتوث.

**اللي اتحلل (من TrebleApp.apk + سكربت الـ GSI):**
1. الخيار بيكتب خاصية واحدة بس: `persist.sys.phh.caf.audio_policy`.
2. الـ GSI عنده trigger في `vndk.rc` بيشغّل `phh-prop-handler.sh`، وهو بيعمل: `umount /vendor/etc/audio` ثم
   **bind-mount** لملف `/vendor/etc/audio_policy_configuration_sec.xml` (سياسة صوت سامسونج الأصلية) فوق
   `/vendor/etc/audio_policy_configuration.xml`، وبعدين يعيد تشغيل `audioserver` وHAL الصوت.
3. Floss IMS بيسجّل بـ `AudioSource.VOICE_COMMUNICATION` ويشغّل بـ `STREAM_VOICE_CALL` (وضع VoIP). الإلغاء الفعلي للصدى بيعتمد
   على مسارات VoIP في سياسة سامسونج (`_sec`)، والسياسة الافتراضية مفيهاش المسارات دي.
4. نفس ملف `_sec` فيه جزء البلوتوث/A2DP الخاص بسامسونج، وده مش بيناسب ستاك البلوتوث في أندرويد 16 → الميديا بتروح للسماعة الخارجية.

**الحل:** `module/audiofix.sh` + `module/audiofix-merge.awk` — بدل ما نبدّل الملف كله، بنبني ملف **مدموج**:
الهيكل هو السياسة الافتراضية (البلوتوث/A2DP/USB زي ما هم) + بنضيف من `_sec` بس mixPorts/devicePorts/routes اللي مش بلوتوث
(وأي حاجة اسمها فيها bluetooth/a2dp/sco/hearing/le_audio مش بتتاخد أبدًا).
بعد التطبيق بيتأكد إن `audioserver` ثابت وإن السياسة شايفة السماعات، ولو لأ **بيرجّع تلقائيًا** ويسجّل الفشل (`$WORK/bad`) عشان مايكررش.

**الاستخدام:**
```
# 1) اقفل خيار TrebleApp (Use alternate audio policy) — لازم يكون OFF
# 2) ثبّت الموديول وأعمل ريبوت. بعد ~1 دقيقة:
su -c 'sh /data/adb/modules/voltekeeper/audiofix.sh status'
su -c 'tail -n 20 /data/local/tmp/voltekeeper.log'
# تقرير تفصيلي (ابعته لي لو الصدى لسه موجود): /sdcard/audiofix-report.tgz
su -c 'sh /data/adb/modules/voltekeeper/audiofix.sh report'
# تعطيل/تراجع:
su -c 'resetprop -p persist.voltekeeper.audiofix off; sh /data/adb/modules/voltekeeper/audiofix.sh revert'
```
`persist.voltekeeper.audiofix` = `apply` (الافتراضي) أو `report` (تقرير بس من غير تغيير) أو `off`.

**حدود صريحة:**
- **ما اتجربش على جهازك.** الدمج اتختبر على ملفات تجريبية بشكل سامسونج (`scripts/test_audiofix.sh`)، مش على ملفات A05s الحقيقية.
  لو مفيش فرق "إضافي" بين الملفين (الفرق في `flags` مثلًا) هيطلع `no additive differences` ومش هيغيّر حاجة،
  ووقتها `report` بيجمّع الملفين والفرق عشان نكتب تعديل مخصوص.
- لو الصدى مصدره مسار مش في السياسة (مثلًا تأثير AEC في `audio_effects.xml`)، الدمج مش هيصلحه — التقرير بيشمل ملفات الـ effects.
- مكالمات سماعة البلوتوث (SCO) في وضع VoIP مش داخلة في الدمج عن قصد، عشان نحمي البلوتوث.

### تحديث v1.3.2 (بعد تقرير جهاز A05s)
- التقرير أثبت إن فرق `_sec` الحقيقي كبير (11 mixPort و10 devicePort و8 routes). المحاولة الأولى استوردت **كل حاجة**
  (USB وFM وTelephony وcompressed-offload…) وفشل فحص السلامة فرجّع.
- الصدى بيتحل بمسارين بس: `voip-rx` (AUDIO_OUTPUT_FLAG_VOIP_RX) و`voip-tx` (AUDIO_INPUT_FLAG_VOIP_TX)؛ الـ HAL بيدخل بيهم
  في usecase الـ VoIP. فالإصدار ده **بيستورد بس الأسماء اللي فيها `voip`** + routes اللازمة (3 routes اتوسّعت + route للـ voip-tx).
  `persist.voltekeeper.audiofix.only` بيغيّر الفلتر (الافتراضي `voip`).
- `_sec` بيضم ملف البلوتوث الخاص بسامسونج (`bluetooth_audio_policy_configuration.xml` + a2dpsink) وبيعلن `halVersion="2.0"` للـ primary
  (الافتراضي 3.0) — ده على الأرجح سبب مشكلة البلوتوث، ومش بنستورده.
- لو لسه "unhealthy" هتلاقي السبب في اللوج + `fail_logcat.txt` في التقرير.

### تحديث v1.3.3 (بعد tombstones من A05s)
- السبب الحقيقي لانهيار `audioserver` (`Error frame size was 0 but must be greater than zero` في `AudioStreamOut::open`): ملف السياسة الأساسي **format 7.0** (القوايم بمسافات) بينما `_sec` **format 1.0** (فواصل `,` و`|`). الدمج القديم كان بينسخ `samplingRates="8000,16000,32000,48000"` حرفياً جوّا ملف 7.0 فالـ parser بيقرأها غلط.
- `audiofix-merge.awk` بيكتشف إصدار الـ BASE وبيحوّل `samplingRates` و`channelMasks` و`flags` للمسافات لما يكون 7.0. اتضاف اختبار في `scripts/test_audiofix.sh`.
- ده تفسير مرجّح مش مؤكد على الجهاز: لو لسه فيه crash، جرّب `persist.voltekeeper.audiofix.only voip-tx` (بيستورد مسار المايك بس، ومفيش output بيتفتح وقت الإقلاع).
