import SwiftUI
import WebKit

@main
struct StoriesAndChatsApp: App {
    @StateObject private var browser = Browser()

    var body: some Scene {
        WindowGroup {
            ZStack {
                WebScreen(web: browser.web)
                if !browser.isReady {
                    LoadingScreen()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.25), value: browser.isReady)
            .ignoresSafeArea(.keyboard) // the web view makes room for the keyboard itself
            .alert("Couldn't reach Instagram", isPresented: $browser.isOffline) {
                Button("Try again") { browser.retry() }
            } message: {
                Text("Check your internet connection.")
            }
        }
    }
}

/// Puts the browser on screen.
private struct WebScreen: UIViewRepresentable {
    let web: WKWebView

    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
