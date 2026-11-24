//
//  SplashView.swift
//  SAAYR
//
//  The launch splash, played over whatever the app opens to. It follows the
//  prototype in the Figma file:
//
//    01 BG         plain brand teal (the launch screen is the same colour, so
//                  the hand-off from iOS is seamless)
//    → 400 ms, then 600 ms "ease in back"
//    02 Logo       the wordmark — Latin in English, Arabic in Arabic
//    → 600 ms, then 600 ms ease-in
//    03 Transition the screen colour floods out from beside the logo and
//                  covers everything
//
//  after which the splash fades away to reveal the screen underneath.
//

import SwiftUI

struct SplashView: View {
    var isArabic: Bool
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoShown = false
    @State private var flooded = false

    /// "dots" in the 02 Logo frame: where the flood starts, as a fraction of
    /// the screen.
    private let floodOrigin = UnitPoint(x: 0.36, y: 0.545)

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AuthTheme.splash

                logo(in: proxy.size)
                    .opacity(logoShown && !flooded ? 1 : 0)
                    .scaleEffect(logoShown ? 1 : 0.92)

                flood(in: proxy.size)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(isArabic ? "سيّر" : "Saayr"))
        .task { await play() }
    }

    @ViewBuilder
    private func logo(in size: CGSize) -> some View {
        if isArabic {
            // The Arabic mark is drawn across the whole frame and bleeds off
            // both edges, so it's laid out like a full-bleed picture.
            Image("SaayrLogoAR")
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            Image("SaayrLogoEN")
                .resizable()
                .scaledToFit()
                .frame(width: min(280, size.width - 80))
        }
    }

    private func flood(in size: CGSize) -> some View {
        let origin = CGPoint(x: size.width * floodOrigin.x, y: size.height * floodOrigin.y)
        // Far enough to reach the furthest corner.
        let reach = [CGPoint.zero, CGPoint(x: size.width, y: 0),
                     CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
            .map { hypot($0.x - origin.x, $0.y - origin.y) }
            .max() ?? 0

        return Circle()
            .fill(AuthTheme.screen)
            .frame(width: reach * 2, height: reach * 2)
            .scaleEffect(flooded ? 1 : 0.03)
            .opacity(flooded ? 1 : 0)
            .position(origin)
    }

    private func play() async {
        if reduceMotion {
            logoShown = true
            try? await Task.sleep(nanoseconds: 900_000_000)
            onFinished()
            return
        }

        try? await Task.sleep(nanoseconds: 400_000_000)
        withAnimation(.timingCurve(0.36, 0, 0.66, -0.56, duration: 0.6)) { logoShown = true }

        try? await Task.sleep(nanoseconds: 1_200_000_000)   // 600 ms animation + 600 ms hold
        withAnimation(.easeIn(duration: 0.6)) { flooded = true }

        try? await Task.sleep(nanoseconds: 600_000_000)
        onFinished()
    }
}

#Preview("English") {
    SplashView(isArabic: false, onFinished: {})
}

#Preview("Arabic") {
    SplashView(isArabic: true, onFinished: {})
}
