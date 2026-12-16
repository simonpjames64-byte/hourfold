import AppKit
import Contacts

// The adapter only fetches records for the current identifier, never a full address book.
struct PersonDetails {
    let names:[String]
    let phones:[String]
    let emails:[String]
    let cities:[String]
    let regions:[String]
    init(names:[String],phones:[String],emails:[String],cities:[String],regions:[String] = []) {
        self.names = names; self.phones = phones; self.emails = emails; self.cities = cities; self.regions = regions
    }
    init(_ c:CNContact) {
        names = [[c.givenName,c.familyName],[c.givenName,c.middleName,c.familyName],[c.familyName,c.givenName]]
            .map { $0.filter{ !$0.isEmpty }.joined(separator:" ") } + [c.nickname,c.givenName]
        phones = c.phoneNumbers.map { $0.value.stringValue }
        emails = c.emailAddresses.map { $0.value as String }
        regions = c.postalAddresses.compactMap { item in
            let address = item.value
            guard ["","US"].contains(address.isoCountryCode.uppercased()),
                  address.country.isEmpty || ["US","USA","UNITED STATES","UNITED STATES OF AMERICA"].contains(address.country.uppercased()) else { return nil }
            return address.state.clean.uppercased()
        }
        cities = c.postalAddresses.map { $0.value.city.clean }.filter { !$0.isEmpty }
    }
}

enum People {
    // Only use states with a single reliable zone. More specific city data wins.
    static func regionZone(_ region:String) -> String? {
        switch region.uppercased() {
        case "CT","CONNECTICUT","DC","DISTRICT OF COLUMBIA","DE","DELAWARE","GA","GEORGIA","MA","MASSACHUSETTS","MD","MARYLAND","ME","MAINE","NC","NORTH CAROLINA","NH","NEW HAMPSHIRE","NJ","NEW JERSEY","NY","NEW YORK","OH","OHIO","PA","PENNSYLVANIA","RI","RHODE ISLAND","SC","SOUTH CAROLINA","VA","VIRGINIA","VT","VERMONT","WV","WEST VIRGINIA": return "America/New_York"
        case "AL","ALABAMA","AR","ARKANSAS","IA","IOWA","IL","ILLINOIS","LA","LOUISIANA","MN","MINNESOTA","MO","MISSOURI","MS","MISSISSIPPI","OK","OKLAHOMA","WI","WISCONSIN": return "America/Chicago"
        case "CO","COLORADO","MT","MONTANA","NM","NEW MEXICO","UT","UTAH","WY","WYOMING": return "America/Denver"
        case "WA","WASHINGTON","CA","CALIFORNIA": return "America/Los_Angeles"
        case "HI","HAWAII": return "Pacific/Honolulu"
        default: return nil
        }
    }
    static var allowed:Bool {
        let status = CNContactStore.authorizationStatus(for:.contacts)
        return status == .authorized
    }
    static func requestIfNeeded() {
        guard CNContactStore.authorizationStatus(for:.contacts) == .notDetermined else { return }
        CNContactStore().requestAccess(for:.contacts) { granted,_ in
            UserDefaults.standard.set(granted,forKey:"useDirectory")
        }
    }
    static func request() {
        if CNContactStore.authorizationStatus(for:.contacts) == .notDetermined {
            requestIfNeeded()
        } else if !allowed {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts")!)
        } else {
            UserDefaults.standard.set(!UserDefaults.standard.bool(forKey:"useDirectory"),forKey:"useDirectory")
        }
    }
    static func records(_ id:String) -> [PersonDetails] {
        guard allowed, UserDefaults.standard.bool(forKey:"useDirectory"), !id.isEmpty, id.count <= 160 else { return [] }
        let predicate:NSPredicate
        if id.contains("@") {
            predicate = CNContact.predicateForContacts(matchingEmailAddress:id)
        } else if id.matches(#"^\+\d{8,15}$"#) {
            predicate = CNContact.predicateForContacts(matching:CNPhoneNumber(stringValue:id))
        } else {
            guard id.count >= 2, id.contains(where: { $0.isLetter }) else { return [] }
            predicate = CNContact.predicateForContacts(matchingName:id)
        }
        let keys:[CNKeyDescriptor] = [CNContactGivenNameKey,CNContactMiddleNameKey,CNContactFamilyNameKey,
            CNContactNicknameKey,CNContactEmailAddressesKey,CNContactPhoneNumbersKey,CNContactPostalAddressesKey] as [CNKeyDescriptor]
        let contacts = try? CNContactStore().unifiedContacts(matching:predicate,keysToFetch:keys)
        return contacts?.map(PersonDetails.init) ?? []
    }
    static func zone(id:String, people:[PersonDetails], rules:NativeRules, area:Bool) -> String? {
        let key = rules.key(id)
        let exact = people.filter { person in
            let values = key.contains("@") ? person.emails : key.hasPrefix("+") ? person.phones : person.names
            return values.contains { !$0.isEmpty && rules.key($0) == key }
        }
        guard exact.count == 1, let person = exact.first else { return nil }
        let cities = Set(person.cities.compactMap { rules.city($0) })
        if cities.count == 1 { return cities.first }
        guard cities.isEmpty else { return nil }
        let states = Set(person.regions.compactMap(regionZone))
        if states.count == 1 { return states.first }
        guard states.isEmpty, area else { return nil }
        if let direct = rules.area(key) { return direct }
        let estimates = Set(person.phones.compactMap { rules.area($0) })
        return estimates.count == 1 ? estimates.first : nil
    }
}
