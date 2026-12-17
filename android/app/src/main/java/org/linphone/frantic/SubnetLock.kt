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

/**
 * Decides whether a SIP server is inside the Frantic subnets.
 * DNS lookups stay outside this type so the rules can be tested without a network.
 */
object SubnetLock {
    private val HOST_PATTERN = Regex("^[A-Za-z0-9.-]+$")

    fun parseCidrList(csv: String): List<Ipv4Cidr> {
        return csv.split(',')
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .map { raw ->
                Ipv4Cidr.parse(raw)
                    ?: throw IllegalArgumentException("Invalid CIDR [$raw]")
            }
    }

    /**
     * Strips a SIP URI down to the host: scheme, brackets, user, port, and URI parameters.
     */
    fun normalizeHost(raw: String): String {
        var value = raw.trim()
        if (value.isEmpty()) return ""
        value = value.removePrefix("<").removeSuffix(">").trim()
        value = value.substringBefore(';').trim()
        value = value.substringBefore('?').trim()
        val lower = value.lowercase()
        value = when {
            lower.startsWith("sips:") -> value.substring(5)
            lower.startsWith("sip:") -> value.substring(4)
            else -> value
        }.trim()
        value = value.substringAfter('@', value).trim()
        if (value.startsWith("[")) {
            return value
        }
        val colon = value.lastIndexOf(':')
        if (colon > 0 && value.indexOf(':') == colon) {
            val port = value.substring(colon + 1)
            if (port.isNotEmpty() && port.all { it.isDigit() }) {
                value = value.substring(0, colon)
            }
        }
        return value.trim().trimEnd('.')
    }

    fun isIpv4Literal(host: String): Boolean = parseIpv4(host) != null

    fun parseIpv4(text: String): Int? {
        val parts = text.split('.')
        if (parts.size != 4) return null
        var acc = 0
        for (part in parts) {
            if (part.isEmpty() || part.length > 3) return null
            if (part.length > 1 && part[0] == '0') return null
            val number = part.toIntOrNull() ?: return null
            if (number !in 0..255) return null
            acc = (acc shl 8) or number
        }
        return acc
    }

    fun evaluate(
        server: String,
        resolvedAddresses: List<String>,
        cidrs: List<Ipv4Cidr>
    ): LockDecision {
        if (cidrs.isEmpty()) {
            return LockDecision(false, "No allowed subnets are configured")
        }
        val host = normalizeHost(server)
        if (host.isEmpty()) {
            return LockDecision(false, "SIP server is empty")
        }
        if (host.contains(':')) {
            return LockDecision(false, "IPv6 address [$host] is outside the allowed IPv4 subnets")
        }
        val literal = parseIpv4(host)
        if (literal != null) {
            return if (cidrs.any { it.contains(literal) }) {
                LockDecision(true, "Raw IP $host is inside an allowed subnet")
            } else {
                LockDecision(false, "Raw IP $host is outside the allowed subnets")
            }
        }
        if (!HOST_PATTERN.matches(host)) {
            return LockDecision(false, "SIP server [$host] is not a valid host name")
        }
        if (resolvedAddresses.isEmpty()) {
            return LockDecision(false, "SIP server [$host] did not resolve")
        }
        val rejected = ArrayList<String>()
        for (address in resolvedAddresses) {
            val ip = parseIpv4(address.trim())
            if (ip == null || cidrs.none { it.contains(ip) }) {
                rejected.add(address)
            }
        }
        if (rejected.isNotEmpty()) {
            return LockDecision(
                false,
                "SIP server [$host] resolved to an address outside the allowed subnets: $rejected"
            )
        }
        return LockDecision(true, "Every address for [$host] is inside an allowed subnet")
    }
}

data class Ipv4Cidr(val prefixAddress: Int, val prefixLength: Int) {
    init {
        require(prefixLength in 0..32) { "CIDR prefix must be 0..32" }
    }

    fun contains(ip: Int): Boolean {
        val mask = if (prefixLength == 0) 0 else (-1 shl (32 - prefixLength))
        return (ip and mask) == (prefixAddress and mask)
    }

    override fun toString(): String {
        return "${formatIpv4(prefixAddress)}/$prefixLength"
    }

    companion object {
        fun parse(text: String): Ipv4Cidr? {
            val pieces = text.trim().split('/')
            if (pieces.size != 2) return null
            val address = SubnetLock.parseIpv4(pieces[0].trim()) ?: return null
            val prefix = pieces[1].trim().toIntOrNull() ?: return null
            if (prefix !in 0..32) return null
            return Ipv4Cidr(address, prefix)
        }
    }
}

data class LockDecision(val allowed: Boolean, val reason: String)

internal fun formatIpv4(ip: Int): String {
    return listOf(
        (ip ushr 24) and 0xFF,
        (ip ushr 16) and 0xFF,
        (ip ushr 8) and 0xFF,
        ip and 0xFF
    ).joinToString(".")
}
