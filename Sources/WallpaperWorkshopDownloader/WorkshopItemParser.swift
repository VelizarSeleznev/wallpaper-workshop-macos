import Foundation

enum WorkshopItemParser {
    static func itemID(from rawValue: String) -> String? {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)

        if !value.isEmpty, value.allSatisfy(\.isNumber) {
            return value
        }

        guard
            let components = URLComponents(string: value),
            let itemID = components.queryItems?.first(where: { $0.name == "id" })?.value,
            !itemID.isEmpty,
            itemID.allSatisfy(\.isNumber)
        else {
            return nil
        }

        return itemID
    }
}
