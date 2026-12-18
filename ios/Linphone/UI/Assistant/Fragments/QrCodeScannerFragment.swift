import AVFoundation
import SwiftUI

struct QrCodeScannerFragment: View {

	@ObservedObject private var coreContext = CoreContext.shared
	@StateObject private var accountLoginViewModel = AccountLoginViewModel()

	@Environment(\.dismiss) var dismiss

	@State var scanResult = String(localized: "assistant_qr_scanner_prompt")
	@State private var isFlashlightOn = false

	var body: some View {
		ZStack(alignment: .top) {
			QRScanner(result: $scanResult)

			VStack {
				HStack {
					Button {
						setFlashlight(on: false)
						dismiss()
					} label: {
						Image("caret-left")
							.renderingMode(.template)
							.resizable()
							.foregroundStyle(Color.white)
							.frame(width: 25, height: 25, alignment: .leading)
							.padding(.all, 10)
					}

					Spacer()

					Button {
						toggleFlashlight()
					} label: {
						Text("assistant_qr_flashlight")
							.default_text_style_white_600(styleSize: 15)
							.padding(.horizontal, 14)
							.padding(.vertical, 8)
							.background(isFlashlightOn ? Color.orangeMain500 : Color.black.opacity(0.55))
							.cornerRadius(20)
					}
				}
				.padding(.horizontal, 16)
				.padding(.top, 56)

				Text(scanResult)
					.default_text_style_white_800(styleSize: 18)
					.multilineTextAlignment(.center)
					.padding(.horizontal, 28)
					.padding(.top, 24)
					.shadow(color: Color.black.opacity(0.6), radius: 4, x: 0, y: 1)

				Spacer()

				NavigationLink(destination: {
					ThirdPartySipAccountLoginFragment(accountLoginViewModel: accountLoginViewModel)
				}, label: {
					Text("assistant_qr_enter_manually")
						.underline()
						.default_text_style_white_600(styleSize: 15)
						.padding(.horizontal, 18)
						.padding(.vertical, 10)
						.background(Color.black.opacity(0.55))
						.cornerRadius(20)
				})
				.padding(.bottom, 48)
			}
		}
		.edgesIgnoringSafeArea(.all)
		.navigationBarHidden(true)
		.onAppear {
			coreContext.codeScannerIsOpen = true
		}
		.onDisappear {
			setFlashlight(on: false)
			coreContext.codeScannerIsOpen = false
		}
	}

	private func toggleFlashlight() {
		setFlashlight(on: !isFlashlightOn)
	}

	private func setFlashlight(on: Bool) {
		guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
			isFlashlightOn = false
			return
		}
		do {
			try device.lockForConfiguration()
			device.torchMode = on ? .on : .off
			device.unlockForConfiguration()
			isFlashlightOn = on
		} catch {
			isFlashlightOn = false
		}
	}
}

#Preview {
	QrCodeScannerFragment()
}
