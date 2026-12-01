/// A coding key built from an arbitrary string, used for the flat JSON shapes from concept §8.
struct AnyCodingKey: CodingKey, Hashable {
    let stringValue: String
    let intValue: Int?

    init(_ string: String) {
        stringValue = string
        intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }
}

extension KeyedDecodingContainer where Key == AnyCodingKey {
    func decode<T: Decodable>(_ key: String, as type: T.Type = T.self) throws -> T {
        try decode(T.self, forKey: AnyCodingKey(key))
    }

    func decodeIfPresent<T: Decodable>(_ key: String, as type: T.Type = T.self) throws -> T? {
        try decodeIfPresent(T.self, forKey: AnyCodingKey(key))
    }

    func contains(_ key: String) -> Bool {
        contains(AnyCodingKey(key))
    }
}

extension KeyedEncodingContainer where Key == AnyCodingKey {
    mutating func encode<T: Encodable>(_ value: T, for key: String) throws {
        try encode(value, forKey: AnyCodingKey(key))
    }

    mutating func encodeIfPresent<T: Encodable>(_ value: T?, for key: String) throws {
        try encodeIfPresent(value, forKey: AnyCodingKey(key))
    }
}
