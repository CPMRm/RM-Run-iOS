import Foundation

enum ImportExport {
    // MARK: - GPX 匯出

    static func gpxString(for activity: Activity) -> String {
        let iso = ISO8601DateFormatter()
        var out = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="RM Run" xmlns="http://www.topografix.com/GPX/1/1">
        <trk><name>\(escape(activity.name))</name><type>\(activity.sport.rawValue.lowercased())</type><trkseg>
        """
        for p in activity.points {
            let time = iso.string(from: activity.date.addingTimeInterval(p.t))
            out += "\n<trkpt lat=\"\(p.lat)\" lon=\"\(p.lon)\"><ele>\(p.alt)</ele><time>\(time)</time></trkpt>"
        }
        out += "\n</trkseg></trk></gpx>"
        return out
    }

    static func gpxFile(for activity: Activity) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(activity.name).gpx")
        try? gpxString(for: activity).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    // MARK: - 匯入（GPX / Strava activities.csv）

    static func importFile(at url: URL) -> [Activity] {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let ext = url.pathExtension.lowercased()
        if ext == "gpx" {
            return parseGPX(text, fallbackName: url.deletingPathExtension().lastPathComponent)
                .map { [$0] } ?? []
        }
        if ext == "csv" {
            return parseActivitiesCSV(text)
        }
        return []
    }

    static func parseGPX(_ text: String, fallbackName: String) -> Activity? {
        let name = tag(text, "name") ?? fallbackName
        let typeRaw = tag(text, "type") ?? ""
        let blocks = matches(text, pattern: "<trkpt[\\s\\S]*?</trkpt>")
        var points: [RoutePoint] = []
        var distance = 0.0
        var elevGain = 0.0
        var prev: (lat: Double, lon: Double, ele: Double, time: Date?)?
        let iso = ISO8601DateFormatter()
        var firstTime: Date?
        var hrs: [Double] = []

        for block in blocks {
            guard let lat = attr(block, "lat"), let lon = attr(block, "lon") else { continue }
            let ele = Double(tag(block, "ele") ?? "") ?? 0
            let time = tag(block, "time").flatMap { iso.date(from: $0) }
            let hr = Double(tag(block, "hr") ?? "") ?? 0
            if hr > 0 { hrs.append(hr) }
            if firstTime == nil { firstTime = time }
            if let p = prev {
                let d = haversine(lat1: p.lat, lon1: p.lon, lat2: lat, lon2: lon)
                if d < 1000 { distance += d }
                let de = ele - p.ele
                if de > 0, de < 30 { elevGain += de }
            }
            let t = (time != nil && firstTime != nil) ? time!.timeIntervalSince(firstTime!) : Double(points.count)
            points.append(RoutePoint(lat: lat, lon: lon, alt: ele, t: t, dist: distance,
                                     speed: 0, cadence: Double(tag(block, "cad") ?? "") ?? 0, hr: hr))
            prev = (lat, lon, ele, time)
        }
        guard points.count > 1 else { return nil }
        let duration = points.last?.t ?? 0
        return Activity(
            name: name,
            sport: Sport.from(typeRaw.isEmpty ? fallbackName : typeRaw),
            date: firstTime ?? Date(),
            distance: distance,
            movingTime: duration,
            elapsedTime: duration,
            elevationGain: elevGain,
            calories: 0, steps: 0, avgCadence: 0,
            avgHeartRate: hrs.isEmpty ? 0 : hrs.reduce(0, +) / Double(hrs.count),
            maxHeartRate: hrs.max() ?? 0,
            points: points,
            source: "gpx"
        )
    }

    static func parseActivitiesCSV(_ text: String) -> [Activity] {
        let rows = parseCSV(text)
        guard rows.count > 1 else { return [] }
        let head = rows[0].map { $0.trimmingCharacters(in: .whitespaces) }
        func idx(_ name: String, _ occurrence: Int = 0) -> Int {
            var seen = 0
            for (i, h) in head.enumerated() where h == name {
                if seen == occurrence { return i }
                seen += 1
            }
            return -1
        }
        let cDate = idx("Activity Date"), cName = idx("Activity Name"), cType = idx("Activity Type")
        let cElapsed = idx("Elapsed Time", 1) >= 0 ? idx("Elapsed Time", 1) : idx("Elapsed Time")
        let cMoving = idx("Moving Time")
        let cDist = idx("Distance", 1) >= 0 ? idx("Distance", 1) : idx("Distance")
        let cElev = idx("Elevation Gain"), cAvgHr = idx("Average Heart Rate")
        let cMaxHr = idx("Max Heart Rate"), cCal = idx("Calories")
        guard cDate >= 0, cType >= 0 else { return [] }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yyyy, h:mm:ss a"

        return rows.dropFirst().compactMap { row in
            func val(_ i: Int) -> String { i >= 0 && i < row.count ? row[i] : "" }
            guard let date = formatter.date(from: val(cDate)) else { return nil }
            var dist = Double(val(cDist)) ?? 0
            dist = dist > 3000 ? dist : dist * 1000  // Strava CSV 距離以公里計
            let moving = Double(val(cMoving)) ?? Double(val(cElapsed)) ?? 0
            return Activity(
                name: val(cName).isEmpty ? "匯入活動" : val(cName),
                sport: Sport.from(val(cType)),
                date: date,
                distance: dist,
                movingTime: moving,
                elapsedTime: Double(val(cElapsed)) ?? moving,
                elevationGain: Double(val(cElev)) ?? 0,
                calories: Double(val(cCal)) ?? 0,
                steps: 0, avgCadence: 0,
                avgHeartRate: Double(val(cAvgHr)) ?? 0,
                maxHeartRate: Double(val(cMaxHr)) ?? 0,
                points: [],
                source: "csv"
            )
        }
    }

    // MARK: - 小工具

    private static func matches(_ text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    private static func tag(_ text: String, _ name: String) -> String? {
        let pattern = "<(?:[^:>]+:)?\(name)[^>]*>([^<]+)</(?:[^:>]+:)?\(name)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func attr(_ text: String, _ name: String) -> Double? {
        let pattern = "\(name)=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return Double(text[range])
    }

    private static func haversine(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371000.0
        let p = Double.pi / 180
        let dLat = (lat2 - lat1) * p
        let dLon = (lon2 - lon1) * p
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * p) * cos(lat2 * p) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(sqrt(h))
    }

    private static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        cell.append("\""); i += 1
                    } else {
                        quoted = false
                    }
                } else {
                    cell.append(c)
                }
            } else if c == "\"" {
                quoted = true
            } else if c == "," {
                row.append(cell); cell = ""
            } else if c == "\n" {
                row.append(cell.replacingOccurrences(of: "\r", with: ""))
                rows.append(row); row = []; cell = ""
            } else {
                cell.append(c)
            }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty {
            row.append(cell)
            rows.append(row)
        }
        return rows.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }
}
