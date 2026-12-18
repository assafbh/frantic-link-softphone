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

/// Resolves the frantic.link push gateway and each account's SIP domain, and refuses
/// REGISTER unless every address is inside the subnets in frantic.properties.
/// Also pins the outbound proxy so a hand-edited config cannot point the app elsewhere.
/// Mirrors android `org.linphone.frantic.FranticRegistrationGuard`.
/// All functions must run on the Linphone core queue.
enum FranticRegistrationGuard {
	static let tag = "[Frantic Lock]"
	private static var enforcing = false
	private static var cache: [String: (date: Date, addresses: [ResolvedAddress])] = [:]
	private static let cacheSeconds: TimeInterval = 60

	/// DNS lookup with a short cache so repeated checks do not block the core queue.
	static func resolve(_ host: String) -> [ResolvedAddress] {
		let key = SubnetLock.normalizeHost(host).lowercased()
		if let entry = cache[key], Date().timeIntervalSince(entry.date) < cacheSeconds {
			return entry.addresses
		}
		let addresses = SubnetLock.resolve(key)
		// Do not cache failures, so a temporary DNS error is retried.
		if !addresses.isEmpty {
			cache[key] = (Date(), addresses)
		}
		return addresses
	}

	static func check(_ host: String, config: FranticLockConfig) -> LockDecision {
		return SubnetLock.evaluate(server: host, resolvedAddresses: resolve(host), cidrs: config.allowedCidrs)
	}

	/// Checks a requested SIP identity domain. Empty means the default domain.
	/// Returns the normalized domain, or an American English error message.
	static func validateDomain(_ requested: String?) -> (domain: String?, error: String?) {
		let config = FranticConfigLoader.load()
		var domain = SubnetLock.normalizeHost(requested ?? "")
		if domain.isEmpty {
			domain = config.host
		}
		let decision = check(domain, config: config)
		if decision.allowed {
			return (domain, nil)
		}
		Log.error("\(tag) Domain [\(domain)] refused: \(decision.reason)")
		return (nil, "The server \(domain) is not on the frantic.link network. Use sip.frantic.link or a frantic.link PBX server.")
	}

	/// Builds the pinned proxy address sip:push.frantic.link:5061;transport=tls.
	static func proxyAddress(config: FranticLockConfig) -> Address? {
		guard let proxy = try? Factory.Instance.createAddress(addr: config.proxyUri()) else { return nil }
		try? proxy.setTransport(newValue: .Tls)
		try? proxy.setPort(newValue: config.outboundProxyPort)
		return proxy
	}

	@discardableResult
	static func enforce(core: Core) -> LockDecision {
		let config = FranticConfigLoader.load()
		let proxyDecision = check(config.outboundProxy, config: config)
		if enforcing {
			return proxyDecision
		}
		enforcing = true
		defer { enforcing = false }

		applyPolicy(core: core, config: config)
		if proxyDecision.allowed {
			Log.info("\(tag) \(proxyDecision.reason)")
		} else {
			Log.error("\(tag) \(proxyDecision.reason)")
		}
		for account in core.accountList {
			applyToAccount(core: core, account: account, config: config, proxyAllowed: proxyDecision.allowed)
		}
		return proxyDecision
	}

	private static func applyPolicy(core: Core, config: FranticLockConfig) {
		guard let section = core.config else { return }
		section.setInt(section: "sip", key: "verify_server_certs", value: 1)
		section.setInt(section: "sip", key: "verify_server_cn", value: 1)
	}

	private static func suspendedKey(_ identity: String) -> String {
		let safe = String(identity.map { ($0.isLetter || $0.isNumber) && $0.isASCII ? $0 : "_" })
		return "frantic_suspended_" + safe
	}

	private static func isPinned(_ address: Address?, config: FranticLockConfig) -> Bool {
		guard let address = address else { return false }
		return address.domain?.lowercased() == config.proxyHost.lowercased()
			&& address.transport == .Tls
			&& address.port == config.outboundProxyPort
	}

	private static func applyToAccount(core: Core, account: Account, config: FranticLockConfig, proxyAllowed: Bool) {
		guard let params = account.params else { return }
		let identityAddress = params.identityAddress
		let identity = identityAddress?.asStringUriOnly() ?? ""
		let identityDomain = identityAddress?.domain ?? ""
		let domainDecision = check(identityDomain, config: config)
		let allowed = proxyAllowed && domainDecision.allowed

		let key = suspendedKey(identity)
		let wasSuspended = core.config?.getBool(section: "app", key: key, defaultValue: false) ?? false
		let wantRegister: Bool
		if !allowed {
			wantRegister = false
		} else if wasSuspended {
			wantRegister = true
		} else {
			wantRegister = params.registerEnabled
		}

		let route = params.routesAddresses.first
		let alreadyApplied = isPinned(params.serverAddress, config: config)
			&& isPinned(route, config: config)
			&& params.outboundProxyEnabled
			&& params.registerEnabled == wantRegister
		if alreadyApplied && (allowed || wasSuspended || !params.registerEnabled) {
			return
		}

		guard let clone = params.clone() else { return }
		if let proxy = proxyAddress(config: config) {
			try? clone.setServeraddress(newValue: proxy)
			try? clone.setRoutesaddresses(newValue: [proxy])
			clone.outboundProxyEnabled = true
		}
		if !allowed {
			if params.registerEnabled {
				core.config?.setBool(section: "app", key: key, value: true)
			}
			clone.registerEnabled = false
			let reason = proxyAllowed ? domainDecision.reason : "push gateway outside the allowed subnets"
			Log.error("\(tag) Registration suspended for [\(identity)]: \(reason)")
		} else if wasSuspended {
			clone.registerEnabled = true
			core.config?.setBool(section: "app", key: key, value: false)
			Log.info("\(tag) Registration resumed for [\(identity)]")
		}
		account.params = clone
	}
}
