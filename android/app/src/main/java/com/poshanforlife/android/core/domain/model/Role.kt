package com.poshanforlife.android.core.domain.model

/**
 * Mirrors the backend's Role enum (ADMIN, PRACTITIONER, PATIENT, LEAD).
 */
enum class Role {
    ADMIN,
    PRACTITIONER,
    PATIENT,
    LEAD,
    /** Unrecognized wire value (backend enum drift) — treated as logged out, never crashes. */
    UNKNOWN,
    ;

    companion object {
        fun fromWire(value: String?): Role = entries.find { it.name == value } ?: UNKNOWN
    }
}
