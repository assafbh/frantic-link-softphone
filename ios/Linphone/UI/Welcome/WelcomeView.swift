import SwiftUI

struct WelcomeView: View {

	var body: some View {
		NavigationView {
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
			.navigationTitle("")
			.navigationBarHidden(true)
			.edgesIgnoringSafeArea(.bottom)
			.edgesIgnoringSafeArea(.horizontal)
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	func innerScrollView(geometry: GeometryProxy) -> some View {
		VStack(spacing: 16) {
			Spacer()

			Image("frantic-brand-icon")
				.resizable()
				.scaledToFit()
				.frame(width: 96, height: 96)
				.cornerRadius(22)
				.shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)

			Text("welcome_page_title")
				.default_text_style_800(styleSize: 28)
				.multilineTextAlignment(.center)
				.padding(.horizontal, 24)
				.padding(.top, 8)

			Text("welcome_page_1_message")
				.default_text_style(styleSize: 16)
				.foregroundStyle(Color.grayMain2c500)
				.multilineTextAlignment(.center)
				.padding(.horizontal, 32)

			Spacer()

			NavigationLink(destination: {
				PermissionsFragment()
			}, label: {
				Text("assistant_permissions_grant_all_of_them")
					.default_text_style_white_600(styleSize: 20)
					.frame(height: 35)
					.frame(maxWidth: .infinity)
			})
			.padding(.horizontal, 20)
			.padding(.vertical, 10)
			.background(Color.orangeMain500)
			.cornerRadius(60)
			.padding(.horizontal, 24)
			.padding(.bottom, max(geometry.safeAreaInsets.bottom, 24))
			.frame(maxWidth: SharedMainViewModel.shared.maxWidth)
		}
		.frame(minHeight: geometry.size.height)
		.onAppear {
			PermissionManager.shared.havePermissionsAlreadyBeenRequested()
		}
	}
}

#Preview {
	WelcomeView()
}
