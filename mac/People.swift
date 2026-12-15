import AppKit
import Contacts

// The adapter only fetches records for the current identifier, never a full address book.
struct PersonDetails {
    let names:[String]
    let phones:[String]
    let emails:[String]
    let cities:[String]
    init(names:[String],phones:[String],emails:[String],cities:[String]) {
        self.names = names; self.phones = phones; self.emails = emails; self.cities = cities
    }
    init(_ c:CNContact) {
        names = [[c.givenName,c.familyName],[c.givenName,c.middleName,c.familyName],[c.familyName,c.givenName]]
            .map { $0.filter{ !$0.isEmpty }.joined(separator:" ") } + [c.nickname]
        phones = c.phoneNumbers.map { $0.value.stringValue }
        emails = c.emailAddresses.map { $0.value as String }
        cities = c.postalAddresses.map { $0.value.city.clean }.filter { !$0.isEmpty }
    }
}

enum People {
    static var allowed:Bool {
        let status = CNContactStore.authorizationStatus(for:.contacts)
        return status == .authorized
    }
    static func request() {
        let status = CNContactStore.authorizationStatus(for:.contacts)
        if status == .notDetermined {
            CNContactStore().requestAccess(for:.contacts) { granted,_ in
                UserDefaults.standard.set(granted,forKey:"useDirectory")
            }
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
            guard id.contains(" ") else { return [] }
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
        guard cities.isEmpty, area else { return nil }
        let estimates = Set(person.phones.compactMap { rules.area($0) })
        return estimates.count == 1 ? estimates.first : nil
    }
}
