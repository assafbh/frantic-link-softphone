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
 * Parsed `assets/frantic.properties`. No secrets belong in this file.
 */
data class FranticLockConfig(
    val domain: String,
    val transport: String,
    val outboundProxy: String,
    val outboundProxyPort: Int,
    val allowedCidrs: List<Ipv4Cidr>,
    val sourceUrl: String,
    val pushProvider: String
) {
    val host: String
        get() = SubnetLock.normalizeHost(domain)

    val proxyHost: String
        get() = SubnetLock.normalizeHost(outboundProxy)

    fun proxyUri(): String {
        return "sip:$proxyHost:$outboundProxyPort;transport=$transport"
    }

    companion object {
        fun parse(text: String): FranticLockConfig {
            val values = LinkedHashMap<String, String>()
            for (line in text.lineSequence()) {
                val trimmed = line.trim()
                if (trimmed.isEmpty() || trimmed.startsWith("#") || trimmed.startsWith("!")) {
                    continue
                }
                val separator = trimmed.indexOf('=')
                if (separator <= 0) {
                    throw IllegalArgumentException("Invalid config line [$trimmed]")
                }
                val key = trimmed.substring(0, separator).trim()
                val value = trimmed.substring(separator + 1).trim()
                values[key] = value
            }
            val domain = values["domain"].orEmpty()
            if (domain.isEmpty()) {
                throw IllegalArgumentException("frantic.properties is missing domain")
            }
            val transport = values["transport"].orEmpty().ifEmpty { "tls" }.lowercase()
            if (transport != "tls") {
                throw IllegalArgumentException("frantic.properties transport must be tls")
            }
            val outboundProxy = values["outbound_proxy"].orEmpty().ifEmpty { domain }
            if (SubnetLock.normalizeHost(outboundProxy).isEmpty()) {
                throw IllegalArgumentException("frantic.properties outbound_proxy is empty")
            }
            val portText = values["outbound_proxy_port"].orEmpty().ifEmpty { "5061" }
            val outboundProxyPort = portText.toIntOrNull()
            if (outboundProxyPort != 5061) {
                throw IllegalArgumentException("frantic.properties outbound_proxy_port must be 5061")
            }
            val cidrs = SubnetLock.parseCidrList(values["allowed_cidrs"].orEmpty())
            if (cidrs.isEmpty()) {
                throw IllegalArgumentException("frantic.properties is missing allowed_cidrs")
            }
            val sourceUrl = values["source_url"].orEmpty()
            val pushProvider = values["push_provider"].orEmpty().ifEmpty { "fcm" }
            return FranticLockConfig(
                domain,
                transport,
                outboundProxy,
                outboundProxyPort,
                cidrs,
                sourceUrl,
                pushProvider
            )
        }
    }
}
