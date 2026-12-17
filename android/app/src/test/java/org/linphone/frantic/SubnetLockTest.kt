/*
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

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SubnetLockTest {
    private val cidrs = SubnetLock.parseCidrList(
        "208.89.96.0/24,208.89.97.0/24,208.89.99.0/24,108.175.126.0/24"
    )

    @Test
    fun allowsAddressesInsideEachFranticSubnet() {
        val inside = listOf(
            "208.89.96.0",
            "208.89.96.1",
            "208.89.96.112",
            "208.89.96.255",
            "208.89.97.10",
            "208.89.97.255",
            "208.89.99.0",
            "208.89.99.200",
            "108.175.126.1",
            "108.175.126.255"
        )
        for (ip in inside) {
            val decision = SubnetLock.evaluate(ip, emptyList(), cidrs)
            assertTrue("$ip should be allowed: ${decision.reason}", decision.allowed)
        }
    }

    @Test
    fun rejectsAddressesOutsideTheSubnets() {
        val outside = listOf(
            "208.89.95.255",
            "208.89.98.1",
            "208.89.100.1",
            "108.175.125.255",
            "108.175.127.1",
            "10.0.0.1",
            "8.8.8.8",
            "0.0.0.0"
        )
        for (ip in outside) {
            val decision = SubnetLock.evaluate(ip, emptyList(), cidrs)
            assertFalse("$ip should be rejected: ${decision.reason}", decision.allowed)
        }
    }

    @Test
    fun rejectsRawIpOutsideEvenIfAResolverWouldSayOtherwise() {
        val decision = SubnetLock.evaluate("1.2.3.4", listOf("208.89.96.10"), cidrs)
        assertFalse(decision.allowed)
    }

    @Test
    fun stripsSipUriAndPortFromARawIp() {
        val decision = SubnetLock.evaluate("sip:208.89.96.5:5061;transport=tls", emptyList(), cidrs)
        assertTrue(decision.allowed)
        assertEquals("208.89.96.5", SubnetLock.normalizeHost("<sip:208.89.96.5:5061;transport=tls>"))
    }

    @Test
    fun allowsHostnameWhenEveryResolvedAddressIsInside() {
        val decision = SubnetLock.evaluate(
            "sip.frantic.link",
            listOf("208.89.96.10", "208.89.99.4"),
            cidrs
        )
        assertTrue(decision.reason, decision.allowed)
    }

    @Test
    fun rejectsHostnameWhenAnyResolvedAddressIsOutside() {
        val decision = SubnetLock.evaluate(
            "sip.frantic.link",
            listOf("208.89.96.10", "203.0.113.5"),
            cidrs
        )
        assertFalse(decision.allowed)
    }

    @Test
    fun rejectsHostnameThatDoesNotResolve() {
        val decision = SubnetLock.evaluate("sip.frantic.link", emptyList(), cidrs)
        assertFalse(decision.allowed)
    }

    @Test
    fun rejectsIpv6LiteralAndIpv6Resolution() {
        assertFalse(SubnetLock.evaluate("2001:db8::1", emptyList(), cidrs).allowed)
        val mixed = SubnetLock.evaluate(
            "sip.frantic.link",
            listOf("208.89.96.10", "2001:db8::10"),
            cidrs
        )
        assertFalse(mixed.allowed)
    }

    @Test
    fun rejectsEmptyServerAndLeadingZeroIps() {
        assertFalse(SubnetLock.evaluate("   ", emptyList(), cidrs).allowed)
        assertNull(SubnetLock.parseIpv4("208.089.96.1"))
        assertFalse(SubnetLock.evaluate("208.089.96.1", emptyList(), cidrs).allowed)
    }

    @Test
    fun shippedConfigPinsTheDomainAndTheFourSubnets() {
        val file = listOf(
            File("src/main/assets/frantic.properties"),
            File("app/src/main/assets/frantic.properties")
        ).first { it.isFile }
        val config = FranticLockConfig.parse(file.readText())
        assertEquals("sip.frantic.link", config.domain)
        assertEquals("push.frantic.link", config.proxyHost)
        assertEquals(5061, config.outboundProxyPort)
        assertEquals("tls", config.transport)
        assertEquals("sip:push.frantic.link:5061;transport=tls", config.proxyUri())
        assertEquals("fcm", config.pushProvider)
        assertEquals(
            listOf(
                "208.89.96.0/24",
                "208.89.97.0/24",
                "208.89.99.0/24",
                "108.175.126.0/24"
            ),
            config.allowedCidrs.map { it.toString() }
        )
        assertTrue(config.sourceUrl.startsWith("https://"))
    }
}
