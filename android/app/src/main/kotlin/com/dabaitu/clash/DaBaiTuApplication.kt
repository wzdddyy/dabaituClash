package com.dabaitu.clash

import android.app.Application
import android.content.Context
import com.dabaitu.clash.common.GlobalState

class DaBaiTuApplication : Application() {
    override fun attachBaseContext(base: Context?) {
        super.attachBaseContext(base)
        GlobalState.init(this)
    }

    override fun onCreate() {
        super.onCreate()
        UsageCollector.launch()
    }
}
