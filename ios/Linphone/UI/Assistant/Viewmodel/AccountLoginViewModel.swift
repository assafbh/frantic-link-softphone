/*
 * Copyright (c) 2010-2023 Belledonne Communications SARL.
 *
 * This file is part of Linphone
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import linphonesw
import SwiftUI

class AccountLoginViewModel: ObservableObject {
	
	private var coreContext = CoreContext.shared
	
	@Published var username: String = ""
	@Published var passwd: String = ""
	@Published var domain: String = "sip.frantic.link"
	@Published var displayName: String = ""
	@Published var transportType: String = "TLS"
	@Published var authId: String = ""
	@Published var sipProxyUrl: String = ""
	@Published var outboundProxy: String = "sip:push.frantic.link:5061;transport=tls"
	
	private var mCoreDelegate: CoreDelegate!
	
	init() {}
	
	func login() {
		coreContext.doOnCoreQueue { core in
			guard self.coreContext.networkStatusIsConnected else {
				DispatchQueue.main.async {
					self.coreContext.loggingInProgress = false
					ToastViewModel.shared.show("Unavailable_network")
				}
				return
			}
			if let assistantLinphone = Bundle.main.path(forResource: "assistant_third_party_default_values", ofType: nil) {
				core.loadConfigFromXml(xmlUri: assistantLinphone)
			}

			// frantic.link lock: the subnet check runs before the account is created.
			// The domain defaults to sip.frantic.link. A per-PBX server is allowed only
			// when every DNS address is inside the frantic.link IPv4 subnets.
			let result = FranticAccountSetup.create(
				core: core,
				usernameRaw: self.username,
				passwordRaw: self.passwd,
				displayNameRaw: self.displayName,
				authIdRaw: self.authId,
				domainRaw: self.domain
			)
			guard let account = result.account, let identity = account.params?.identityAddress?.clone() else {
				let message = result.error ?? "Cannot create the account."
				Log.error("[Frantic Account] Manual login refused: \(message)")
				DispatchQueue.main.async {
					self.coreContext.loggingInProgress = false
					ToastViewModel.shared.show(message, duration: 4.0)
				}
				return
			}

			self.mCoreDelegate = CoreDelegateStub(onAccountRegistrationStateChanged: { (core: Core, account: Account, state: RegistrationState, message: String) in
				guard account.params?.identityAddress?.weakEqual(address2: identity) == true else { return }

				Log.info("New registration state is \(state) for user id " +
						 "\( String(describing: account.params?.identityAddress?.asString())) = \(message)\n")

				switch state {
				case .Ok:
					core.removeDelegate(delegate: self.mCoreDelegate)
				case .Failed:  // If registration failed, remove account from core
					if let authInfo = account.findAuthInfo() {
						core.removeAuthInfo(info: authInfo)
					}

					Log.warn("Registration failed for account \(account.displayName()), deleting it from core")
					core.removeAccountWithData(account: account)

					if self.coreContext.networkStatusIsConnected {
						DispatchQueue.main.async {
							// If network is disconnected, a toast message with key "Unavailable_network" should already be displayed
							ToastViewModel.shared.show("Registration_failed")
						}
					}
					core.removeDelegate(delegate: self.mCoreDelegate)
				default:
					break
				}
			})

			core.addDelegate(delegate: self.mCoreDelegate)

			DispatchQueue.main.async {
				self.domain = "sip.frantic.link"
				self.transportType = "TLS"
				self.authId = ""
				self.outboundProxy = "sip:push.frantic.link:5061;transport=tls"
			}
		}
	}
	
	func unregister() {
		coreContext.doOnCoreQueue { core in
			// Here we will disable the registration of our Account
			if let account = core.defaultAccount {
				
				let params = account.params
				// Returned params object is const, so to make changes we first need to clone it
				let clonedParams = params?.clone()
				
				// Now let's make our changes
				clonedParams?.registerEnabled = false
				
				// And apply them
				account.params = clonedParams
			}
		}
	}
	
	func delete() {
		coreContext.doOnCoreQueue { core in
			// To completely remove an Account
			if let account = core.defaultAccount {
				core.removeAccountWithData(account: account)
				
				// To remove all accounts use
				core.clearAccounts()
				
				// Same for auth info
				core.clearAllAuthInfo()
			}
		}
	}
}
