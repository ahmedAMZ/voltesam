#!/system/bin/sh
# Magisk / KernelSU / APatch module installer (sourced by the standard update-binary).

ui_print "- VoLTE Keeper"
if [ "$API" -lt 33 ]; then
  abort "! Android 13 or newer is required (found API $API)"
fi

ui_print "- Device: $(getprop ro.product.vendor.model) / platform $(getprop ro.board.platform) / hw $(getprop ro.hardware)"
case "$(getprop ro.board.platform)" in
  bengal|holi|*sm4375*) ;;
  *) ui_print "! Not the Galaxy A05s (Qualcomm bengal). Installing anyway; the IMS PDN/APN logic is generic." ;;
esac

# FlossIms is bundled here with the same package name: the old stand-alone module must not
# also be active. Disable (not delete) it; remove its 'disable' file to bring it back.
for m in langsdorff_flossims; do
  if [ -d "/data/adb/modules/$m" ]; then
    touch "/data/adb/modules/$m/disable"
    ui_print "- Disabled the old module '$m' (reversible)"
  fi
done

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/audiofix.sh" 0 0 0755
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
rm -f /data/adb/voltekeeper/audiofix/tries
if [ -f /vendor/etc/audio_policy_configuration_sec.xml ]; then
  ui_print "- Samsung _sec audio policy found: echo fix will use it without its Bluetooth module."
  ui_print "  TrebleApp > Samsung > 'Use alternate audio policy' must be OFF."
else
  ui_print "! No audio_policy_configuration_sec.xml in /vendor/etc: echo fix will only write a report."
fi
ui_print "- Done. Reboot, then see /data/local/tmp/voltekeeper.log"
