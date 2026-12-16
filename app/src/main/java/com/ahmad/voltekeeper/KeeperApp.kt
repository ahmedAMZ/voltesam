package com.ahmad.voltekeeper

import android.app.Application

/**
 * The app is `persistent` (system apps only), so Android starts this process at boot and
 * keeps it alive; starting the engine from here needs no BOOT_COMPLETED receiver.
 */
class KeeperApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Keeper.start(this)
    }
}
