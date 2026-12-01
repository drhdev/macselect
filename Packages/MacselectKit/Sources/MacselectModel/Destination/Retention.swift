/// How many images macselect keeps at a destination. Applies only to files macselect created itself.
public enum Retention: Hashable, Sendable, Codable {
    case keepLast(Int)
    case keepOnlyLatest
    case keepAll

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let value = try? single.decode(String.self) {
            switch value {
            case "keepOnlyLatest": self = .keepOnlyLatest
            case "keepAll": self = .keepAll
            default:
                throw DecodingError.dataCorruptedError(in: single, debugDescription: "Unknown retention \(value)")
            }
            return
        }
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        self = .keepLast(try container.decode("keepLast"))
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .keepLast(let count):
            var container = encoder.container(keyedBy: AnyCodingKey.self)
            try container.encode(count, for: "keepLast")
        case .keepOnlyLatest:
            var container = encoder.singleValueContainer()
            try container.encode("keepOnlyLatest")
        case .keepAll:
            var container = encoder.singleValueContainer()
            try container.encode("keepAll")
        }
    }
}
