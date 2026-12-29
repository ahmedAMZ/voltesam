package com.ahmad.voltekeeper

import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.HandlerThread
import android.os.PersistableBundle
import android.os.SystemClock
import android.provider.Settings
import android.telephony.CarrierConfigManager
import android.telephony.ServiceState
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.telephony.ims.ImsManager
import android.telephony.ims.ImsMmTelManager
import android.telephony.ims.ImsReasonInfo
import android.telephony.ims.RegistrationManager
import java.util.concurrent.Executor

/**
 * Engine: watches IMS (VoLTE & VoWiFi) registration on every active SIM and repairs it, conservatively.
 *
 * What it does NOT do: it never touches the call path, audio, or the radio HAL.
 * It never acts while a call is in progress, nor offline without LTE/NR/Wi-Fi calling.
 *
 * Levels (system property persist.voltekeeper.level, read on every tick):
 *   0 = observe only (log + status file)
 *   1 = + carrier-config overrides and VoLTE/VoWiFi on once per SIM
 *   2 = + recovery ladder (default)
 *
 * VoWiFi toggle (persist.voltekeeper.wfc, default 1): set to 0 to disable WFC overrides.
 */
class Keeper private constructor(private val app: Context) {

    companion object {
        const val IMS_PKG = "com.langsdorff.flossims"
        private const val TICK_MS = 30_000L
        private const val CFG_THROTTLE_MS = 60_000L

        // Recovery ladder: how long the SIM must have been unregistered (while eligible).
        private const val RUNG1_MS = 45_000L
        private const val RUNG2_MS = 150_000L
        private const val RUNG3_MS = 300_000L
        private const val RESTART_LADDER_MS = 900_000L
        private const val MAX_LADDERS = 3

        private const val WFC_MODE_WIFI_PREFERRED = 2
        private const val EPDG_ADDRESS_PLMN = 1
        private const val EPDG_ADDRESS_PCO = 2
        // AOSP CarrierConfigManager.USSD_OVER_IMS_PREFERRED (value 1).
        private const val USSD_OVER_IMS_PREFERRED = 1

        private val CFG_TRUE = arrayOf(
            "carrier_volte_available_bool",
            "carrier_volte_provisioned_bool",
            "editable_enhanced_4g_lte_bool",
            "enhanced_4g_lte_on_by_default_bool",
        )
        // UT is deliberately kept separate from the general VoLTE carrier settings.
        // These two flags expose/allow the framework UT path on this GSI; they do NOT
        // implement XCAP. Floss IMS (PhhUt) remains the ImsUt/XCAP provider.
        private val UT_CFG_TRUE = arrayOf("carrier_supports_ss_over_ut_bool")
        private val UT_CFG_FALSE = arrayOf("carrier_ut_provisioning_required_bool")
        // Floss IMS implements two-party network conference through the 3GPP conference
        // factory + SIP REFER. Do not enable conference participant management/event packages:
        // that functionality is not implemented by this Floss patch.
        private val IMS_CONFERENCE_CFG_TRUE = arrayOf(
            "support_ims_conference_call_bool",
            "support_conference_call_bool"
        )
        private val IMS_CONFERENCE_CFG_FALSE = arrayOf(
            "support_manage_ims_conference_call_bool",
            "support_ims_conference_event_package_bool",
            "support_add_conference_participants_bool"
        )
        private val CFG_FALSE = arrayOf(
            "carrier_volte_provisioning_required_bool",
            "carrier_ims_gba_required_bool",
            "hide_enhanced_4g_lte_bool"
        )
        private val WFC_CFG_TRUE = arrayOf(
            "carrier_wfc_ims_available_bool",
            "carrier_wfc_supports_wifi_only_bool",
            "editable_wfc_mode_bool",
            "editable_wfc_roaming_mode_bool",
            "carrier_default_wfc_ims_enabled_bool",
            "carrier_default_wfc_ims_roaming_enabled_bool",
            "iwlan.supports_ike_session_multiple_sa_proposals_bool",
            "iwlan.supports_child_session_multiple_sa_proposals_bool"
        )

        @Volatile
        private var inst: Keeper? = null

        fun start(ctx: Context) {
            synchronized(Keeper::class.java) {
                if (inst == null) {
                    val k = Keeper(ctx.applicationContext)
                    inst = k
                    k.begin()
                }
            }
        }
    }

    private class SubState(val subId: Int, val slot: Int) {
        var registered = false
        var transport = ""
        var cb: RegistrationManager.RegistrationCallback? = null
        var since = SystemClock.elapsedRealtime()
        var rung = 0
        var ladders = 0
        var lastReason = ""
    }

