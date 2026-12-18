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
import Foundation
import SwiftUI
import AVFoundation

struct QRScanner: UIViewControllerRepresentable {
	
	@Binding var result: String
	
	func makeUIViewController(context: Context) -> QRScannerController {
		let controller = QRScannerController()
		controller.delegate = context.coordinator
		
		return controller
	}
	
	func makeCoordinator() -> Coordinator {
		Coordinator($result)
	}
	
	func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {
	}
}

class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
	
	private var coreContext = CoreContext.shared
	
	@Binding var scanResult: String
	private var lastResult: String = ""
	private var handling = false
	
	init(_ scanResult: Binding<String>) {
		self._scanResult = scanResult
		super.init()
	}
	
	func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
		
		// Check if the metadataObjects array is not nil and it contains at least one object.
		if metadataObjects.isEmpty {
			return
		}
		
		// Get the metadata object.
		guard let metadataObj = metadataObjects[0] as? AVMetadataMachineReadableCodeObject else {
			return
		}
		
		guard metadataObj.type == AVMetadataObject.ObjectType.qr,
			  let result = metadataObj.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
			  !result.isEmpty, result != lastResult, !handling else {
			return
		}
		lastResult = result
		
		// Only frantic.link provisioning QR codes are accepted.
		// Remote XML provisioning URLs and any other QR code are rejected.
		switch ProvisioningLink.parse(result) {
		case .notProvisioning:
			showFailure(ProvisioningLink.invalidMessage)
			return
		case .rejected(let message):
			showFailure(message)
			return
		case .credentials:
			break
		}
		
		handling = true
		DispatchQueue.main.async {
			self.scanResult = "Setting up your frantic.link account..."
		}
		coreContext.doOnCoreQueue { core in
			let outcome = FranticProvisioning.apply(raw: result, core: core)
			DispatchQueue.main.async {
				switch outcome {
				case .added:
					self.scanResult = "Account added"
					ToastViewModel.shared.show("Success_account_added", duration: 3.0)
					// Leave the scanner so the logged-in app shows.
					self.coreContext.codeScannerIsOpen = false
				case .failed(let message):
					self.handling = false
					self.showFailure(message)
				}
			}
		}
	}
	
	private func showFailure(_ message: String) {
		DispatchQueue.main.async {
			self.scanResult = message
			ToastViewModel.shared.show(message, duration: 4.0)
			// Allow the same QR code to be scanned again after a short pause.
			DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
				if self.lastResult != "" && !self.handling {
					self.lastResult = ""
				}
			}
		}
	}
}
