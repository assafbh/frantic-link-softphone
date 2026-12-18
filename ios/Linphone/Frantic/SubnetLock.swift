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
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// An IPv4 CIDR such as 208.89.96.0/24.
struct Ipv4Cidr: Equatable, CustomStringConvertible {
	let prefixAddress: UInt32
	let prefixLength: Int

	func contains(_ ip: UInt32) -> Bool {
		let mask: UInt32 = prefixLength == 0 ? 0 : (UInt32.max << (32 - UInt32(prefixLength)))
		return (ip & mask) == (prefixAddress & mask)
	}

	var description: String {
		return "\(SubnetLock.formatIpv4(prefixAddress))/\(prefixLength)"
	}

	static func parse(_ text: String) -> Ipv4Cidr? {
		let pieces = text.trimmingCharacters(in: .whitespaces).split(separator: "/", omittingEmptySubsequences: false)
		guard pieces.count == 2,
			  let address = SubnetLock.parseIpv4(String(pieces[0]).trimmingCharacters(in: .whitespaces)),
			  let prefix = Int(String(pieces[1]).trimmingCharacters(in: .whitespaces)),
			  (0...32).contains(prefix) else {
			return nil
		}
		return Ipv4Cidr(prefixAddress: address, prefixLength: prefix)
	}
}

struct LockDecision {
	let allowed: Bool
	let reason: String
}

/// One address returned by DNS.
struct ResolvedAddress: Equatable {
	let text: String
	let isIpv6: Bool
}

/// Decides whether a SIP server is inside the Frantic subnets.
/// Mirrors android `org.linphone.frantic.SubnetLock`.
/// Every address must be IPv4 and inside one allowed CIDR. Any IPv6 address fails the lock.
enum SubnetLock {
	private static let hostPattern = "^[A-Za-z0-9.-]+$"

	static func parseCidrList(_ csv: String) -> [Ipv4Cidr] {
		return csv.split(separator: ",")
			.map { $0.trimmingCharacters(in: .whitespaces) }
			.filter { !$0.isEmpty }
			.compactMap { Ipv4Cidr.parse($0) }
	}

	/// Strips a SIP URI down to the host: scheme, brackets, user, port, and URI parameters.
	static func normalizeHost(_ raw: String) -> String {
		var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
		if value.isEmpty { return "" }
		if value.hasPrefix("<") { value.removeFirst() }
		if value.hasSuffix(">") { value.removeLast() }
		value = value.trimmingCharacters(in: .whitespaces)
		if let index = value.firstIndex(of: ";") { value = String(value[..<index]) }
		if let index = value.firstIndex(of: "?") { value = String(value[..<index]) }
		value = value.trimmingCharacters(in: .whitespaces)
		let lower = value.lowercased()
		if lower.hasPrefix("sips:") {
			value = String(value.dropFirst(5))
		} else if lower.hasPrefix("sip:") {
			value = String(value.dropFirst(4))
		}
		value = value.trimmingCharacters(in: .whitespaces)
		if let index = value.lastIndex(of: "@") {
			value = String(value[value.index(after: index)...])
		}
		value = value.trimmingCharacters(in: .whitespaces)
		if value.hasPrefix("[") {
			// Bracketed IPv6 literal. Keep it so the lock rejects it.
			return value.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
		}
		if let colon = value.lastIndex(of: ":"), colon != value.startIndex,
		   value.firstIndex(of: ":") == colon {
			let port = value[value.index(after: colon)...]
			if !port.isEmpty && port.allSatisfy({ $0.isNumber && $0.isASCII }) {
				value = String(value[..<colon])
			}
		}
		while value.hasSuffix(".") { value.removeLast() }
		return value.trimmingCharacters(in: .whitespaces)
	}

	static func isIpv4Literal(_ host: String) -> Bool {
		return parseIpv4(host) != nil
	}

	/// Strict dotted-decimal IPv4. Rejects leading zeros, like the Android lock.
	static func parseIpv4(_ text: String) -> UInt32? {
		let parts = text.split(separator: ".", omittingEmptySubsequences: false)
		guard parts.count == 4 else { return nil }
		var acc: UInt32 = 0
		for part in parts {
			if part.isEmpty || part.count > 3 { return nil }
			if part.count > 1 && part.first == "0" { return nil }
			guard part.allSatisfy({ $0.isNumber && $0.isASCII }),
				  let number = UInt32(part), number <= 255 else { return nil }
			acc = (acc << 8) | number
		}
		return acc
	}

