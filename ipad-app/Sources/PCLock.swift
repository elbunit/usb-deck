import SwiftUI
import UIKit

/// When the PC is locked, the iPad goes dark (screen to black). When the PC is unlocked,
/// the brightness comes back so the iPad "lights up" again. iOS can't force a slept screen
/// awake, so we keep the display on but black, which restores instantly on unlock.
struct PCLockedOverlay: View {
    @State private var prevBrightness: CGFloat = 0.6

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 42))
                    .foregroundColor(.white.opacity(0.22))
                Text("PC i kyçur")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.white.opacity(0.28))
            }
        }
        .transition(.opacity)
        .onAppear {
            prevBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 0.0
        }
        .onDisappear {
            UIScreen.main.brightness = prevBrightness
        }
    }
}
