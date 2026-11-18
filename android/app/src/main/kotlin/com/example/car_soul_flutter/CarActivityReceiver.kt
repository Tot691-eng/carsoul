package com.example.car_soul_flutter

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.google.android.gms.location.ActivityRecognitionResult
import com.google.android.gms.location.DetectedActivity

/// Принимает события Activity Recognition и отдаёт их во Flutter.
class CarActivityReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!ActivityRecognitionResult.hasResult(intent)) return
        val result = ActivityRecognitionResult.extractResult(intent) ?: return
        val activity = result.mostProbableActivity
        val type = when (activity.type) {
            DetectedActivity.IN_VEHICLE -> "in_vehicle"
            DetectedActivity.ON_BICYCLE -> "on_bicycle"
            DetectedActivity.ON_FOOT,
            DetectedActivity.WALKING,
            DetectedActivity.RUNNING -> "on_foot"
            DetectedActivity.STILL -> "still"
            DetectedActivity.TILTING -> "tilting"
            else -> "unknown"
        }
        MainActivity.deliverActivity(type, activity.confidence)
    }
}
