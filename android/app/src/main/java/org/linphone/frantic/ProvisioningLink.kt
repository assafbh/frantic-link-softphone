/*
 * Copyright (c) 2010-2023 Belledonne Communications SARL.
 * Copyright (c) 2026 Frantic, LLC.
 *
 * This file is part of frantic.link (a fork of linphone-android).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
package org.linphone.frantic

import java.net.URI
import java.net.URLDecoder

/**
 * A provisioning payload carries only a username, a password, and an optional display name.
 * It cannot select a SIP server. The password is redacted from [toString].
 */
data class ProvisioningCredentials(
    val username: String,
    val password: String,
    val displayName: String?
) {
    override fun toString(): String {
        return "ProvisioningCredentials(username=$username, displayName=$displayName)"
    }
}

object ProvisioningLink {
    private val SERVER_KEYS = listOf(
        "domain",
        "server",
        "proxy",
        "outbound_proxy",
        "outboundproxy",
        "host",
        "registrar"
    )

    fun parse(raw: String?, allowedDomain: String): ProvisioningCredentials? {
        if (raw.isNullOrBlank()) return null
        val uri = try {
            URI(raw.trim())
        } catch (_: Exception) {
            return null
        }
        val scheme = uri.scheme?.lowercase() ?: return null
        val host = uri.host?.lowercase()
        val path = uri.path.orEmpty().trim('/').lowercase()
        val accepted = when (scheme) {
            "frantic" -> host == "provision" || path == "provision"
            "https" -> host == "frantic.link" && (path == "provision" || path == "p")
            else -> false
        }
        if (!accepted) return null

        val params = parseQuery(uri.rawQuery)
        val allowedHost = SubnetLock.normalizeHost(allowedDomain).lowercase()
        for (key in SERVER_KEYS) {
            val value = params[key] ?: continue
            val normalized = SubnetLock.normalizeHost(value).lowercase()
            if (normalized.isNotEmpty() && normalized != allowedHost) {
                return null
            }
        }
        val username = first(params, "username", "user", "u")?.trim().orEmpty()
        val password = first(params, "password", "pass", "p") ?: return null
        if (username.isEmpty() || password.isEmpty()) return null
        val displayName = first(params, "display_name", "displayname", "name", "n")
            ?.trim()
            ?.ifEmpty { null }
        return ProvisioningCredentials(username, password, displayName)
    }

    private fun first(params: Map<String, String>, vararg keys: String): String? {
        for (key in keys) {
            val value = params[key]
            if (value != null) return value
        }
        return null
    }

    private fun parseQuery(rawQuery: String?): Map<String, String> {
        if (rawQuery.isNullOrEmpty()) return emptyMap()
        val out = LinkedHashMap<String, String>()
        for (part in rawQuery.split('&')) {
            if (part.isEmpty()) continue
            val separator = part.indexOf('=')
            val key = if (separator >= 0) part.substring(0, separator) else part
            val value = if (separator >= 0) part.substring(separator + 1) else ""
            out[decode(key)] = decode(value)
        }
        return out
    }

    private fun decode(text: String): String {
        return try {
            URLDecoder.decode(text, "UTF-8")
        } catch (_: Exception) {
            text
        }
    }
}