    private val thread = HandlerThread("VolteKeeper").also { it.start() }
    private val handler = Handler(thread.looper)
    private val executor = Executor { r -> safe { r.run() } }
    private var listenerOk = false
    private val subs = HashMap<Int, SubState>()
    private val lastCfg = HashMap<Int, Long>()
    private val prefs by lazy {
        app.createDeviceProtectedStorageContext().getSharedPreferences("keeper", Context.MODE_PRIVATE)
    }

    private val subListener = object : SubscriptionManager.OnSubscriptionsChangedListener() {
        override fun onSubscriptionsChanged() {
            safe { syncSubs() }
        }
    }

    private val cfgReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            safe { applyConfigAll("carrier config changed") }
        }
    }

    // ---------------------------------------------------------------- lifecycle

    private fun begin() {
        Klog.init(app)
        Klog.i("engine created (pid ${android.os.Process.myPid()})")
        safe { waitForBoot() }
    }

    /** Runs on the engine thread; an exception is logged instead of killing the process. */
    private fun safe(r: () -> Unit) {
        handler.post {
            try {
                r()
            } catch (t: Throwable) {
                Klog.i("error: $t")
            }
        }
    }

    private fun waitForBoot() {
        if (prop("sys.boot_completed", "0") != "1") {
            handler.postDelayed({ safe { waitForBoot() } }, 5_000L)
            return
        }
        // Give telephony and the IMS service time to come up first.
        handler.postDelayed({ safe { ready() } }, 8_000L)
    }

    private fun ready() {
        Klog.i("boot completed, level=${level()}")
        attachListener()
        try {
            // Protected system broadcast sent by com.android.phone: only the system can send it,
            // so the receiver must be EXPORTED to get it from another uid.
            app.registerReceiver(
                cfgReceiver,
                IntentFilter("android.telephony.action.CARRIER_CONFIG_CHANGED"),
                null,
                handler,
                Context.RECEIVER_EXPORTED
            )
        } catch (t: Throwable) {
            Klog.i("carrier-config receiver failed: $t")
        }
        syncSubs()
        handler.postDelayed({ safe { tick() } }, TICK_MS)
    }

    private fun attachListener() {
        if (listenerOk) return
        try {
            val sm = app.getSystemService(SubscriptionManager::class.java)
            sm.addOnSubscriptionsChangedListener(executor, subListener)
            listenerOk = true
        } catch (t: Throwable) {
            // e.g. the phone permission is not granted yet: retried on every tick
            Klog.i("subscription listener not attached yet: ${rootCause(t)}")
        }
    }

    // ---------------------------------------------------------------- subscriptions

    private fun syncSubs() {
        var list: List<android.telephony.SubscriptionInfo> = emptyList()
        try {
            val l = app.getSystemService(SubscriptionManager::class.java).activeSubscriptionInfoList
            if (l != null) list = l
        } catch (t: Throwable) {
            Klog.i("cannot read subscriptions: $t")
        }

        val live = HashSet<Int>()
        val added = ArrayList<SubState>()
        for (info in list) {
            live.add(info.subscriptionId)
            if (!subs.containsKey(info.subscriptionId)) {
                val st = SubState(info.subscriptionId, info.simSlotIndex)
                subs[info.subscriptionId] = st
                added.add(st)
                Klog.i("sub ${st.subId} (slot ${st.slot}) added")
            }
        }
        val gone = subs.keys.filter { !live.contains(it) }
        for (id in gone) {
            val st = subs.remove(id) ?: continue
            unregister(st)
            Klog.i("sub $id removed")
        }
        for (st in subs.values) {
            if (st.cb == null) register(st)
        }
        if (level() >= 1) {
            for (st in added) {
                applyConfig(st.subId, "new subscription")
                enableVolteOnce(st)
                enableWfcOnce(st)
            }
        }
        writeStatus()
    }

    // ---------------------------------------------------------------- IMS registration callback

    private inner class RegCb(val st: SubState) : RegistrationManager.RegistrationCallback() {
        override fun onRegistered(imsTransportType: Int) {
            st.registered = true
            st.transport = transportName(imsTransportType)
            st.since = SystemClock.elapsedRealtime()
            st.rung = 0
            st.ladders = 0
            Klog.i("sub ${st.subId} IMS REGISTERED (${st.transport})")
            writeStatus()
        }

        override fun onRegistering(imsTransportType: Int) {
            Klog.i("sub ${st.subId} IMS registering (${transportName(imsTransportType)})")
        }

        override fun onUnregistered(info: ImsReasonInfo) {
            val was = st.registered
            st.registered = false
            st.transport = ""
            if (was) st.since = SystemClock.elapsedRealtime()
            st.lastReason = "code=${info.code} msg=${info.extraMessage}"
            Klog.i("sub ${st.subId} IMS unregistered ${st.lastReason}")
            writeStatus()
        }

        override fun onTechnologyChangeFailed(imsTransportType: Int, info: ImsReasonInfo) {
            Klog.i("sub ${st.subId} IMS technology change failed (${transportName(imsTransportType)}) code=${info.code}")
        }
    }

    private fun register(st: SubState) {
        try {
            val cb = RegCb(st)
            mmTel(st.subId)
                .registerImsRegistrationCallback(executor, cb)
            st.cb = cb
            Klog.i("sub ${st.subId} registration callback attached")
        } catch (t: Throwable) {
            // Normal while the IMS service is not bound yet: retried on every tick.
            st.cb = null
            Klog.i("sub ${st.subId} cannot attach callback yet: ${t.javaClass.simpleName}: ${t.message}")
        }
    }

    private fun unregister(st: SubState) {
        val cb = st.cb ?: return
        try {
            mmTel(st.subId).unregisterImsRegistrationCallback(cb)
        } catch (t: Throwable) {
            // ignore
        }
        st.cb = null
    }

    // ---------------------------------------------------------------- periodic watchdog

    private fun tick() {
        try {
            if (!listenerOk) attachListener()
            if (subs.isEmpty()) syncSubs()
            for (st in subs.values) {
                if (st.cb == null) register(st)
                if (st.registered || st.cb == null) continue
                if (level() < 2) continue
                if (!eligible(st)) {
                    // Not a registration problem we can fix (no LTE, call, airplane...): do not count it.
                    st.since = SystemClock.elapsedRealtime()
                    continue
                }
                climb(st)
            }
            writeStatus()
        } catch (t: Throwable) {
            Klog.i("tick error: $t")
        }
        handler.postDelayed({ safe { tick() } }, TICK_MS)
    }

    private fun climb(st: SubState) {
        val down = SystemClock.elapsedRealtime() - st.since
        if (st.rung >= 3) {
            if (down >= RESTART_LADDER_MS && st.ladders < MAX_LADDERS) {
                st.ladders++
                st.rung = 0
                st.since = SystemClock.elapsedRealtime()
                Klog.i("sub ${st.subId} still unregistered, restarting the ladder (#${st.ladders})")
            }
            return
        }
        if (st.rung < 1 && down >= RUNG1_MS) {
            st.rung = 1
            Klog.i("sub ${st.subId} rung 1: re-apply carrier config + VoLTE/VoWiFi settings")
            lastCfg.remove(st.subId)
            applyConfig(st.subId)
            enableVolteOnce(st)
            enableWfcOnce(st)
        } else if (st.rung < 2 && down >= RUNG2_MS) {
            st.rung = 2
            Klog.i("sub ${st.subId} rung 2: toggle the VoLTE setting")
            toggleVolte(st)
        } else if (st.rung < 3 && down >= RUNG3_MS) {
            st.rung = 3
            Klog.i("sub ${st.subId} rung 3: restart the IMS app ($IMS_PKG)")
            forceStopIms()
        }
    }

    /** True only when a registration failure is really something to fix. */
    private fun eligible(st: SubState): Boolean {
        try {
            val base = app.getSystemService(TelephonyManager::class.java)
            if (base.callState != TelephonyManager.CALL_STATE_IDLE) return false
            val tm = base.createForSubscriptionId(st.subId)
            if (tm.simState != TelephonyManager.SIM_STATE_READY) return false

            val wifiReady = wfcEnabled() && isWifiConnected() && isWfcSettingOn(st.subId)
            if (Settings.Global.getInt(app.contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0) != 0) {
                return wifiReady
            }
            if (wifiReady) return true
            if (tm.serviceState?.state != ServiceState.STATE_IN_SERVICE) return false
            val dt = tm.dataNetworkType
            return dt == TelephonyManager.NETWORK_TYPE_LTE ||
                dt == 19 || // LTE_CA (hidden constant)
                dt == TelephonyManager.NETWORK_TYPE_NR ||
                dt == 18 // NETWORK_TYPE_IWLAN
        } catch (t: Throwable) {
            return false
        }
    }

    // ---------------------------------------------------------------- actions (all best-effort)

    private fun applyConfigAll(why: String) {
        if (level() < 1) return
        for (st in subs.values) applyConfig(st.subId, why)
    }

    private fun applyConfig(subId: Int, why: String = "") {
        val now = SystemClock.elapsedRealtime()
        val last = lastCfg[subId]
        // overrideConfig itself triggers CARRIER_CONFIG_CHANGED: throttle to avoid a loop.
        if (last != null && now - last < CFG_THROTTLE_MS) return
        lastCfg[subId] = now
        try {
            val ccm = app.getSystemService(CarrierConfigManager::class.java) ?: return
            val b = PersistableBundle()
            for (k in CFG_TRUE) b.putBoolean(k, true)
            for (k in CFG_FALSE) b.putBoolean(k, false)
            applyUtConfig(b)
            // Experimental AOSP USSD-over-IMS routing preference. This does NOT
            // enable the framework resource gate config_allow_ussd_over_ims;
            // that requires a ROM framework overlay and verified IMS USSD support.
            b.putInt("carrier_ussd_method_int", USSD_OVER_IMS_PREFERRED)
            for (key in IMS_CONFERENCE_CFG_TRUE) b.putBoolean(key, true)
            for (key in IMS_CONFERENCE_CFG_FALSE) b.putBoolean(key, false)
            val wfcOn = wfcEnabled()
            if (wfcOn) {
                for (k in WFC_CFG_TRUE) b.putBoolean(k, true)
                b.putInt("carrier_default_wfc_ims_mode_int", WFC_MODE_WIFI_PREFERRED)
                b.putInt("carrier_default_wfc_ims_roaming_mode_int", WFC_MODE_WIFI_PREFERRED)
                b.putIntArray("iwlan.epdg_address_priority_int_array", intArrayOf(EPDG_ADDRESS_PLMN, EPDG_ADDRESS_PCO))
            }
            val m = CarrierConfigManager::class.java.getMethod(
                "overrideConfig", Int::class.javaPrimitiveType, PersistableBundle::class.java
            )
            m.invoke(ccm, subId, b)
            Klog.i("sub $subId carrier config override applied (wfc=$wfcOn, USSD route=IMS-preferred policy only; framework gate/backend required, IMS conference=advertised; network support required${if (why.isEmpty()) "" else ", $why"})")
        } catch (t: Throwable) {
            Klog.i("sub $subId carrier config override failed: ${rootCause(t)}")
        }
    }

    /**
     * Advertises UT support to Android's telephony framework on this GSI.
     * The framework owns the UT interface and request lifecycle, while Floss IMS
     * supplies the actual ImsUt/XCAP implementation. Keep these policy flags
     * separate from the generic VoLTE switches so they cannot be mistaken for
     * an XCAP implementation or silently removed during unrelated config edits.
     */
    private fun applyUtConfig(bundle: PersistableBundle) {
        for (key in UT_CFG_TRUE) bundle.putBoolean(key, true)
        for (key in UT_CFG_FALSE) bundle.putBoolean(key, false)
    }

    /** Turns "VoLTE / Enhanced 4G LTE" on once per SIM, and then respects the user's choice. */
    private fun enableVolteOnce(st: SubState) {
        if (level() < 1) return
        val key = "enabled_${st.subId}"
        val force = prop("persist.voltekeeper.force", "0") == "1"
        try {
            if (prefs.getBoolean(key, false) && !force) return
            val mm = mmTel(st.subId)
            val on = try {
                mm.isAdvancedCallingSettingEnabled
            } catch (t: Throwable) {
                false
            }
            if (!on) {
                setAdvancedCalling(mm, true)
                Klog.i("sub ${st.subId} VoLTE setting switched on")
            }
            prefs.edit().putBoolean(key, true).apply()
        } catch (t: Throwable) {
            Klog.i("sub ${st.subId} cannot switch VoLTE on: ${rootCause(t)}")
        }
    }

    /** Turns "Wi-Fi Calling" on once per SIM, and then respects the user's choice. */
    private fun enableWfcOnce(st: SubState) {
        if (level() < 1 || !wfcEnabled()) return
        val key = "wfc_enabled_${st.subId}"
        val force = prop("persist.voltekeeper.force", "0") == "1"
        try {
            if (prefs.getBoolean(key, false) && !force) return
            val mm = mmTel(st.subId)
            val on = isWfcSettingOn(st.subId)
            if (!on) {
                setVoWiFiSetting(mm, true)
                Klog.i("sub ${st.subId} VoWiFi setting switched on")
            }
            prefs.edit().putBoolean(key, true).apply()
        } catch (t: Throwable) {
            Klog.i("sub ${st.subId} cannot switch VoWiFi on: ${rootCause(t)}")
        }
    }

    private fun isWfcSettingOn(subId: Int): Boolean = try {
        val mm = mmTel(subId)
        val m = mm.javaClass.getMethod("isVoWiFiSettingEnabled")
        (m.invoke(mm) as? Boolean) ?: false
    } catch (t: Throwable) {
        false
    }

    private fun setVoWiFiSetting(mm: ImsMmTelManager, enabled: Boolean) {
        val m = mm.javaClass.getMethod("setVoWiFiSettingEnabled", Boolean::class.javaPrimitiveType)
        m.invoke(mm, enabled)
    }

    private fun isWifiConnected(): Boolean = try {
        val cm = app.getSystemService(ConnectivityManager::class.java)
        val net = cm?.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(net) ?: return false
        caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    } catch (t: Throwable) {
        false
    }

    private fun toggleVolte(st: SubState) {
        try {
            val mm = mmTel(st.subId)
            val on = try {
                mm.isAdvancedCallingSettingEnabled
            } catch (t: Throwable) {
                false
            }
            if (!on) {
                Klog.i("sub ${st.subId} VoLTE is off by the user's choice: not toggling")
                return
            }
            setAdvancedCalling(mm, false)
            handler.postDelayed({
                try {
                    setAdvancedCalling(mmTel(st.subId), true)
                    Klog.i("sub ${st.subId} VoLTE setting back on")
                } catch (t: Throwable) {
                    Klog.i("sub ${st.subId} cannot switch VoLTE back on: ${rootCause(t)}")
                }
            }, 3_000L)
        } catch (t: Throwable) {
            Klog.i("sub ${st.subId} toggle failed: ${rootCause(t)}")
        }
    }

    private fun setAdvancedCalling(mm: ImsMmTelManager, enabled: Boolean) {
        val m = mm.javaClass.getMethod("setAdvancedCallingSettingEnabled", Boolean::class.javaPrimitiveType)
        m.invoke(mm, enabled)
    }

    private fun forceStopIms() {
        try {
            val am = app.getSystemService(ActivityManager::class.java)
            val m = am.javaClass.getMethod("forceStopPackage", String::class.java)
            m.invoke(am, IMS_PKG)
            Klog.i("IMS app stopped; Telephony rebinds it on its own")
        } catch (t: Throwable) {
            Klog.i("force-stop failed: ${rootCause(t)}")
        }
    }

    // ---------------------------------------------------------------- helpers

    private fun mmTel(subId: Int): ImsMmTelManager =
        app.getSystemService(ImsManager::class.java).getImsMmTelManager(subId)

    private fun level(): Int = prop("persist.voltekeeper.level", "2").toIntOrNull() ?: 2

    private fun wfcEnabled(): Boolean = prop("persist.voltekeeper.wfc", "1") != "0"

    private fun transportName(type: Int): String = when (type) {
        1 -> "WWAN"
        2 -> "WLAN"
        else -> "type=$type"
    }

    private fun prop(key: String, def: String): String {
        return try {
            val c = Class.forName("android.os.SystemProperties")
            val m = c.getMethod("get", String::class.java, String::class.java)
            (m.invoke(null, key, def) as? String) ?: def
        } catch (t: Throwable) {
            def
        }
    }

    private fun rootCause(t: Throwable): String {
        var c: Throwable = t
        while (c.cause != null && c.cause !== c) c = c.cause!!
        return "${c.javaClass.simpleName}: ${c.message}"
    }

    private fun writeStatus() {
        try {
            val sb = StringBuilder()
            sb.append("level=").append(level()).append(" wfc=").append(wfcEnabled()).append('\n')
            for (st in subs.values) {
                val ageS = (SystemClock.elapsedRealtime() - st.since) / 1000
                val state = if (st.registered) {
                    if (st.transport.isNotEmpty()) "REGISTERED(${st.transport})" else "REGISTERED"
                } else {
                    "NOT-REGISTERED"
                }
                sb.append("sub ").append(st.subId).append(" slot ").append(st.slot)
                    .append(' ').append(state)
                    .append(" for ").append(ageS).append("s")
                    .append(" rung=").append(st.rung)
                    .append(" ladders=").append(st.ladders)
                    .append(" callback=").append(if (st.cb != null) "yes" else "no")
                    .append(" last=").append(st.lastReason)
                    .append('\n')
            }
            Klog.statusFile(app).writeText(sb.toString())
        } catch (t: Throwable) {
            // ignore
        }
    }
}
