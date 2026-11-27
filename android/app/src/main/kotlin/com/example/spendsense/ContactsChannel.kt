package com.example.spendsense

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * On-demand contact lookup for the voice-payment recipient step.
 *
 * Privacy rules:
 *  - one method, `searchContacts`, that filters by display name inside the
 *    Contacts Provider; there is no "list all" call;
 *  - results are capped (contacts and phones per contact);
 *  - only id, display name and phone numbers are returned;
 *  - nothing is stored, logged or sent anywhere, and exception messages are
 *    never passed back to Dart because they could contain contact data.
 *
 * A phone number is not a UPI ID; this class never derives or returns a VPA.
 */
class ContactsChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "searchContacts" -> handleSearch(call.argument<String>("query"),
                    call.argument<Int>("maxResults"),
                    call.argument<Int>("maxPhones"),
                    result)
                else -> result.notImplemented()
            }
        }
    }

    private fun handleSearch(
        query: String?,
        maxResultsArg: Int?,
        maxPhonesArg: Int?,
        result: MethodChannel.Result,
    ) {
        val trimmed = query?.trim()
        if (trimmed.isNullOrEmpty() || trimmed.length > MAX_QUERY_LENGTH) {
            result.error("bad_args", "Invalid query", null)
            return
        }
        if (context.checkSelfPermission(Manifest.permission.READ_CONTACTS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            result.error("permission_denied", "READ_CONTACTS not granted", null)
            return
        }
        val maxResults = (maxResultsArg ?: DEFAULT_MAX_RESULTS).coerceIn(1, HARD_MAX_RESULTS)
        val maxPhones = (maxPhonesArg ?: DEFAULT_MAX_PHONES).coerceIn(1, HARD_MAX_PHONES)

        executor.execute {
            try {
                val rows = search(trimmed, maxResults, maxPhones)
                main.post { result.success(rows) }
            } catch (e: SecurityException) {
                main.post { result.error("permission_denied", "READ_CONTACTS revoked", null) }
            } catch (e: Exception) {
                main.post { result.error("query_failed", "Contact query failed", null) }
            }
        }
    }

    private fun search(
        query: String,
        maxResults: Int,
        maxPhones: Int,
    ): List<Map<String, Any>> {
        val phone = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER,
            ContactsContract.CommonDataKinds.Phone.TYPE,
        )
        // Escape LIKE wildcards so the user's text is matched literally.
        val escaped = query
            .replace("\\", "\\\\")
            .replace("%", "\\%")
            .replace("_", "\\_")
        val selection =
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ? ESCAPE '\\'"
        val args = arrayOf("%$escaped%")
        val order = "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC"

        // Insertion-ordered: contact id -> (name, phones).
        val byContact = LinkedHashMap<String, Pair<String, MutableList<Map<String, String>>>>()
        context.contentResolver.query(phone, projection, selection, args, order)?.use { c ->
            val idIdx = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
            val nameIdx = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numIdx = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.NUMBER)
            val typeIdx = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.TYPE)
            while (c.moveToNext()) {
                val id = c.getString(idIdx) ?: continue
                val name = c.getString(nameIdx) ?: continue
                val number = c.getString(numIdx) ?: continue
                val entry = byContact[id]
                if (entry == null) {
                    if (byContact.size >= maxResults) continue // cap contacts
                    byContact[id] = Pair(name, mutableListOf())
                }
                val phones = byContact.getValue(id).second
                if (phones.size < maxPhones) {
                    phones.add(mapOf("number" to number, "label" to typeLabel(c.getInt(typeIdx))))
                }
            }
        }
        return byContact.map { (id, v) ->
            mapOf("id" to id, "name" to v.first, "phones" to v.second)
        }
    }

    private fun typeLabel(type: Int): String = when (type) {
        ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE -> "mobile"
        ContactsContract.CommonDataKinds.Phone.TYPE_HOME -> "home"
        ContactsContract.CommonDataKinds.Phone.TYPE_WORK -> "work"
        else -> "other"
    }

    companion object {
        const val CHANNEL_NAME = "spendsense/contacts"
        private const val MAX_QUERY_LENGTH = 50
        private const val DEFAULT_MAX_RESULTS = 10
        private const val HARD_MAX_RESULTS = 20
        private const val DEFAULT_MAX_PHONES = 5
        private const val HARD_MAX_PHONES = 10
    }
}
