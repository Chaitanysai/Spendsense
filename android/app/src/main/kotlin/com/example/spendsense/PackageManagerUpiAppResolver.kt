package com.example.spendsense

import android.app.Activity
import android.content.Intent
import android.net.Uri

/**
 * [UpiAppResolver] backed by `PackageManager`, scoped to the hosting Activity so
 * `startActivityForResult` returns to this app.
 *
 * Discovery relies only on the manifest `<queries>` entry for the `upi` scheme;
 * `QUERY_ALL_PACKAGES` is not needed. Two different apps can expose several
 * activities, so packages are deduplicated and fall back to the package name
 * when an activity has no label.
 */
class PackageManagerUpiAppResolver(private val activity: Activity) : UpiAppResolver {

    override fun installedApps(): List<UpiApp> {
        val manager = activity.packageManager
        @Suppress("DEPRECATION")
        val resolved = manager.queryIntentActivities(
            Intent(Intent.ACTION_VIEW, Uri.parse(PROBE_URI)),
            0,
        )
        val byPackage = LinkedHashMap<String, UpiApp>()
        for (info in resolved) {
            val packageName = info.activityInfo?.packageName ?: continue
            if (byPackage.containsKey(packageName)) continue
            val label = runCatching { info.loadLabel(manager).toString().trim() }
                .getOrNull()
                .orEmpty()
            byPackage[packageName] = UpiApp(
                packageName = packageName,
                label = label.ifEmpty { packageName },
            )
        }
        return byPackage.values.toList()
    }

    override fun hasSystemHandler(rawUri: String): Boolean {
        // The chooser's own resolvability check: nothing extra is added to the
        // intent, so it matches exactly what the chooser would be given.
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUri))
        @Suppress("DEPRECATION")
        return activity.packageManager.resolveActivity(intent, 0) != null
    }

    override fun startPayment(rawUri: String, packageName: String?) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUri))
        if (packageName != null) intent.setPackage(packageName)
        activity.startActivityForResult(intent, UpiChannel.REQUEST_CODE)
    }

    private companion object {
        const val PROBE_URI = "upi://pay"
    }
}
