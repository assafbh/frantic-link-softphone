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

import android.content.Context
import java.net.InetAddress
import java.util.concurrent.atomic.AtomicBoolean
import org.linphone.core.Account
import org.linphone.core.Core
import org.linphone.core.Factory
import org.linphone.core.TransportType
import org.linphone.core.tools.Log

/**
 * Resolves the SIP server and refuses REGISTER unless every address is inside
 * the subnets in frantic.properties. Also pins TLS certificate checks and the
 * outbound proxy so a hand-edited config cannot point the app elsewhere.
 */
object FranticRegistrationGuard {
    private const val TAG = "[Frantic Lock]"
    private val enforcing = AtomicBoolean(false)

    fun enforce(core: Core, context: Context): LockDecision {
        if (!enforcing.compareAndSet(false, true)) {
            val config = FranticConfigLoader.load(context)
            return SubnetLock.evaluate(config.outboundProxy, resolve(config.proxyHost), config.allowedCidrs)
        }
        try {
            val config = FranticConfigLoader.load(context)
            applyPolicy(core, config)
            val decision = SubnetLock.evaluate(
                config.outboundProxy,
                resolve(config.proxyHost),
                config.allowedCidrs
            )
            if (!decision.allowed) {
                Log.e("$TAG ${decision.reason}")
            } else {
                Log.i("$TAG ${decision.reason}")
            }
            for (account in core.accountList) {
                applyToAccount(core, account, config, decision)
            }
            return decision
        } finally {
            enforcing.set(false)
        }
    }

    fun refreshRegisters(core: Core, context: Context) {
        val decision = enforce(core, context)
        if (!decision.allowed) {
            Log.e("$TAG Refusing REGISTER: ${decision.reason}")
            return
        }
        core.refreshRegisters()
    }

    fun refreshRegister(core: Core, context: Context, account: Account) {
        val decision = enforce(core, context)
        if (!decision.allowed || !account.params.isRegisterEnabled) {
            Log.e("$TAG Refusing REGISTER for this account: ${decision.reason}")
            return
        }
        account.refreshRegister()
    }

    fun check(host: String, config: FranticLockConfig): LockDecision {
        return SubnetLock.evaluate(host, resolve(host), config.allowedCidrs)
    }

    /**
     * Checks a requested SIP identity domain. Empty means the default domain.
     * Returns the normalized domain, or an American English error message.
     */
    fun validateDomain(context: Context, requested: String?): Pair<String?, String?> {
        val config = FranticConfigLoader.load(context)
        var domain = SubnetLock.normalizeHost(requested.orEmpty())
        if (domain.isEmpty()) {
            domain = config.host
        }
        val decision = check(domain, config)
        if (decision.allowed) {
            return Pair(domain, null)
        }
        Log.e("$TAG Domain [$domain] refused: ${decision.reason}")
        return Pair(
            null,
            "The server $domain is not on the frantic.link network. Use sip.frantic.link or a frantic.link PBX server."
        )
    }

    /** True when [domain] is a frantic.link domain, so push notifications work for it. */
    fun isFranticDomain(context: Context, domain: String?): Boolean {
        val host = SubnetLock.normalizeHost(domain.orEmpty())
        if (host.isEmpty()) return false
        val config = FranticConfigLoader.load(context)
        if (host.equals(config.host, ignoreCase = true)) return true
        return check(host, config).allowed
    }

    fun resolve(host: String): List<String> {
        val normalized = SubnetLock.normalizeHost(host)
        if (normalized.isEmpty()) return emptyList()
        if (SubnetLock.isIpv4Literal(normalized)) return listOf(normalized)
        if (normalized.contains(':')) return listOf(normalized)
        return try {
            InetAddress.getAllByName(normalized).mapNotNull { it.hostAddress }
        } catch (exception: Exception) {
            Log.e("$TAG DNS lookup failed for [$normalized]: $exception")
            emptyList()
        }
    }

    private fun applyPolicy(core: Core, config: FranticLockConfig) {
        val section = core.config
        section.setInt("sip", "verify_server_certs", 1)
        section.setInt("sip", "verify_server_cn", 1)
        section.setString("app", "default_domain", config.host)
        section.setString("ui", "assistant_third_party_sip_account_domain", config.host)
        section.setString("ui", "assistant_third_party_sip_account_transport", config.transport)
        section.setStringList("app", "push_notification_domains", arrayOf(config.host))
        section.setBool("ui", "assistant_hide_create_account", true)
        section.setBool("ui", "assistant_go_directly_to_third_party_sip_account_login", true)
        section.setString("misc", "log_collection_upload_server_url", "")
        section.setString("misc", "version_check_url_root", "")
        section.setString("misc", "file_transfer_server_url", "")
        section.setString("account_creator", "url", "")

        val push = core.pushNotificationConfig
        if (push != null && push.provider.isNullOrEmpty() && config.pushProvider.isNotEmpty()) {
            // The Core returns a live config. There is no setter for the object itself.
            push.setProvider(config.pushProvider)
            Log.i("$TAG Push provider set to [${config.pushProvider}]")
        }
    }

    private fun applyToAccount(
        core: Core,
        account: Account,
        config: FranticLockConfig,
        domainDecision: LockDecision
    ) {
        val params = account.params
        val identity = params.identityAddress?.asStringUriOnly().orEmpty()
        val suspendedKey = "suspended_" + identity.replace(Regex("[^A-Za-z0-9]"), "_")
        // Parity with iOS: the SIP identity domain must be on the frantic.link network.
        // The route and server are pinned to push.frantic.link below.
        val identityDomain = params.identityAddress?.domain.orEmpty()
        val accountDecision = check(identityDomain, config)
        val allowed = domainDecision.allowed && accountDecision.allowed
        val wasSuspended = core.config.getBool("app", suspendedKey, false)
        val wantRegister = when {
            !allowed -> false
            wasSuspended -> true
            else -> params.isRegisterEnabled
        }
        val server = params.serverAddress
        val route = params.routesAddresses.firstOrNull()
        val serverLocked = server?.domain == config.proxyHost &&
            server.transport == TransportType.Tls &&
            server.port == config.outboundProxyPort
        val routeLocked = route?.domain == config.proxyHost &&
            route.transport == TransportType.Tls &&
            route.port == config.outboundProxyPort
        val alreadyApplied = serverLocked &&
            routeLocked &&
            params.isOutboundProxyEnabled &&
            params.isRegisterEnabled == wantRegister &&
            (!wasSuspended || !allowed)
        if (alreadyApplied && (allowed || wasSuspended || !params.isRegisterEnabled)) {
            return
        }

        val clone = params.clone()
        val proxy = Factory.instance().createAddress(config.proxyUri())
        if (proxy != null) {
            proxy.transport = TransportType.Tls
            proxy.setPort(config.outboundProxyPort)
            clone.serverAddress = proxy
            clone.routesAddresses = arrayOf(proxy)
            clone.isOutboundProxyEnabled = true
        }
        if (!allowed) {
            if (params.isRegisterEnabled) {
                core.config.setBool("app", suspendedKey, true)
            }
            clone.isRegisterEnabled = false
            Log.e("$TAG Registration suspended for [$identity]: ${accountDecision.reason}")
        } else if (wasSuspended) {
            clone.isRegisterEnabled = true
            core.config.setBool("app", suspendedKey, false)
            Log.i("$TAG Registration resumed for [$identity]")
        }
        account.params = clone
    }
}
