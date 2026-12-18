import SwiftUI

struct LoginFragment: View {

	@ObservedObject private var coreContext = CoreContext.shared
	@StateObject private var accountLoginViewModel = AccountLoginViewModel()

	@State var isShowHelpFragment = false

	var isShowBack = false
	var onBackPressed: (() -> Void)?

	var body: some View {
		NavigationView {
			ZStack {
				GeometryReader { geometry in
					if #available(iOS 16.4, *) {
						ScrollView(.vertical) {
							innerScrollView(geometry: geometry)
						}
						.scrollBounceBehavior(.basedOnSize)
					} else {
						ScrollView(.vertical) {
							innerScrollView(geometry: geometry)
						}
					}
				}

				if isShowHelpFragment {
					HelpFragment(
						isShowHelpFragment: $isShowHelpFragment
					)
					.transition(.move(edge: .trailing))
					.zIndex(3)
				}

				if coreContext.loggingInProgress {
					PopupLoadingView()
						.background(.black.opacity(0.65))
				}
			}
			.navigationTitle("")
			.navigationBarHidden(true)
			.edgesIgnoringSafeArea(.bottom)
			.edgesIgnoringSafeArea(.horizontal)
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	func innerScrollView(geometry: GeometryProxy) -> some View {
		VStack {
			HStack {
				if isShowBack {
					Image("caret-left")
						.renderingMode(.template)
						.resizable()
						.foregroundStyle(Color.grayMain2c500)
						.frame(width: 25, height: 25)
						.padding(.all, 10)
						.onTapGesture {
							withAnimation {
								onBackPressed?()
							}
						}
				} else {
					Color.clear
						.frame(width: 25, height: 25)
						.padding(.all, 10)
				}

				Spacer()

				Button {
					withAnimation {
						isShowHelpFragment = true
					}
				} label: {
					HStack {
						Image("question")
							.renderingMode(.template)
							.resizable()
							.foregroundStyle(Color.grayMain2c500)
							.frame(width: 20, height: 20)

						Text("help_title")
							.foregroundStyle(Color.grayMain2c500)
							.default_text_style_orange_600(styleSize: 15)
							.frame(height: 35)
					}
					.padding(.horizontal, 20)
				}
			}
			.frame(width: geometry.size.width)
			.padding(.top, 10)

			Spacer()

			VStack(spacing: 16) {
				Image("frantic-brand-icon")
					.resizable()
					.scaledToFit()
					.frame(width: 96, height: 96)
					.cornerRadius(22)
					.shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)

				Text("welcome_page_title")
					.default_text_style_800(styleSize: 28)
					.multilineTextAlignment(.center)
					.padding(.top, 8)

				Text("welcome_page_subtitle")
					.default_text_style(styleSize: 16)
					.foregroundStyle(Color.grayMain2c500)
					.multilineTextAlignment(.center)
					.padding(.horizontal, 16)
			}
			.padding(.bottom, 36)

			VStack(spacing: 18) {
				NavigationLink(destination: {
					QrCodeScannerFragment()
				}, label: {
					HStack(spacing: 10) {
						Image("qr-code")
							.renderingMode(.template)
							.resizable()
							.foregroundStyle(Color.white)
							.frame(width: 20, height: 20)

						Text("assistant_scan_qr_code")
							.default_text_style_white_600(styleSize: 20)
							.frame(height: 35)
					}
					.frame(maxWidth: .infinity)
				})
				.padding(.horizontal, 20)
				.padding(.vertical, 10)
				.background(Color.orangeMain500)
				.cornerRadius(60)

				NavigationLink(destination: {
					ThirdPartySipAccountLoginFragment(accountLoginViewModel: accountLoginViewModel)
				}, label: {
					Text("assistant_login_third_party_sip_account")
						.underline()
						.default_text_style_600(styleSize: 15)
						.foregroundStyle(Color.grayMain2c500)
						.padding(.vertical, 8)
				})
			}
			.frame(maxWidth: SharedMainViewModel.shared.maxWidth)
			.padding(.horizontal, 24)

			Spacer()
		}
		.frame(minHeight: geometry.size.height)
	}
}

#Preview {
	LoginFragment()
}
