import Foundation

enum JSONValue: Codable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.typeMismatch(
                JSONValue.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unsupported JSON value")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    static func from(any value: Any?) -> JSONValue {
        guard let value else { return .null }
        switch value {
        case let string as String:
            return .string(string)
        case let int as Int:
            return .number(Double(int))
        case let int64 as Int64:
            return .number(Double(int64))
        case let double as Double:
            return .number(double)
        case let float as Float:
            return .number(Double(float))
        case let bool as Bool:
            return .bool(bool)
        case let dict as [String: Any]:
            var object: [String: JSONValue] = [:]
            for (key, item) in dict {
                object[key] = .from(any: item)
            }
            return .object(object)
        case let array as [Any]:
            return .array(array.map { .from(any: $0) })
        default:
            return .string(String(describing: value))
        }
    }
}

extension Dictionary where Key == String, Value == Any {
    func toJSONValueMap() -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for (key, value) in self {
            result[key] = JSONValue.from(any: value)
        }
        return result
    }
}
