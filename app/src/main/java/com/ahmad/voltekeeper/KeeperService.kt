package com.ahmad.voltekeeper

import android.app.Service
import android.content.Intent
import android.os.IBinder

/** Only a second way to start the engine (the module runs `am start-service` at boot). */
class KeeperService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Keeper.start(this)
        return START_STICKY
    }
}
