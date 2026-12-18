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
import org.linphone.core.Account
import org.linphone.core.AuthInfo
import org.linphone.core.Core
import org.linphone.core.Factory
import org.linphone.core.TransportType
import org.linphone.core.tools.Log

data class AccountSetupResult(
    val account: Account?,
    val authInfo: AuthInfo?,
    val error: String?
)

object FranticAccountSetup {
    private const val TAG = "[Frantic Account]"

    fun create(
        core: Core,
        context: Context,
        usernameRaw: String,
        passwordRaw: String,
        displayNameRaw: String?,
        authIdRaw: String?,
        internationalPrefix: String?,
        internationalPrefixIso: String?,
        domainRaw: String? = null
    ): AccountSetupResult {
        val config = FranticConfigLoader.load(context)
        val decision = SubnetLock.evaluate(
            config.outboundProxy,
            FranticRegistrationGuard.resolve(config.proxyHost),
            config.allowedCidrs
        )
        if (!decision.allowed) {
            Log.e("$TAG Refusing to create an account: ${decision.reason}")
            return AccountSetupResult(
                null,
                null,
                "The frantic.link push server could not be verified on the frantic.link network. Check your internet connection and try again."
            )
        }

        var user = usernameRaw.trim()
        if (user.startsWith("sip:", ignoreCase = true)) {
            user = user.substring(4)
        } else if (user.startsWith("sips:", ignoreCase = true)) {
            user = user.substring(5)
        }
        var domainFromUser: String? = null
        val at = user.indexOf('@')
        if (at >= 0) {
            domainFromUser = user.substring(at + 1)
            user = user.substring(0, at)
        }
        user = user.trim()
        if (user.isEmpty() || user.any { it.isWhitespace() }) {
            return AccountSetupResult(null, null, "Enter the extension username")
        }
        val password = passwordRaw.trim()
        if (password.isEmpty()) {
            return AccountSetupResult(null, null, "Enter the extension password")
        }

        var requestedDomain = domainRaw
        val fromUser = domainFromUser
        if (fromUser != null && SubnetLock.normalizeHost(fromUser).isNotEmpty()) {
            requestedDomain = fromUser
        }
        val (domain, domainError) = FranticRegistrationGuard.validateDomain(context, requestedDomain)
        if (domain == null) {
            return AccountSetupResult(null, null, domainError ?: "The server is not on the frantic.link network.")
        }
        val identity = "sip:$user@$domain"
        val identityAddress = Factory.instance().createAddress(identity)
            ?: return AccountSetupResult(null, null, "Cannot build a SIP address for $identity")
        val displayName = displayNameRaw?.trim().orEmpty()
        if (displayName.isNotEmpty()) {
            identityAddress.displayName = displayName
        }

        val duplicate = core.accountList.any {
            it.params.identityAddress?.weakEqual(identityAddress) == true
        }
        if (duplicate) {
            return AccountSetupResult(null, null, "This extension is already on the phone")
        }

        val proxy = Factory.instance().createAddress(config.proxyUri())
            ?: return AccountSetupResult(null, null, "Cannot build the SIP proxy address")
        proxy.transport = TransportType.Tls
        proxy.setPort(config.outboundProxyPort)

        val authInfo = Factory.instance().createAuthInfo(
            user,
            authIdRaw?.trim().orEmpty(),
            password,
            null,
            null,
            domain
        )
        core.addAuthInfo(authInfo)

        val accountParams = core.createAccountParams()
        accountParams.identityAddress = identityAddress
        accountParams.serverAddress = proxy
        accountParams.routesAddresses = arrayOf(proxy)
        accountParams.isOutboundProxyEnabled = true
        accountParams.isRegisterEnabled = true
        accountParams.pushNotificationAllowed = core.isPushNotificationAvailable
        val prefix = internationalPrefix?.trim().orEmpty().removePrefix("+")
        if (prefix.isNotEmpty()) {
            accountParams.internationalPrefix = prefix
            accountParams.internationalPrefixIsoCountryCode = internationalPrefixIso.orEmpty()
        }

        Log.i(
            "$TAG Creating ${identityAddress.asStringUriOnly()} via ${proxy.asStringUriOnly()} (TLS)"
        )
        val account = core.createAccount(accountParams)
        return AccountSetupResult(account, authInfo, null)
    }
}

object FranticProvisioning {
    fun looksLike(raw: String?): Boolean {
        val value = raw?.trim()?.lowercase() ?: return false
        return value.startsWith("frantic://provision") ||
            value.startsWith("https://frantic.link/provision") ||
            value.startsWith("https://frantic.link/p?") ||
            value.startsWith("https://frantic.link/p/") ||
            value == "https://frantic.link/p"
    }

    /**
     * @return true when [raw] is a frantic.link provisioning link (applied or rejected).
     * A rejected link must not be treated as a SIP call or as remote provisioning.
     */
    fun apply(raw: String?, core: Core, context: Context): AccountSetupResult? {
        if (!looksLike(raw)) return null
        val config = FranticConfigLoader.load(context)
        val credentials = ProvisioningLink.parse(raw, config.domain)
            ?: return AccountSetupResult(
                null,
                null,
                "This provisioning link is missing a username and password, or it tries to change the frantic.link push server"
            )
        val result = FranticAccountSetup.create(
            core = core,
            context = context,
            usernameRaw = credentials.username,
            passwordRaw = credentials.password,
            displayNameRaw = credentials.displayName,
            domainRaw = credentials.domain,
            authIdRaw = null,
            internationalPrefix = null,
            internationalPrefixIso = null
        )
        val account = result.account
        if (account != null) {
            core.addAccount(account)
            core.defaultAccount = account
        } else if (result.authInfo != null) {
            core.removeAuthInfo(result.authInfo)
        }
        return result
    }
}
