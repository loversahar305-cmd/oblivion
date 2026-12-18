package org.bepass.oblivion

import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.location.provider.ProviderProperties
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock

/**
 * Fake GPS via Android test providers.
 *
 * Works only when Oblivion is selected as the mock location app in
 * Developer options; otherwise addTestProvider throws SecurityException,
 * which is reported back to Flutter as "not_selected".
 *
 * A singleton so the periodic updates keep running while the process is
 * alive, even if the activity is recreated. Updates stop when the user
 * turns Fake GPS off or the process dies.
 */
object MockLocationManager {

    private const val UPDATE_INTERVAL_MS = 5_000L
    private const val ACCURACY_METERS = 5f

    private val handler = Handler(Looper.getMainLooper())
    private var locationManager: LocationManager? = null
    private val activeProviders = mutableListOf<String>()

    @Volatile
    var running: Boolean = false
        private set

    private var latitude: Double = 0.0
    private var longitude: Double = 0.0

    private val ticker = object : Runnable {
        override fun run() {
            if (!running) return
            pushLocation()
            handler.postDelayed(this, UPDATE_INTERVAL_MS)
        }
    }

    /**
     * Starts (or moves) the mock location. Returns null on success, or an
     * error code: "not_selected" or "error:<message>".
     */
    @Synchronized
    fun start(context: Context, lat: Double, lng: Double): String? {
        val manager = context.getSystemService(Context.LOCATION_SERVICE)
            as? LocationManager
            ?: return "error:no LocationManager"
        locationManager = manager
        latitude = lat
        longitude = lng

        val providers = mutableListOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            providers.add(LocationManager.FUSED_PROVIDER)
        }

        var startedAny = false
        var lastError: String? = null
        for (provider in providers) {
            try {
                if (!activeProviders.contains(provider)) {
                    addProvider(manager, provider)
                    activeProviders.add(provider)
                }
                manager.setTestProviderEnabled(provider, true)
                startedAny = true
            } catch (e: SecurityException) {
                lastError = "not_selected"
            } catch (e: IllegalArgumentException) {
                // Provider already exists as a real provider on some
                // devices (notably "fused" pre-31); skip it.
                lastError = "error:${e.message}"
            } catch (e: Exception) {
                lastError = "error:${e.message}"
            }
        }

        if (!startedAny) {
            running = false
            return lastError ?: "error:could not start any provider"
        }

        running = true
        handler.removeCallbacks(ticker)
        pushLocation()
        handler.postDelayed(ticker, UPDATE_INTERVAL_MS)
        return null
    }

    @Synchronized
    fun stop() {
        running = false
        handler.removeCallbacks(ticker)
        val manager = locationManager ?: return
        for (provider in activeProviders.toList()) {
            runCatching { manager.setTestProviderEnabled(provider, false) }
            runCatching { manager.removeTestProvider(provider) }
        }
        activeProviders.clear()
    }

    private fun addProvider(manager: LocationManager, provider: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val properties = ProviderProperties.Builder()
                .setHasAltitudeSupport(true)
                .setHasSpeedSupport(true)
                .setHasBearingSupport(true)
                .setPowerUsage(ProviderProperties.POWER_USAGE_LOW)
                .setAccuracy(ProviderProperties.ACCURACY_FINE)
                .build()
            manager.addTestProvider(provider, properties)
        } else {
            @Suppress("DEPRECATION")
            manager.addTestProvider(
                provider,
                false, // requiresNetwork
                false, // requiresSatellite
                false, // requiresCell
                false, // hasMonetaryCost
                true, // supportsAltitude
                true, // supportsSpeed
                true, // supportsBearing
                1, // powerRequirement: low
                1, // accuracy: fine
            )
        }
    }

    private fun pushLocation() {
        val manager = locationManager ?: return
        for (provider in activeProviders.toList()) {
            val location = Location(provider).apply {
                latitude = this@MockLocationManager.latitude
                longitude = this@MockLocationManager.longitude
                altitude = 0.0
                accuracy = ACCURACY_METERS
                bearing = 0f
                speed = 0f
                time = System.currentTimeMillis()
                elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
            }
            runCatching { manager.setTestProviderLocation(provider, location) }
        }
    }
}
