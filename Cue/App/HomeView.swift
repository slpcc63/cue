import CueDomain
import SwiftUI
import UIKit

/// Surfaces from the Doxle UI & Visual Polish Standards (approved Dec 3, 2026):
/// depth from luminance steps, no borders. The approved values are dark-mode only;
/// light mode uses system grouped colors (the light values are still 0.1 proposals).
enum CueSurface {
    static let canvas = Color(
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x0F111A) : .systemGroupedBackground })
    static let card = Color(
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x161926) : .secondarySystemGroupedBackground })
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// One thing at a time: the engine's single recommendation, plus a Why?.
struct HomeView: View {
    let model: AppModel
    @State private var showingSettings = false
    @State private var why: LeavePlan?
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let now = model.clock.now()
                let card = model.output(at: now).recommendation
                ScrollView {
                    NextCard(
                        text: card.text(model.engine.text, now: now),
                        onFix: card.fix.map { fix in { perform(fix) } },
                        onWhy: card.plan.map { plan in { why = plan } }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
            }
            .background(CueSurface.canvas)
            .navigationTitle("Cue")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView(model: model) }
            .sheet(item: $why) { plan in WhyView(plan: plan, text: model.engine.text) }
            #if DEBUG
                .task {
                    // Simulator checks: -CueDemoOpen why|settings
                    try? await Task.sleep(for: .seconds(1))
                    switch UserDefaults.standard.string(forKey: "CueDemoOpen") {
                    case "why": why = model.output(at: model.clock.now()).recommendation.plan
                    case "settings": showingSettings = true
                    default: break
                    }
                }
            #endif
        }
    }

    private func perform(_ fix: CardFix) {
        switch fix {
        case .requestCalendarAccess:
            Task { await model.requestCalendarAccess() }
        case .openSystemSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        case .chooseCalendar:
            showingSettings = true
        }
    }
}

struct NextCard: View {
    let text: CardText
    var onFix: (() -> Void)?
    var onWhy: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("NEXT")
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(.secondary)
            Text(text.headline)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if let detail = text.detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            if onFix != nil || onWhy != nil {
                HStack(spacing: 12) {
                    if let onFix, let title = text.fixTitle {
                        Button(title, action: onFix)
                            .buttonStyle(.borderedProminent)
                            .lineLimit(1)
                    }
                    if let onWhy {
                        Button(action: onWhy) {
                            Label("Why?", systemImage: "questionmark.circle")
                        }
                        .buttonStyle(.bordered)
                        .lineLimit(1)
                    }
                }
                .padding(.top, 12)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CueSurface.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
