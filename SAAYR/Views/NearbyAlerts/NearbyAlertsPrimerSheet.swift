//
//  NearbyAlertsPrimerSheet.swift
//  SAAYR
//
//  Says why SAAYR wants "Always" location before iOS asks. Shown once, right
//  after a first successful check-in — the moment the player has just seen
//  what a check-in is worth — rather than during onboarding, when the request
//  would mean nothing yet.
//

import SwiftUI

struct NearbyAlertsPrimerSheet: View {
    let isEnglish: Bool
    let onTurnOn: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.12))
                    .frame(width: 88, height: 88)
                Image(systemName: "location.circle.fill")
                    .font(.system(size: 44))
                    .foregroundColor(.green)
            }
            .padding(.top, 28)

            VStack(spacing: 10) {
                Text(isEnglish ? "Never miss a check-in" : "لا تفوّت أي تسجيل حضور")
                    .font(.system(size: 22, weight: .bold))
                    .multilineTextAlignment(.center)

                Text(isEnglish
                     ? "Allow location access \"Always\" and we'll let you know when you're near a place you can check in — even when SAAYR is closed. No more than 3 alerts a day."
                     : "اسمح بالوصول إلى الموقع \"دائمًا\" وسننبهك عندما تكون قرب مكان يمكنك تسجيل الحضور فيه، حتى عندما يكون صاير مغلقًا. بحد أقصى 3 تنبيهات يوميًا.")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                Button(action: onTurnOn) {
                    Text(isEnglish ? "Turn on" : "تفعيل")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.green)
                        .cornerRadius(16)
                }

                Button(action: onNotNow) {
                    Text(isEnglish ? "Not now" : "ليس الآن")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
