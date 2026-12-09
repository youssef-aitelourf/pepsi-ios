import SwiftUI
import WidgetKit

struct PepsiEntry: TimelineEntry {
    let date: Date
}

struct PepsiProvider: TimelineProvider {
    func placeholder(in context: Context) -> PepsiEntry { PepsiEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (PepsiEntry) -> Void) { completion(PepsiEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PepsiEntry>) -> Void) {
        completion(Timeline(entries: [PepsiEntry(date: .now)], policy: .never))
    }
}

struct PepsiWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium:
            mediumWidget
        case .systemSmall:
            smallWidget
        case .accessoryCircular:
            lockScreenCircular
        default:
            smallWidget
        }
    }

    // Gemini / ChatGPT-style rounded action bar + 4 pill shortcuts
    private var mediumWidget: some View {
        VStack(spacing: 12) {
            Link(destination: URL(string: "pepsi://talk")!) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.78, green: 0.90, blue: 1.0), Color(red: 0.44, green: 0.68, blue: 1.0)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 30, height: 30)
                        Image("PepsiAvatar")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 26, height: 26)
                    }

                    Text("Demander à Pepsi…")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))

                    Spacer()

                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.25, green: 0.56, blue: 1.0), Color(red: 0.48, green: 0.36, blue: 0.98)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                        Image(systemName: "mic.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.11), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
            }

            HStack(spacing: 8) {
                widgetPill(icon: "mic.fill", label: "Parler", tint: Color(red: 0.35, green: 0.65, blue: 1.0), url: "pepsi://talk")
                widgetPill(icon: "plus.bubble.fill", label: "Nouveau", tint: Color(red: 0.65, green: 0.48, blue: 1.0), url: "pepsi://new")
                widgetPill(icon: "house.fill", label: "Maison", tint: Color(red: 0.30, green: 0.84, blue: 0.62), url: "pepsi://home")
                widgetPill(icon: "keyboard", label: "Écrire", tint: Color(red: 1.0, green: 0.65, blue: 0.32), url: "pepsi://type")
            }
        }
        .padding(4)
    }

    private func widgetPill(icon: String, label: String, tint: Color, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7)
            )
        }
    }

    private var smallWidget: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(red: 0.62, green: 0.82, blue: 1.0))
                        .frame(width: 26, height: 26)
                    Image("PepsiAvatar")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                }
                Text("Pepsi")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
            }

            Link(destination: URL(string: "pepsi://talk")!) {
                HStack(spacing: 6) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text("Parler")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.24, green: 0.54, blue: 1.0), Color(red: 0.46, green: 0.36, blue: 0.98)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Capsule()
                )
            }

            HStack(spacing: 6) {
                Link(destination: URL(string: "pepsi://new")!) {
                    Image(systemName: "plus.bubble.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.11), in: Capsule())
                }
                Link(destination: URL(string: "pepsi://home")!) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.35, green: 0.86, blue: 0.65))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.11), in: Capsule())
                }
            }
        }
        .padding(2)
    }

    private var lockScreenCircular: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: "mic.fill")
                .font(.system(size: 20, weight: .semibold))
        }
        .widgetURL(URL(string: "pepsi://talk")!)
    }
}

@main
struct PepsiWidgetBundle: WidgetBundle {
    var body: some Widget {
        PepsiQuickWidget()
    }
}

struct PepsiQuickWidget: Widget {
    let kind = "PepsiQuickWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PepsiProvider()) { _ in
            PepsiWidgetView()
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.10, blue: 0.17), Color(red: 0.13, green: 0.11, blue: 0.23)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Pepsi")
        .description("Lance le micro, une nouvelle commande ou contrôle la maison en un tap.")
        .supportedFamilies([.systemMedium, .systemSmall, .accessoryCircular])
    }
}
