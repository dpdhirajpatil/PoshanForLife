package com.poshanforlife.android.core.network

import kotlinx.serialization.Serializable

@Serializable
data class LoginRequest(val email: String, val password: String)

/** phone/city/healthGoal are optional free text, stored on the linked Lead record server-side. */
@Serializable
data class SignupRequest(
    val name: String,
    val email: String,
    val password: String,
    val phone: String? = null,
    val city: String? = null,
    val healthGoal: String? = null,
)

@Serializable
data class RefreshRequest(val refreshToken: String)

@Serializable
data class AuthResponse(val accessToken: String, val refreshToken: String, val user: UserDto)

/**
 * role is the raw wire string (e.g. "PRACTITIONER") — parse with Role.fromWire before branching on it.
 * email is null for a phone-OTP account (AN-23), which has a verified phone instead — the
 * backend enforces that every user always has at least one of the two.
 */
@Serializable
data class UserDto(val id: String, val name: String, val email: String? = null, val role: String)
