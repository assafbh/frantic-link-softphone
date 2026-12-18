/*
 * Copyright (c) 2026 Frantic, LLC.
 *
 * This file is part of frantic.link (a fork of linphone-ios).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import Foundation
import linphonesw

struct AccountSetupResult {
	let account: Account?
	let error: String?
}

/// Creates frantic.link SIP accounts. Every account uses identity sip:<user>@<domain>
/// and always goes through the outbound proxy sip:push.frantic.link:5061;transport=tls.
/// The domain is sip.frantic.link by default, or a per-PBX host that passes SubnetLock.
/// Mirrors android `org.linphone.frantic.FranticAccountSetup`.
/// All functions must run on the Linphone core queue.
enum FranticAccountSetup {
	static let tag = "[Frantic Account]"

	static func create(
		core: Core,
		usernameRaw: String,
		passwordRaw: String,
		displayNameRaw: String?,
		authIdRaw: String?,
		domainRaw: String?
	) -> AccountSetupResult {
		let config = FranticConfigLoader.load()

		let proxyDecision = FranticRegistrationGuard.check(config.outboundProxy, config: config)
		if !proxyDecision.allowed {
			Log.error("\(tag) Refusing to create an account: \(proxyDecision.reason)")
			return AccountSetupResult(
				account: nil,
				error: "The frantic.link push server could not be verified on the frantic.link network. Check your internet connection and try again."
			)
		}

		var user = usernameRaw.trimmingCharacters(in: .whitespacesAndNewlines)
		var domainFromUser: String?
		let lowerUser = user.lowercased()
		if lowerUser.hasPrefix("sip:") {
			user = String(user.dropFirst(4))
		} else if lowerUser.hasPrefix("sips:") {
			user = String(user.dropFirst(5))
		}
		if let at = user.firstIndex(of: "@") {
			domainFromUser = String(user[user.index(after: at)...])
			user = String(user[..<at])
		}
		user = user.trimmingCharacters(in: .whitespaces)
		if user.isEmpty || user.contains(where: { $0.isWhitespace }) {
			return AccountSetupResult(account: nil, error: "Enter the extension username.")
		}
		let password = passwordRaw.trimmingCharacters(in: .whitespacesAndNewlines)
		if password.isEmpty {
			return AccountSetupResult(account: nil, error: "Enter the extension password.")
		}

		var requestedDomain = domainRaw
		if let fromUser = domainFromUser, !SubnetLock.normalizeHost(fromUser).isEmpty {
			requestedDomain = fromUser
		}
		let domainCheck = FranticRegistrationGuard.validateDomain(requestedDomain)
		guard let domain = domainCheck.domain else {
			return AccountSetupResult(account: nil, error: domainCheck.error ?? "The server is not on the frantic.link network.")
		}

		guard let identityAddress = try? Factory.Instance.createAddress(addr: "sip:\(user)@\(domain)") else {
			return AccountSetupResult(account: nil, error: "Cannot build a SIP address for \(user)@\(domain).")
		}
		let displayName = displayNameRaw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
		if !displayName.isEmpty {
			try? identityAddress.setDisplayname(newValue: displayName)
		}

		let duplicate = core.accountList.contains {
			$0.params?.identityAddress?.weakEqual(address2: identityAddress) == true
		}
		if duplicate {
			return AccountSetupResult(account: nil, error: "This extension is already on this phone.")
		}

		guard let proxy = FranticRegistrationGuard.proxyAddress(config: config) else {
			return AccountSetupResult(account: nil, error: "Cannot build the frantic.link proxy address.")
		}

		do {
			let authInfo = try Factory.Instance.createAuthInfo(
				username: user,
				userid: authIdRaw?.trimmingCharacters(in: .whitespaces) ?? "",
				passwd: password,
				ha1: "",
				realm: "",
				domain: domain
			)

			let accountParams = try core.createAccountParams()
			try accountParams.setIdentityaddress(newValue: identityAddress)
			try accountParams.setServeraddress(newValue: proxy)
			try accountParams.setRoutesaddresses(newValue: [proxy])
			accountParams.outboundProxyEnabled = true
			accountParams.registerEnabled = true
			accountParams.pushNotificationAllowed = true
			accountParams.remotePushNotificationAllowed = true
#if DEBUG
			let pushEnvironment = ".dev"
#else
			let pushEnvironment = ""
#endif
			accountParams.pushNotificationConfig?.provider = "apns" + pushEnvironment
			FranticPushTeam.enforce(core: core)
			FranticPushTeam.enforce(params: accountParams)

			Log.info("\(tag) Creating \(identityAddress.asStringUriOnly()) via \(proxy.asStringUriOnly()) (TLS)")
			let account = try core.createAccount(params: accountParams)
			core.addAuthInfo(info: authInfo)
			try core.addAccount(account: account)
			core.defaultAccount = account
			return AccountSetupResult(account: account, error: nil)
		} catch {
			Log.error("\(tag) Cannot create the account: \(error)")
			return AccountSetupResult(account: nil, error: "Cannot create the account. Check the username and try again.")
		}
	}
}

/// Applies a scanned frantic.link QR code.
enum FranticProvisioning {
	/// Result of handling a QR code.
	enum Outcome {
		case added
		case failed(String)
	}

	/// Must run on the Linphone core queue. DNS checks happen here.
	static func apply(raw: String, core: Core) -> Outcome {
		switch ProvisioningLink.parse(raw) {
		case .notProvisioning:
			return .failed(ProvisioningLink.invalidMessage)
		case .rejected(let message):
			return .failed(message)
		case .credentials(let credentials):
			let result = FranticAccountSetup.create(
				core: core,
				usernameRaw: credentials.username,
				passwordRaw: credentials.password,
				displayNameRaw: credentials.displayName,
				authIdRaw: nil,
				domainRaw: credentials.domain
			)
			if result.account != nil {
				return .added
			}
			return .failed(result.error ?? ProvisioningLink.invalidMessage)
		}
	}
}

/// frantic.link: forces the Apple team id ZCQ6536BJM into every push configuration.
///
/// liblinphone builds pn-param as "<teamId>.<bundleId>.<services>" and uses the SDK
/// placeholder team "ABCD1234" until the app sets the team id. It only rebuilds pn-param
/// when pn-param is empty, when the push services change, or when the push tokens change.
/// Setting the team id alone does not rebuild an existing pn-param.
///
/// `core.createAccountParams()` copies the core push configuration, including a pn-param
/// that the core generated with "ABCD1234" before the team id was set. An account created
/// after the core started (QR scan, manual login) therefore inherited
/// "ABCD1234.link.frantic.softphone.voip&remote", even though its team id was set to
/// ZCQ6536BJM. This helper sets the team id and clears any pn-param that does not start
/// with "ZCQ6536BJM.", so liblinphone rebuilds it with the correct team id.
/// All functions must run on the Linphone core queue.
enum FranticPushTeam {
	static let teamID = "ZCQ6536BJM"
	static let tag = "[Frantic Push]"

	/// True when pn-param exists and was not built with the frantic.link team id.
	static func paramIsWrong(_ param: String?) -> Bool {
		guard let param = param, !param.isEmpty else { return false }
		return !param.hasPrefix(teamID + ".")
	}

	/// Fixes one push configuration in place. Returns true when it changed something.
	@discardableResult
	static func enforce(pushConfig: PushNotificationConfig?) -> Bool {
		guard let pushConfig = pushConfig else { return false }
		var changed = false
#if DEBUG
		let wantedProvider = "apns.dev"
#else
		let wantedProvider = "apns"
#endif
		if pushConfig.provider != wantedProvider {
			Log.info("\(tag) Updating Apple push provider from [\(pushConfig.provider ?? "")] to \(wantedProvider)")
			pushConfig.provider = wantedProvider
			changed = true
		}
		if pushConfig.teamId != teamID {
			pushConfig.teamId = teamID
			changed = true
		}
		if paramIsWrong(pushConfig.param) {
			Log.info("\(tag) Clearing pn-param [\(pushConfig.param ?? "")] so the SDK rebuilds it with team id \(teamID)")
			pushConfig.param = ""
			changed = true
		}
		return changed
	}

	/// Fixes account parameters that are not applied to an account yet.
	static func enforce(params: AccountParams) {
		enforce(pushConfig: params.pushNotificationConfig)
	}

	/// Fixes one account. Returns true when the account parameters changed.
	@discardableResult
	static func enforce(account: Account) -> Bool {
		guard let params = account.params, let pushConfig = params.pushNotificationConfig else { return false }
#if DEBUG
		let wantedProvider = "apns.dev"
#else
		let wantedProvider = "apns"
#endif
		guard pushConfig.teamId != teamID || paramIsWrong(pushConfig.param) || pushConfig.provider != wantedProvider else { return false }
		guard let clone = params.clone() else { return false }
		enforce(pushConfig: clone.pushNotificationConfig)
		account.params = clone
		return true
	}

	/// Fixes the core push configuration (the template for new accounts) and every account.
	static func enforce(core: Core) {
		enforce(pushConfig: core.pushNotificationConfig)
		for account in core.accountList {
			enforce(account: account)
		}
	}
}
