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

/// Credentials read from a frantic.link QR code. The password is redacted from `description`.
struct ProvisioningCredentials: CustomStringConvertible {
	let username: String
	let password: String
	let displayName: String?
	/// Optional per-PBX SIP domain (keys domain, server, host). Nil means the default domain.
	let domain: String?

	var description: String {
		return "ProvisioningCredentials(username=\(username), displayName=\(displayName ?? "nil"), domain=\(domain ?? "nil"))"
	}
}

enum ProvisioningParseResult {
	/// Not a frantic.link provisioning link at all.
	case notProvisioning
	/// A frantic.link link, but it is not usable. The message is safe to show.
	case rejected(String)
	case credentials(ProvisioningCredentials)
}

/// Parses frantic.link provisioning QR codes.
/// Accepted: frantic://provision?..., https://frantic.link/provision?..., https://frantic.link/p?...
enum ProvisioningLink {
	static let invalidMessage = "Invalid frantic.link QR code"

	/// Keys that would try to change the push gateway or transport. The app never accepts them.
	private static let forbiddenKeys = ["proxy", "outbound_proxy", "outboundproxy", "registrar", "transport", "port"]
	private static let domainKeys = ["domain", "server", "host"]

	static func looksLike(_ raw: String?) -> Bool {
		guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
		return value.hasPrefix("frantic://provision")
			|| value.hasPrefix("https://frantic.link/provision")
			|| value.hasPrefix("https://frantic.link/p?")
			|| value.hasPrefix("https://frantic.link/p/")
			|| value == "https://frantic.link/p"
	}

	static func parse(_ raw: String?) -> ProvisioningParseResult {
		guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
			return .notProvisioning
		}
		guard let components = URLComponents(string: raw), let scheme = components.scheme?.lowercased() else {
			return .notProvisioning
		}
		let host = components.host?.lowercased()
		let path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
		let accepted: Bool
		switch scheme {
		case "frantic":
			accepted = host == "provision" || path == "provision"
		case "https":
			accepted = host == "frantic.link" && (path == "provision" || path == "p")
		default:
			accepted = false
		}
		if !accepted { return .notProvisioning }

		let params = parseQuery(components.percentEncodedQuery)

		for key in forbiddenKeys where params[key] != nil {
			return .rejected("This QR code tries to change the frantic.link push server. It was rejected.")
		}

		var domain: String?
		for key in domainKeys {
			guard let value = params[key] else { continue }
			let normalized = SubnetLock.normalizeHost(value)
			if normalized.isEmpty { continue }
			if let existing = domain, existing.lowercased() != normalized.lowercased() {
				return .rejected("This QR code lists more than one server. It was rejected.")
			}
			domain = normalized
		}

		let username = (first(params, "username", "user", "u") ?? "").trimmingCharacters(in: .whitespaces)
		guard let password = first(params, "password", "pass", "p"), !username.isEmpty, !password.isEmpty else {
			return .rejected("This QR code is missing a username or password.")
		}
		var displayName = first(params, "display_name", "displayname", "name", "n")?.trimmingCharacters(in: .whitespaces)
		if displayName?.isEmpty == true { displayName = nil }
		return .credentials(ProvisioningCredentials(username: username, password: password, displayName: displayName, domain: domain))
	}

	private static func first(_ params: [String: String], _ keys: String...) -> String? {
		for key in keys {
			if let value = params[key] { return value }
		}
		return nil
	}

	/// Decodes the query like Java URLDecoder: percent escapes and '+' as space.
	private static func parseQuery(_ rawQuery: String?) -> [String: String] {
		guard let rawQuery = rawQuery, !rawQuery.isEmpty else { return [:] }
		var out: [String: String] = [:]
		for part in rawQuery.split(separator: "&") {
			let piece = String(part)
			let key: String
			let value: String
			if let separator = piece.firstIndex(of: "=") {
				key = String(piece[..<separator])
				value = String(piece[piece.index(after: separator)...])
			} else {
				key = piece
				value = ""
			}
			out[decode(key).lowercased()] = decode(value)
		}
		return out
	}

	private static func decode(_ text: String) -> String {
		let plus = text.replacingOccurrences(of: "+", with: " ")
		return plus.removingPercentEncoding ?? plus
	}
}
