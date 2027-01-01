import Foundation

/// Case colours of the iPod shuffle 4th generation (2010, Late 2012, Mid 2015).
public enum IPodColour: String, Sendable, Codable, CaseIterable {
    case silver, pink, blue, green, orange, purple, yellow, red, spaceGray, gold, slate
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
        // DFDM: listed as orange 2010 in the original table, but a real gold shuffle reports it (2027-01-01),
        // so the table is not fully reliable; the app lets the owner override the colour.
        "DCMJ": (.silver, gen2010), "DCMK": (.pink, gen2010), "DFDM": (.gold, "iPod shuffle (4th generation)"),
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
