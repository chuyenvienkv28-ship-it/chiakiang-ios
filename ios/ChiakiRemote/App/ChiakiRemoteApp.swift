import SwiftUI

@main
struct ChiakiRemoteApp: App {
	@StateObject private var store = ConsoleStore()

	init() { ck_global_init() }

	var body: some Scene {
		WindowGroup {
			ConsoleListView().environmentObject(store)
		}
	}
}
