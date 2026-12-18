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

/// Parsed `frantic.properties`. No secrets belong in this file.
/// Mirrors android `org.linphone.frantic.FranticLockConfig`.
struct FranticLockConfig {
	let domain: String
	let transport: String
	let outboundProxy: String
	let outboundProxyPort: Int
	let allowedCidrs: [Ipv4Cidr]
	let sourceUrl: String

	/// Safe defaults. They match the bundled frantic.properties.
	static let defaultDomain = "sip.frantic.link"
	static let defaultOutboundProxy = "push.frantic.link"
	static let defaultOutboundProxyPort = 5061
	static let defaultAllowedCidrs = "208.89.96.0/24,208.89.97.0/24,208.89.99.0/24,108.175.126.0/24"

	static let defaults = FranticLockConfig(
		domain: defaultDomain,
		transport: "tls",
		outboundProxy: defaultOutboundProxy,
		outboundProxyPort: defaultOutboundProxyPort,
		allowedCidrs: SubnetLock.parseCidrList(defaultAllowedCidrs),
		sourceUrl: ""
	)

	/// Default SIP identity domain, normalized (sip.frantic.link).
	var host: String {
		return SubnetLock.normalizeHost(domain)
	}

	var proxyHost: String {
		return SubnetLock.normalizeHost(outboundProxy)
	}

	func proxyUri() -> String {
		return "sip:\(proxyHost):\(outboundProxyPort);transport=\(transport)"
	}

	/// Parses the properties text. Missing or invalid keys fall back to the safe defaults.
	static func parse(_ text: String) -> FranticLockConfig {
		var values: [String: String] = [:]
		for rawLine in text.split(whereSeparator: { $0.isNewline }) {
			let line = rawLine.trimmingCharacters(in: .whitespaces)
			if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("!") { continue }
			guard let separator = line.firstIndex(of: "="), separator != line.startIndex else { continue }
			let key = line[..<separator].trimmingCharacters(in: .whitespaces)
			let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
			values[key] = value
		}
		let domain = values["domain"].flatMap { $0.isEmpty ? nil : $0 } ?? defaultDomain
		let proxy = values["outbound_proxy"].flatMap { $0.isEmpty ? nil : $0 } ?? defaultOutboundProxy
		let port = values["outbound_proxy_port"].flatMap { Int($0) } ?? defaultOutboundProxyPort
		var cidrs = SubnetLock.parseCidrList(values["allowed_cidrs"] ?? "")
		if cidrs.isEmpty {
			cidrs = SubnetLock.parseCidrList(defaultAllowedCidrs)
		}
		return FranticLockConfig(
			domain: domain,
			transport: "tls",
			outboundProxy: proxy,
			outboundProxyPort: port == defaultOutboundProxyPort ? port : defaultOutboundProxyPort,
			allowedCidrs: cidrs,
			sourceUrl: values["source_url"] ?? ""
		)
	}
}

/// Loads `frantic.properties` from the app bundle once and caches it.
enum FranticConfigLoader {
	private static let lock = NSLock()
	private static var cached: FranticLockConfig?

	static func load() -> FranticLockConfig {
		lock.lock()
		defer { lock.unlock() }
		if let cached = cached { return cached }
		var parsed = FranticLockConfig.defaults
		if let url = Bundle.main.url(forResource: "frantic", withExtension: "properties"),
		   let text = try? String(contentsOf: url, encoding: .utf8) {
			parsed = FranticLockConfig.parse(text)
		} else {
			NSLog("[Frantic Config] frantic.properties not found in the app bundle. Using the built-in defaults.")
		}
		cached = parsed
		return parsed
	}
}