	static func formatIpv4(_ ip: UInt32) -> String {
		return "\((ip >> 24) & 0xFF).\((ip >> 16) & 0xFF).\((ip >> 8) & 0xFF).\(ip & 0xFF)"
	}

	static func evaluate(server: String, resolvedAddresses: [ResolvedAddress], cidrs: [Ipv4Cidr]) -> LockDecision {
		if cidrs.isEmpty {
			return LockDecision(allowed: false, reason: "No allowed subnets are configured")
		}
		let host = normalizeHost(server)
		if host.isEmpty {
			return LockDecision(allowed: false, reason: "SIP server is empty")
		}
		if host.contains(":") {
			return LockDecision(allowed: false, reason: "IPv6 address [\(host)] is outside the allowed IPv4 subnets")
		}
		if let literal = parseIpv4(host) {
			if cidrs.contains(where: { $0.contains(literal) }) {
				return LockDecision(allowed: true, reason: "Raw IP \(host) is inside an allowed subnet")
			}
			return LockDecision(allowed: false, reason: "Raw IP \(host) is outside the allowed subnets")
		}
		if host.range(of: hostPattern, options: .regularExpression) == nil {
			return LockDecision(allowed: false, reason: "SIP server [\(host)] is not a valid host name")
		}
		if resolvedAddresses.isEmpty {
			return LockDecision(allowed: false, reason: "SIP server [\(host)] did not resolve")
		}
		var rejected: [String] = []
		for address in resolvedAddresses {
			let text = address.text.trimmingCharacters(in: .whitespaces)
			if address.isIpv6 {
				rejected.append(text)
				continue
			}
			guard let ip = parseIpv4(text), cidrs.contains(where: { $0.contains(ip) }) else {
				rejected.append(text)
				continue
			}
		}
		if !rejected.isEmpty {
			return LockDecision(
				allowed: false,
				reason: "SIP server [\(host)] resolved to an address outside the allowed subnets: \(rejected)"
			)
		}
		return LockDecision(allowed: true, reason: "Every address for [\(host)] is inside an allowed subnet")
	}

	/// Resolves a host with getaddrinfo and returns every AF_INET and AF_INET6 address.
	/// An IPv4 literal returns itself. An IPv6 literal returns itself marked as IPv6.
	static func resolve(_ host: String) -> [ResolvedAddress] {
		let normalized = normalizeHost(host)
		if normalized.isEmpty { return [] }
		if isIpv4Literal(normalized) {
			return [ResolvedAddress(text: normalized, isIpv6: false)]
		}
		if normalized.contains(":") {
			return [ResolvedAddress(text: normalized, isIpv6: true)]
		}
		var hints = addrinfo()
		hints.ai_family = AF_UNSPEC
		hints.ai_socktype = 0
		var result: UnsafeMutablePointer<addrinfo>?
		let status = normalized.withCString { getaddrinfo($0, nil, &hints, &result) }
		guard status == 0, let first = result else {
			return []
		}
		defer { freeaddrinfo(first) }
		var addresses: [ResolvedAddress] = []
		var node: UnsafeMutablePointer<addrinfo>? = first
		while let current = node {
			if let sockaddrPointer = current.pointee.ai_addr {
				var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
				let family = current.pointee.ai_family
				if family == AF_INET || family == AF_INET6 {
					let rc = getnameinfo(
						sockaddrPointer,
						current.pointee.ai_addrlen,
						&buffer,
						socklen_t(buffer.count),
						nil,
						0,
						NI_NUMERICHOST
					)
					if rc == 0 {
						var text = String(cString: buffer)
						// Drop an IPv6 scope suffix such as %en0.
						if let percent = text.firstIndex(of: "%") { text = String(text[..<percent]) }
						let entry = ResolvedAddress(text: text, isIpv6: family == AF_INET6)
						if !addresses.contains(entry) {
							addresses.append(entry)
						}
					}
				}
			}
			node = current.pointee.ai_next
		}
		return addresses
	}
}
