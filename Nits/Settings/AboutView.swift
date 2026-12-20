import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 18) {
            header

            Text("A free, open-source menu bar app for resolutions, refresh rates, HiDPI, brightness, display memory, and turning off the built-in display.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            links

            Divider()

            acknowledgements

            Spacer(minLength: 0)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: "display")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 76, height: 76)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.separator, lineWidth: 0.5)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Nits")
                    .font(.title2.weight(.semibold))
                Text("Display control for macOS")
                    .foregroundStyle(.secondary)
                Text(verbatim: "Version \(AppVersion.display)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
    }

    private var links: some View {
        HStack(spacing: 18) {
            Link("GitHub", destination: URL(string: "https://github.com/arthurboss/nits")!)
            Link("MIT License", destination: URL(string: "https://github.com/arthurboss/nits/blob/main/LICENSE")!)
            Link("Documentation", destination: URL(string: "https://github.com/arthurboss/nits/tree/main/docs/howto")!)
            Spacer()
        }
        .font(.callout)
    }

    private var acknowledgements: some View {
        DisclosureGroup("Acknowledgements") {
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

                Text("Nits has no telemetry and makes no network requests except the update check.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
        .font(.callout)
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
