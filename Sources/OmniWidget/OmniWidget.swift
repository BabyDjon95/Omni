import WidgetKit
import SwiftUI

struct OmniEntry: TimelineEntry {
    let date: Date
    let dictations: Int
    let clipboard: Int
    let lastDictation: String
    let hotkey: String
}

struct OmniProvider: TimelineProvider {
    func placeholder(in context: Context) -> OmniEntry {
        OmniEntry(date: Date(), dictations: 12, clipboard: 48,
                     lastDictation: WL("Omni готов к работе"), hotkey: "⌥Space")
    }

    func getSnapshot(in context: Context, completion: @escaping (OmniEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OmniEntry>) -> Void) {
        let entry = currentEntry()
        let next = Calendar.current.date(byAdding: .minute, value: 5, to: Date()) ?? Date().addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func currentEntry() -> OmniEntry {
        let defaults = UserDefaults(suiteName: "group.com.omni.app")
        return OmniEntry(
            date: Date(),
            dictations: defaults?.integer(forKey: "widget.dictations") ?? 0,
            clipboard: defaults?.integer(forKey: "widget.clipboard") ?? 0,
            lastDictation: (defaults?.string(forKey: "widget.lastDictation")).flatMap { $0.isEmpty ? nil : $0 } ?? WL("Пока нет диктовок"),
            hotkey: defaults?.string(forKey: "widget.hotkey") ?? "⌥Space")
    }
}

private let ice = Color(red: 0.95, green: 0.95, blue: 0.95)      // #F2F2F2
private let iceBlue = Color(red: 0.61, green: 0.61, blue: 0.61)  // #9C9C9C
private let iceSky = Color(red: 0.74, green: 0.74, blue: 0.74)   // #BDBDBD

private struct OmniPillMark: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            .stroke(LinearGradient(colors: [ice, iceSky], startPoint: .top, endPoint: .bottom), lineWidth: 2.4)
            .frame(width: 10, height: 17)
    }
}

struct OmniWidgetEntryView: View {
    var entry: OmniEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemSmall { smallView } else { mediumView }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.02, green: 0.02, blue: 0.02),
                                    Color(red: 0.07, green: 0.07, blue: 0.07)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                OmniPillMark()
                Text("Omni")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ice)
                Spacer()
            }
            Spacer(minLength: 0)
            Text("\(entry.dictations)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(ice)
            Text(WLF("диктовок · %d в буфере", entry.dictations, entry.clipboard))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(ice.opacity(0.62))
            HStack(spacing: 4) {
                Image(systemName: "mic.fill").font(.system(size: 9))
                Text(entry.hotkey).font(.system(size: 10, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(iceBlue)
        }
        .padding(2)
    }

    private var mediumView: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    OmniPillMark()
                    Text("Omni")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ice)
                }
                Text("\(entry.dictations)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(ice)
                Text(WL("диктовок"))
                    .font(.system(size: 10))
                    .foregroundStyle(ice.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(WL("Последняя расшифровка"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ice.opacity(0.55))
                Text(entry.lastDictation)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ice)
                    .lineLimit(3)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Image(systemName: "mic.fill").font(.system(size: 9))
                    Text(WLF("%@ · %d в буфере", entry.hotkey, entry.clipboard))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                }
                .foregroundStyle(iceBlue)
            }
            Spacer(minLength: 0)
        }
        .padding(2)
    }
}

struct OmniWidget: Widget {
    let kind = "OmniWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OmniProvider()) { entry in
            OmniWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Omni")
        .description(WL("Статистика диктовки и буфера обмена."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct OmniWidgetBundle: WidgetBundle {
    var body: some Widget {
        OmniWidget()
    }
}
