import IETF_RFC_8259
public import Tagged

extension Clever.Cloud {
    public struct Addon: Sendable, Hashable {
        public let id: ID

        public let name: Name

        public init(id: ID, name: Name) {
            self.id = id
            self.name = name
        }
    }
}

extension Clever.Cloud.Addon {
    public typealias ID = Tagged<Clever.Cloud.Addon, Swift.String>

    public typealias Name = Tagged<Clever.Cloud.Addon.ID, Swift.String>

    static let variable = "POSTGRESQL_ADDON_URI"

    public static func linked(_ service: Swift.String) -> [Self]? {
        parsed(service)?["addons"]?.array.map { read($0, id: "id") }
    }

    public static func listed(_ account: Swift.String) -> [Self]? {
        parsed(account)?.array.map { read($0, id: "addonId") }
    }

    private static func read(_ entries: IETF.RFC.`8259`.Array, id key: Swift.String) -> [Self] {
        entries.compactMap { entry in
            guard let id = entry[key]?.string, let name = entry["name"]?.string else { return nil }
            return .init(id: .init(_unchecked: id), name: .init(_unchecked: name))
        }
    }

    static func address(in variables: Swift.String) -> Swift.String? {
        parsed(variables)?[variable]?.string.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func parsed(_ text: Swift.String) -> IETF.RFC.`8259`.Value? {
        do throws(IETF.RFC.`8259`.Error) {
            return try IETF.RFC.`8259`.Decode.parse(Swift.Array(text.utf8).map(Byte.init(bitPattern:)))
        } catch {
            return nil
        }
    }
}
