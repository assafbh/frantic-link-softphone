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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ProvisioningLinkTest {
    private val domain = "sip.frantic.link"

    @Test
    fun parsesCustomSchemeWithLongKeys() {
        val credentials = ProvisioningLink.parse(
            "frantic://provision?username=alice&password=s3cret&display_name=Alice%20Ext",
            domain
        )
        assertEquals("alice", credentials?.username)
        assertEquals("s3cret", credentials?.password)
        assertEquals("Alice Ext", credentials?.displayName)
        assertTrue(credentials.toString().contains("alice"))
        assertTrue(!credentials.toString().contains("s3cret"))
    }

    @Test
    fun parsesShortKeysAndHttpsLink() {
        val custom = ProvisioningLink.parse("frantic://provision?u=1001&p=pw&n=Front%20Desk", domain)
        assertEquals("1001", custom?.username)
        assertEquals("pw", custom?.password)
        assertEquals("Front Desk", custom?.displayName)

        val https = ProvisioningLink.parse(
            "https://frantic.link/provision?username=bob&password=hunter2",
            domain
        )
        assertEquals("bob", https?.username)
        assertNull(https?.displayName)

        val shortPath = ProvisioningLink.parse(
            "https://frantic.link/p?u=bob&p=hunter2",
            domain
        )
        assertEquals("bob", shortPath?.username)
    }

    @Test
    fun rejectsMissingPasswordPushServerOverrideAndCleartextHttp() {
        assertNull(ProvisioningLink.parse("frantic://provision?username=alice", domain))
        assertNull(ProvisioningLink.parse("frantic://provision?u=alice&p=", domain))
        assertNull(
            ProvisioningLink.parse(
                "frantic://provision?u=alice&p=pw&proxy=sip.example.com",
                domain
            )
        )
        assertNull(
            ProvisioningLink.parse(
                "https://frantic.link/provision?u=alice&p=pw&outbound_proxy=203.0.113.9",
                domain
            )
        )
        assertNull(
            ProvisioningLink.parse(
                "http://frantic.link/provision?u=alice&p=pw",
                domain
            )
        )
        assertNull(ProvisioningLink.parse("https://evil.example/provision?u=alice&p=pw", domain))
        assertNull(ProvisioningLink.parse("sip:alice@sip.frantic.link", domain))
    }

    @Test
    fun readsAPerPbxDomainForTheSubnetLockToCheck() {
        val byDomain = ProvisioningLink.parse(
            "frantic://provision?u=alice&p=pw&domain=sip.example.com",
            domain
        )
        assertEquals("sip.example.com", byDomain?.domain)

        val byServer = ProvisioningLink.parse(
            "https://frantic.link/provision?u=212&p=pw&server=208.89.96.104",
            domain
        )
        assertEquals("212", byServer?.username)
        assertEquals("208.89.96.104", byServer?.domain)

        val none = ProvisioningLink.parse("frantic://provision?u=alice&p=pw", domain)
        assertNull(none?.domain)

        assertNull(
            ProvisioningLink.parse(
                "frantic://provision?u=alice&p=pw&domain=a.example.com&host=b.example.com",
                domain
            )
        )
    }

    @Test
    fun ignoresAServerParameterThatMatchesTheLockedDomain() {
        val credentials = ProvisioningLink.parse(
            "frantic://provision?u=alice&p=pw&domain=sip:sip.frantic.link",
            domain
        )
        assertEquals("alice", credentials?.username)
    }
}
