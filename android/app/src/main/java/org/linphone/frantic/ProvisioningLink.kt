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
 * A provisioning payload carries a username, a password, an optional display name,
 * and an optional per-PBX SIP domain. It cannot select the push gateway. The password is redacted from [toString].
 */
data class ProvisioningCredentials(
    val username: String,
    val password: String,
    val displayName: String?,
    /** Optional per-PBX SIP domain (keys domain, server, host). Null means the default domain. */
    val domain: String? = null
) {
    override fun toString(): String {
        return "ProvisioningCredentials(username=$username, displayName=$displayName, domain=$domain)"
    }
}

object ProvisioningLink {
    /** Keys that would try to change the push gateway or transport. The app never accepts them. */
    private val FORBIDDEN_KEYS = listOf(
        "proxy",
        "outbound_proxy",
        "outboundproxy",
        "registrar",
        "transport",
        "port"
    )

    /** Keys that select the SIP identity domain of a frantic.link PBX. */
    private val DOMAIN_KEYS = listOf("domain", "server", "host")

    /**
     * @param allowedDomain kept for callers; the domain itself is checked by
     * [FranticRegistrationGuard.validateDomain] with the subnet lock.
     */
    @Suppress("UNUSED_PARAMETER")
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
        for (key in FORBIDDEN_KEYS) {
            if (params[key] != null) {
                return null
            }
        }
        // A per-PBX domain is accepted here. FranticAccountSetup refuses it unless
        // it resolves inside the frantic.link subnets.
        var domain: String? = null
        for (key in DOMAIN_KEYS) {
            val value = params[key] ?: continue
            val normalized = SubnetLock.normalizeHost(value)
            if (normalized.isEmpty()) continue
            val existing = domain
            if (existing != null && !existing.equals(normalized, ignoreCase = true)) {
                return null
            }
            domain = normalized
        }
        val username = first(params, "username", "user", "u")?.trim().orEmpty()
        val password = first(params, "password", "pass", "p") ?: return null
        if (username.isEmpty() || password.isEmpty()) return null
        val displayName = first(params, "display_name", "displayname", "name", "n")
            ?.trim()
            ?.ifEmpty { null }
        return ProvisioningCredentials(username, password, displayName, domain)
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
            out[decode(key).lowercase()] = decode(value)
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
