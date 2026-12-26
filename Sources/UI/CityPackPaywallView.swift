import SwiftUI
import UIKit

/// Sheet shown when a locked city is tapped: the eight paid cities, the App Store price,
/// buy, restore, and close. Landscape-safe; the card scrolls when the screen is short.
struct CityPackPaywallView: View {
    let store: CityPackStore
    let palette: ThemePalette
    let onUnlocked: () -> Void
    let onClose: () -> Void

    @State private var message: String?

    private var accentForeground: Color {
        palette.accent.isLight ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture { if !store.isPurchasing { onClose() } }

            ScrollView(.vertical, showsIndicators: false) {
                card
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: 560, maxHeight: 356)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .task {
            if store.displayPrice == nil { await store.loadProduct() }
        }
        .onChange(of: store.ownsCityPack) { _, owns in
            if owns { onUnlocked() }
        }
    }

    private var card: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.accentColor, palette.secondaryAccentColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 40, height: 40)
                    Image(systemName: "globe.americas.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(accentForeground)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L10n.cityPackTitle)
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(L10n.cityPackFreeBadge)
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundStyle(Color(hex: 0x64DFDF))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(hex: 0x64DFDF).opacity(0.16)))
                            .overlay(Capsule().stroke(Color(hex: 0x64DFDF).opacity(0.45), lineWidth: 0.8))
                    }
                    Text(L10n.cityPackBody)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 6)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .accessibilityLabel(L10n.cityPackClose)
                .disabled(store.isPurchasing)
            }

            cityGrid

            if let message {
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.accentColor)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentColor.opacity(0.14)))
            }

            HStack(spacing: 10) {
                Button {
                    Task { await restore() }
                } label: {
                    HStack(spacing: 5) {
                        if store.isRestoring {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        }
                        Text(L10n.cityPackRestore)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color.white.opacity(0.13)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 0.8))
                }
                .disabled(store.isPurchasing || store.isRestoring)

                Button {
                    Task { await buy() }
                } label: {
                    HStack(spacing: 7) {
                        if store.isPurchasing || store.isLoadingProduct {
                            ProgressView()
                                .controlSize(.small)
                                .tint(accentForeground)
                        } else if store.displayPrice != nil {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 13, weight: .black))
                        }
                        Text(buyLabel)
                            .font(.system(size: 14.5, weight: .black, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [palette.accentColor, palette.accentColor.opacity(0.86)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(Capsule().stroke(.white.opacity(0.32), lineWidth: 0.9))
                    .shadow(color: palette.accentColor.opacity(0.36), radius: 10, x: 0, y: 4)
                }
                // Never show a made-up price. Without one, the button retries the load instead.
                .disabled(store.isLoadingProduct || store.isPurchasing || store.isRestoring)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.08, green: 0.10, blue: 0.15).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.accentColor.opacity(0.10), Color.clear, palette.secondaryAccentColor.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(palette.accentColor.opacity(0.28), lineWidth: 1.1)
        )
        .shadow(color: .black.opacity(0.55), radius: 24, x: 0, y: 12)
    }

    private var cityGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(GameCity.paidCities) { city in
                let accent = Color(hex: city.profile.skyAccentHex)
                let ability = RunAbility.ability(for: city)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(city.profile.shortCode)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(accent)
                        Spacer(minLength: 2)
                        Image(systemName: abilityIcon(ability))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Text(L10n.cityLabel(for: city))
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(L10n.abilityName(ability))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.11))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(accent.opacity(0.42), lineWidth: 0.9)
                )
            }
        }
    }

    private func abilityIcon(_ ability: RunAbility) -> String {
        switch ability {
        case .grow: return "arrow.up.left.and.arrow.down.right"
        case .shrink: return "arrow.down.right.and.arrow.up.left"
        case .slowMotion: return "clock.fill"
        case .springShoes: return "shoe.fill"
        case .umbrellaGlide: return "umbrella.fill"
        case .tripleJump: return "figure.jumprope"
        case .briefcaseGuard: return "briefcase.fill"
        case .magnet: return "dollarsign.arrow.circlepath"
        case .rush: return "bolt.fill"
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

private extension UIColor {
    var isLight: Bool {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.62
    }
}
