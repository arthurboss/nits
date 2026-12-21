import AppKit
import SwiftUI

struct AboutView: View {
    @State private var showAcknowledgements = false

    private let features: [Feature] = [
        Feature(
            id: 0,
            systemImage: "rectangle.on.rectangle",
            title: "Resolutions & refresh",
            detail: "Every mode macOS exposes, per display."
        ),
        Feature(
            id: 1,
            systemImage: "sun.max",
            title: "Brightness to black",
            detail: "Native, DDC/CI, or software dimming."
        ),
        Feature(
            id: 2,
            systemImage: "sparkles",
            title: "HiDPI anywhere",
            detail: "Hidden modes and persistent overrides."
        ),
        Feature(
            id: 3,
            systemImage: "bookmark",
            title: "Display memory",
            detail: "Restores modes and arrangement on reconnect."
        ),
        Feature(
            id: 4,
            systemImage: "laptopcomputer.slash",
            title: "Built-in off",
            detail: "Turn off the MacBook panel with an external display."
        ),
        Feature(
            id: 5,
            systemImage: "menubar.rectangle",
            title: "Menu bar first",
            detail: "No Dock icon, no clutter, no telemetry."
        ),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                description
                featuresGrid
                links
                acknowledgements
                footer
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 18) {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 84, height: 84)
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text("Nits")
                    .font(.system(size: 28, weight: .bold))
                Text("Display control for macOS")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    BadgeView(text: "Version \(AppVersion.display)", style: .accent)
                    BadgeView(text: "MIT licensed")
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowSurface(cornerRadius: 16)
    }

    private var appIcon: NSImage {
        NSApp.applicationIconImage ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
    }

    private var description: some View {
        Text("A free, open-source menu bar app for resolutions, refresh rates, HiDPI, brightness, display memory, and turning off the built-in display.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 2)
    }

    private var featuresGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10, alignment: .top),
                GridItem(.flexible(), spacing: 10, alignment: .top),
            ],
            spacing: 10
        ) {
            ForEach(features) { feature in
                FeatureView(feature: feature)
            }
        }
    }

    private var links: some View {
        HStack(spacing: 10) {
            Link(destination: URL(string: "https://github.com/arthurboss/nits")!) {
                Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            Link(destination: URL(string: "https://github.com/arthurboss/nits/tree/main/docs/howto")!) {
                Label("Documentation", systemImage: "book")
            }
            Link(destination: URL(string: "https://github.com/arthurboss/nits/blob/main/LICENSE")!) {
                Label("MIT License", systemImage: "doc.text")
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .font(.callout)
    }

    private var acknowledgements: some View {
        DisclosureGroup(isExpanded: $showAcknowledgements) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Nits builds on ideas and MIT-licensed code from these projects:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                AcknowledgementRow(
                    name: "Crisp",
                    detail: "HiDPI overrides and display toggling",
                    url: "https://github.com/didriksg/Crisp"
                )
                AcknowledgementRow(
                    name: "MonitorControl",
                    detail: "DDC/CI brightness on Apple Silicon",
                    url: "https://github.com/MonitorControl/MonitorControl"
                )
                AcknowledgementRow(
                    name: "displayplacer",
                    detail: "Private display mode table and transaction ordering",
                    url: "https://github.com/jakehilborn/displayplacer"
                )
                AcknowledgementRow(
                    name: "m1ddc",
                    detail: "I2C and AV service access",
                    url: "https://github.com/waydabber/m1ddc"
                )
                AcknowledgementRow(
                    name: "Sparkle",
                    detail: "Secure, free update distribution",
                    url: "https://github.com/sparkle-project/Sparkle"
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
        } label: {
            Label("Acknowledgements", systemImage: "heart")
                .font(.subheadline.weight(.semibold))
        }
        .padding(14)
        .rowSurface(cornerRadius: 14)
    }

    private var footer: some View {
        Text("No telemetry and no network requests except the update check.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
    }
}

private struct Feature: Identifiable {
    let id: Int
    let systemImage: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
}

private struct FeatureView: View {
    let feature: Feature

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            IconTile(systemImage: feature.systemImage, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(feature.title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(feature.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .rowSurface(cornerRadius: 12)
    }
}

private struct AcknowledgementRow: View {
    let name: String
    let detail: String
    let url: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Link(name, destination: URL(string: url)!)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
