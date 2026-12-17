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
import org.linphone.core.tools.Log

object FranticConfigLoader {
    private const val TAG = "[Frantic Config]"
    private const val ASSET = "frantic.properties"

    @Volatile
    private var cached: FranticLockConfig? = null

    fun load(context: Context): FranticLockConfig {
        cached?.let { return it }
        synchronized(this) {
            cached?.let { return it }
            val parsed = try {
                context.assets.open(ASSET).bufferedReader().use { reader ->
                    FranticLockConfig.parse(reader.readText())
                }
            } catch (exception: Exception) {
                Log.e("$TAG Failed to read $ASSET, registration will be refused: $exception")
                FranticLockConfig(
                    domain = "invalid.invalid",
                    transport = "tls",
                    outboundProxy = "invalid.invalid",
                    outboundProxyPort = 5061,
                    allowedCidrs = emptyList(),
                    sourceUrl = "",
                    pushProvider = "fcm"
                )
            }
            cached = parsed
            return parsed
        }
    }
}
