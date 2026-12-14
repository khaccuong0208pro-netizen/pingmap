import WidgetKit
import SwiftUI

// =============================================================================
// PingMap iOS Home Screen Widget (Small / Medium / Large)
// Doc du lieu tu App Group: group.com.pingmap.app (dong bo boi home_widget)
// =============================================================================

struct WidgetFriend: Codable, Identifiable {
    var id: String { name + place }
    let name: String
    let short: String
    let place: String
    let dist: String
    let speed: Int
    let moving: Bool
    let battery: Int
}

struct PingMapEntry: TimelineEntry {
    let date: Date
    let friends: [WidgetFriend]
    let myStatus: String
    let updatedAt: String
}

struct PingMapProvider: TimelineProvider {
    let appGroupId = "group.com.pingmap.app"

    func placeholder(in context: Context) -> PingMapEntry {
        PingMapEntry(
            date: Date(),
            friends: [
                WidgetFriend(name: "Linh", short: "L", place: "Vincom Đồng Khởi", dist: "1.2 km", speed: 0, moving: false, battery: 72),
                WidgetFriend(name: "Minh", short: "M", place: "Cầu Thủ Thiêm", dist: "2.4 km", speed: 41, moving: true, battery: 88)
            ],
            myStatus: "Đang chia sẻ 24/7",
            updatedAt: "Vừa xong"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (PingMapEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PingMapEntry>) -> Void) {
        let entry = loadEntry()
        // Apple cho phep refresh dinh ky ~15 phut de tiet kiem pin
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry() -> PingMapEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let status = defaults?.string(forKey: "my_status") ?? "PingMap sẵn sàng"
        let updated = defaults?.string(forKey: "updated_at") ?? "--:--"
        var list: [WidgetFriend] = []
        if let raw = defaults?.string(forKey: "friends_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([WidgetFriend].self, from: data) {
            list = decoded
        }
        return PingMapEntry(date: Date(), friends: list, myStatus: status, updatedAt: updated)
    }
}

struct PingMapWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: PingMapEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("📍 PingMap")
                    .font(.caption.bold())
                    .foregroundColor(.cyan)
                Spacer()
                Text(entry.updatedAt)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            if entry.friends.isEmpty {
                Spacer()
                Text("Mở PingMap để cập nhật vị trí bạn bè")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            } else if family == .systemSmall {
                let first = entry.friends[0]
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.pink)
                        .frame(width: 30, height: 30)
                        .overlay(Text(first.short).font(.caption.bold()).foregroundColor(.white))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(first.name).font(.caption.bold()).lineLimit(1)
                        Text("Cách \(first.dist)").font(.caption2).foregroundColor(.green)
                    }
                }
                Text("📍 \(first.place)")
                    .font(.caption2)
                    .lineLimit(2)
                Spacer()
                Text("🔋 \(first.battery)% • \(first.moving ? "\(first.speed) km/h" : "Đang dừng")")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                let maxItems = family == .systemLarge ? 4 : 2
                ForEach(entry.friends.prefix(maxItems)) { f in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(f.moving ? Color.green : Color.blue)
                            .frame(width: 28, height: 28)
                            .overlay(Text(f.short).font(.caption.bold()).foregroundColor(.white))
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(f.name).font(.caption.bold()).lineLimit(1)
                                Spacer()
                                Text(f.dist).font(.caption2.bold()).foregroundColor(.cyan)
                            }
                            Text(f.moving ? "🏍️ \(f.speed) km/h • \(f.place)" : "📍 \(f.place)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Spacer()
                Text(entry.myStatus)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct PingMapWidget: Widget {
    let kind: String = "PingMapWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PingMapProvider()) { entry in
            PingMapWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("PingMap — Ai đang ở đâu")
        .description("Quan sát vị trí, khoảng cách và tốc độ bạn bè ngay ngoài màn hình chính iPhone.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
