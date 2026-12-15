import SwiftUI
import StoreKit

/// Annual is preselected: after a year, 44% of annual subscribers stay vs 17% of monthly (Trends.vc).
struct PaywallView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = Store.annualID
    @State private var purchasing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Review every day like a grandmaster")
                        .font(.largeTitle.bold())
                    VStack(alignment: .leading, spacing: 10) {
                        feature("exclamationmark.triangle", "Blunders: when you drifted, for how long, and what it cost")
                        feature("star", "The best move you missed, with the score it would have given you")
                        feature("chart.xyaxis.line", "Your score hour by hour")
                        feature("calendar", "Weekly trends")
                    }

                    if store.loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if store.products.isEmpty {
                        VStack(spacing: 8) {
                            Text("Subscriptions aren't available right now.").foregroundStyle(.secondary)
                            Button("Try again") { Task { await store.load() } }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 10) {
                            if let annual = store.annual { planRow(annual, badge: "Best value") }
                            if let monthly = store.monthly { planRow(monthly, badge: nil) }
                        }
                        if let product = selected {
                            Button {
                                Task {
                                    purchasing = true
                                    await store.purchase(product)
                                    purchasing = false
                                    if store.isPro { dismiss() }
                                }
                            } label: {
                                Group {
                                    if purchasing { ProgressView() } else {
                                        Text(store.trialText(for: product).map { "Start \($0)" } ?? "Subscribe")
                                    }
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(purchasing)

                            Text(finePrint(product))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    Button("Restore purchases") { Task { await store.restore(); if store.isPro { dismiss() } } }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } }
            }
            .alert(store.errorMessage ?? "", isPresented: Binding(
                get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } }
            )) { Button("OK", role: .cancel) {} }
        }
    }

    private var selected: Product? { store.products.first { $0.id == selectedID } }

    private func feature(_ icon: String, _ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon).foregroundStyle(Color.accentColor) }
    }

    private func planRow(_ product: Product, badge: String?) -> some View {
        let isSelected = product.id == selectedID
        return Button { selectedID = product.id } label: {
            HStack {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(product.subscription?.subscriptionPeriod.unit == .year ? "Yearly" : "Monthly").font(.headline)
                        if let badge {
                            Text(badge).font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                        }
                    }
                    if product.subscription?.subscriptionPeriod.unit == .year {
                        Text("\((product.price / 12).formatted(product.priceFormatStyle)) / month")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(product.displayPrice).font(.headline)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(isSelected ? Color.accentColor : .secondary.opacity(0.3), lineWidth: isSelected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func finePrint(_ product: Product) -> String {
        let period = product.subscription?.subscriptionPeriod.unit == .year ? "year" : "month"
        let then = "\(product.displayPrice)/\(period)"
        if let trial = store.trialText(for: product) {
            return "\(trial.capitalizedFirst), then \(then). Cancel anytime in Settings at least 24 hours before the trial ends and you won't be charged."
        }
        return "\(then), renews automatically. Cancel anytime in Settings."
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
