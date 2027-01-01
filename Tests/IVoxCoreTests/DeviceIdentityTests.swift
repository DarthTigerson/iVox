import Foundation
import Testing
@testable import IVoxCore

@Suite struct DeviceIdentityTests {

    @Test func testColourOrangeShuffle() {
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXDFDM") == .orange)
        #expect(DeviceIdentityLookup.colour(forSerial: "xxxxxxxxdfdm") == .orange)
        #expect(DeviceIdentityLookup.colour(forSerial: " XXXXXXXXDFDM\n") == .orange)
        // one of each generation
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXDCMK") == .pink)      // 2010
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXF4T0") == .purple)    // 2012
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXF4VF") == .slate)
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXFJDH") == .spaceGray)
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXGK68") == .gold)      // 2015
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXGK6F") == .red)
        #expect(DeviceIdentityLookup.modelName(forSerial: "XXXXXXXXDFDM") == "iPod shuffle (4th generation)")
        #expect(DeviceIdentityLookup.modelName(forSerial: "XXXXXXXXF4RV") == "iPod shuffle (4th generation, Late 2012)")
        #expect(DeviceIdentityLookup.modelName(forSerial: "XXXXXXXXGK69") == "iPod shuffle (4th generation, Mid 2015)")
    }

    @Test func testColourUnknownFallsBackToSilver() {
        #expect(DeviceIdentityLookup.colour(forSerial: "XXXXXXXXF4LP") == .silver)  // not a shuffle 4G suffix
        #expect(DeviceIdentityLookup.colour(forSerial: "") == .silver)
        #expect(DeviceIdentityLookup.colour(forSerial: "DFD") == .silver)
        #expect(DeviceIdentityLookup.identities(fromDefaults: [:]) == [])
        #expect(DeviceIdentityLookup.identities(fromDefaults: ["Devices": "junk"]) == [])
        #expect(DeviceIdentityLookup.current(familyId: 133, defaults: [:]) == nil)
    }

    @Test func testIdentitiesFromDefaultsPicksLatestShuffle() {
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        let new = Date(timeIntervalSince1970: 1_800_000_000)
        let plist: [String: Any] = [
            "com.apple.PreferenceSync.ExcludeAllSyncKeys": true,
            "Devices": [
                "000A2700000000A1": ["Connected": old, "Device Class": "iPod", "Family ID": 133,
                                     "Serial Number": "XXXXXXXXDFDM"],
                "000A2700000000B1": ["Connected": new, "Device Class": "iPod", "Family ID": 133,
                                     "Serial Number": "AAAAAAAAGK69"],
                "000A2700000000A2": ["Connected": Date(timeIntervalSince1970: 1_900_000_000), "Device Class": "iPod",
                                     "Family ID": 18, "Serial Number": "XXXXXXXXF4LP"],
                "000A2700000000A4": ["Connected": Date(timeIntervalSince1970: 2_000_000_000), "Device Class": "iPad",
                                     "Family ID": 10082, "Serial Number": "XXXXXXXXJF89"],
                "NOSERIAL": ["Device Class": "iPod", "Family ID": 133],
            ] as [String: Any],
        ]
        let ids = DeviceIdentityLookup.identities(fromDefaults: plist)
        // iPods only, most recently connected first
        #expect(ids.map(\.serial) == ["XXXXXXXXF4LP", "AAAAAAAAGK69", "XXXXXXXXDFDM"])
        #expect(ids[2] == DeviceIdentity(serial: "XXXXXXXXDFDM", colour: .orange,
                                         modelName: "iPod shuffle (4th generation)", familyId: 133, connected: old))

        let latest = DeviceIdentityLookup.current(familyId: nil, defaults: plist)
        #expect(latest?.serial == "AAAAAAAAGK69")
        #expect(latest?.colour == .blue)
        #expect(DeviceIdentityLookup.current(familyId: 18, defaults: plist)?.serial == "XXXXXXXXF4LP")
    }
}

@Test func testRevisionFromModelName() {
    #expect(ShuffleRevision(modelName: "iPod shuffle (4th generation)") == .y2010)
    #expect(ShuffleRevision(modelName: "iPod shuffle (4th generation, Late 2012)") == .y2012)
    #expect(ShuffleRevision(modelName: "iPod shuffle (4th generation, Mid 2015)") == .y2015)
    #expect(ShuffleRevision(modelName: "iPod") == nil)
    #expect(ShuffleRevision.y2015.colours.contains(.gold) && !ShuffleRevision.y2010.colours.contains(.gold))
    #expect(ShuffleRevision(modelName: DeviceIdentityLookup.modelName(forSerial: "XXXXXXXXDFDM")) == .y2010)
}
