import Foundation

/// Case colours of the iPod shuffle 4th generation (2010, Late 2012, Mid 2015).
public enum IPodColour: String, Sendable, Codable, CaseIterable {
    case silver, pink, blue, green, orange, purple, yellow, red, spaceGray, gold, slate
}

/// The three iPod shuffle 4th generation revisions; each came in its own set of colours and shades.
public enum ShuffleRevision: String, Sendable, Codable, CaseIterable {
    case y2010 = "2010", y2012 = "2012", y2015 = "2015"

    public var title: String {
        switch self {
        case .y2010: "2010"
        case .y2012: "Late 2012"
        case .y2015: "Mid 2015"
        }
    }

    /// Official colours (Apple, "Identify your iPod model"; Space Gray and (PRODUCT)RED joined the 2012 line in 2013).
    public var colours: [IPodColour] {
        switch self {
        case .y2010: [.silver, .blue, .green, .orange, .pink]
        case .y2012: [.blue, .green, .yellow, .pink, .purple, .silver, .slate, .spaceGray, .red]
        case .y2015: [.spaceGray, .gold, .silver, .pink, .blue, .red]
        }
    }

    /// From a marketing name such as "iPod shuffle (4th generation, Late 2012)".
    public init?(modelName: String) {
        if modelName.contains("2015") { self = .y2015 }
        else if modelName.contains("2012") { self = .y2012 }
        else if modelName.contains("4th generation") { self = .y2010 }
        else { return nil }
    }
}

/// A device macOS has seen, from the `com.apple.iPod` defaults domain.
public struct DeviceIdentity: Sendable, Equatable {
    public var serial: String
    public var colour: IPodColour
    public var modelName: String
    /// `"Family ID"` (133 = iPod shuffle 4G). Nil when not recorded.
    public var familyId: Int?
    /// When macOS last saw the device connected (`"Connected"`).
    public var connected: Date?

    /// Which revision the serial belongs to (nil when unknown).
    public var revision: ShuffleRevision? { ShuffleRevision(modelName: modelName) }

    public init(serial: String, colour: IPodColour, modelName: String, familyId: Int? = nil, connected: Date? = nil) {
        self.serial = serial; self.colour = colour; self.modelName = modelName
        self.familyId = familyId; self.connected = connected
    }
}

public enum DeviceIdentityLookup {
    /// `"Family ID"` macOS records for the iPod shuffle 4th generation.
    public static let shuffle4GFamilyId = 133

    private static let gen2010 = "iPod shuffle (4th generation)"
    private static let gen2012 = "iPod shuffle (4th generation, Late 2012)"
    private static let gen2015 = "iPod shuffle (4th generation, Mid 2015)"

    /// Last four serial characters → (colour, model). Source: The Apple Wiki, "Models/iPod"
    /// (https://theapplewiki.com/wiki/Models/iPod, iPod shuffle (4th generation) table, derived from
    /// iTunes' iPod colour table), read 2026-12-31.
    static let suffixes: [String: (IPodColour, String)] = [
        // 2010 (MC584, MC585, MC749–MC751)
        // DFDM is the 2010 orange, a warm golden amber that reads as gold (confirmed on a real device, 2027-01-01).
        "DCMJ": (.silver, gen2010), "DCMK": (.pink, gen2010), "DFDM": (.orange, gen2010),
        "DFDN": (.green, gen2010), "DFDP": (.blue, gen2010),
        // Late 2012, Rev A (MD773–MD780; Space Gray ME949 from 2013 replaces Slate)
        "F4RT": (.pink, gen2012), "F4RV": (.yellow, gen2012), "F4RW": (.blue, gen2012),
        "F4RY": (.green, gen2012), "F4T0": (.purple, gen2012), "F4T1": (.silver, gen2012),
        "F4VF": (.slate, gen2012), "F4VG": (.red, gen2012), "FJDH": (.spaceGray, gen2012),
        // Mid 2015, Rev B (MKM72–MKML2)
        "GK67": (.pink, gen2015), "GK68": (.gold, gen2015), "GK69": (.blue, gen2015),
        "GK6C": (.silver, gen2015), "GK6D": (.spaceGray, gen2015), "GK6F": (.red, gen2015),
    ]

    private static func suffix(_ serial: String) -> String {
        String(serial.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().suffix(4))
    }

    /// Case colour from the serial's last four characters; unknown serials → `.silver`.
    public static func colour(forSerial serial: String) -> IPodColour {
        suffixes[suffix(serial)]?.0 ?? .silver
    }

    /// Marketing name from the serial ("iPod shuffle (4th generation, Late 2012)"); unknown → "iPod".
    public static func modelName(forSerial serial: String) -> String {
        suffixes[suffix(serial)]?.1 ?? "iPod"
    }

    /// iPods in a `com.apple.iPod` defaults dictionary (`Devices` → `<GUID>` → `"Serial Number"`, ...),
    /// most recently connected first. Non-iPod devices (iPhone/iPad) and entries without a serial are skipped.
    public static func identities(fromDefaults plist: [String: Any]) -> [DeviceIdentity] {
        guard let devices = plist["Devices"] as? [String: Any] else { return [] }
        let ids: [DeviceIdentity] = devices.values.compactMap { value in
            guard let d = value as? [String: Any],
                  (d["Device Class"] as? String).map({ $0 == "iPod" }) ?? true,
                  let serial = (d["Serial Number"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !serial.isEmpty
            else { return nil }
            return DeviceIdentity(serial: serial, colour: colour(forSerial: serial), modelName: modelName(forSerial: serial),
                                  familyId: (d["Family ID"] as? NSNumber)?.intValue, connected: d["Connected"] as? Date)
        }
        return ids.sorted { a, b in
            switch (a.connected, b.connected) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.serial < b.serial
            }
        }
    }

    /// Most recently connected iPod with `familyId` (default: shuffle 4G, 133) in `defaults`.
    public static func current(familyId: Int?, defaults: [String: Any]) -> DeviceIdentity? {
        let family = familyId ?? shuffle4GFamilyId
        return identities(fromDefaults: defaults).first { $0.familyId == family }
    }

    /// Same, reading the real `com.apple.iPod` defaults domain (read-only).
    public static func current(familyId: Int?) -> DeviceIdentity? {
        let devices = CFPreferencesCopyAppValue("Devices" as CFString, "com.apple.iPod" as CFString)
        guard let devices = devices as? [String: Any] else { return nil }
        return current(familyId: familyId, defaults: ["Devices": devices])
    }
}
