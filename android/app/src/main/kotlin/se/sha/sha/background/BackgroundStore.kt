package se.sha.sha.background

import android.content.Context

/**
 * What the check in the background keeps in the app's own storage, outside
 * the vault, so that it works while the phone is locked (F37, 0030): whether
 * it is on, how often, the language of the notice, and the state the Dart
 * side wrote (the server, Orbot's port, the mailboxes for the next days and
 * the background's own markers). No keys, names or contact IDs.
 * OGRANSKAT (0030).
 */
class BackgroundStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(NAME, Context.MODE_PRIVATE)

    val on: Boolean get() = prefs.getBoolean(ON, false)
    val minutes: Int get() = prefs.getInt(MINUTES, MIN_MINUTES)
    val language: String get() = if (prefs.getString(LANGUAGE, "sv") == "en") "en" else "sv"
    val state: String? get() = prefs.getString(STATE, null)

    /**
     * Counts the app's own writes. A check that started before the app
     * wrote does not put its older state back ([saveFromCheck]).
     */
    val generation: Int get() = prefs.getInt(GENERATION, 0)

    fun enable(minutes: Int, language: String, state: String) {
        prefs.edit()
            .putBoolean(ON, true)
            .putInt(MINUTES, minutes)
            .putString(LANGUAGE, language)
            .putString(STATE, state)
            .putInt(GENERATION, generation + 1)
            .apply()
    }

    /** From the app while it is open. Nothing is saved when the check is off. */
    fun saveFromApp(state: String, language: String) {
        if (!on) return
        prefs.edit()
            .putString(STATE, state)
            .putString(LANGUAGE, language)
            .putInt(GENERATION, generation + 1)
            .apply()
    }

    /** From a check: only if the app has not written since it started. */
    fun saveFromCheck(state: String, startedAt: Int) {
        if (!on || generation != startedAt) return
        prefs.edit().putString(STATE, state).apply()
    }

    fun clear() {
        prefs.edit().clear().apply()
    }

    companion object {
        const val MIN_MINUTES = 15
        const val MAX_MINUTES = 24 * 60
        private const val NAME = "sha_background"
        private const val ON = "on"
        private const val MINUTES = "minutes"
        private const val LANGUAGE = "language"
        private const val STATE = "state"
        private const val GENERATION = "generation"
    }
}
