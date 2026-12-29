# Framework resource overlay source (NOT BUILT / NOT INSTALLED)

This source-only Runtime Resource Overlay targets `android` and changes
`config_allow_ussd_over_ims` to `true`. Android 16 AOSP checks this resource before
consulting `carrier_ussd_method_int`; without it, the framework rejects IMS USSD.

**Do not install this overlay yet.** This project ZIP does not contain a compiled or
signed overlay APK, and the exact PixelOS 16 framework overlay policy/targetName must
be verified against the installed build. More importantly, the current bundled Floss IMS
source has no verified USSD signaling implementation. Enabling the resource alone can
route USSD into an IMS service that cannot handle it.

A complete implementation still requires a supported IMS USSD path in the Floss IMS
service (send request, receive NOTIFY/REQUEST, send user response, cancel) and modem/network
validation while a VoLTE call is active. The CarrierConfig policy is set to IMS-preferred
(value 1), never IMS-only (value 3), to avoid disabling CS fallback.
