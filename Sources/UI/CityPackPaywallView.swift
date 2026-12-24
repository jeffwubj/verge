import SwiftUI

/// Sheet shown when a locked city is tapped: the eight paid cities, the App Store price,
/// buy, restore, and close. Landscape-safe; the card scrolls when the screen is short.
struct CityPackPaywallView: View {
    let store: CityPackStore
    let palette: ThemePalette
    let onUnlocked: () -> Void
    let onClose: () -> Void

    @State private var message: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { if !store.isPurchasing { onClose() } }

            ScrollView(.vertical, showsIndicators: false) {
                card
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: 460, maxHeight: 320)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .task {
            if store.displayPrice == nil { await store.loadProduct() }
        }
    }

    private var card: some View {
        VStack(spacing: 12) {
            HStack {
                Text(L10n.cityPackTitle)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .accessibilityLabel(L10n.cityPackClose)
                .disabled(store.isPurchasing)
            }

            Text(L10n.cityPackBody)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)

            cityGrid

            if let message {
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.accentColor)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 10) {
                Button {
                    Task { await restore() }
                } label: {
                    Text(L10n.cityPackRestore)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .disabled(store.isPurchasing || store.isRestoring)

                Button {
                    Task { await buy() }
                } label: {
                    HStack(spacing: 6) {
                        if store.isPurchasing || store.isLoadingProduct {
                            ProgressView().tint(.black)
                        }
                        Text(buyLabel)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(palette.accentColor))
                }
                // Never show a made-up price. Without one, the button retries the load instead.
                .disabled(store.isLoadingProduct || store.isPurchasing || store.isRestoring)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.hudBgColor.opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
    }

    private var cityGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(GameCity.paidCities) { city in
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(hex: city.profile.skyAccentHex))
                        .frame(width: 7, height: 7)
                    Text(L10n.cityLabel(for: city))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            }
        }
    }

    private var buyLabel: String {
        if let price = store.displayPrice { return L10n.cityPackBuy(price: price) }
        return store.isLoadingProduct ? L10n.cityPackLoading : L10n.cityPackRetry
    }

    private func buy() async {
        message = nil
        guard store.displayPrice != nil else {
            await store.loadProduct()
            if store.displayPrice == nil { message = L10n.cityPackUnavailable }
            return
        }
        switch await store.purchase() {
        case .unlocked:
            onUnlocked()
        case .pending:
            message = L10n.cityPackPending
        case .cancelled:
            break
        case .unverified:
            message = L10n.cityPackUnverified
        case .failed:
            message = L10n.cityPackUnavailable
        }
    }

    private func restore() async {
        message = nil
        switch await store.restore() {
        case .unlocked:
            onUnlocked()
        case .cancelled:
            break
        default:
            message = L10n.cityPackNothingToRestore
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
