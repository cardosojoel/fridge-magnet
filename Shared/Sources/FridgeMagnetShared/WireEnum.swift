import Foundation

extension CodingUserInfoKey {
    /// Liga a leitura tolerante dos enums do contrato (A18). Só o decodificador de RESPOSTAS
    /// do cliente define esta chave; o servidor nunca a define, então todo pedido que ele
    /// recebe continua estrito sem que nenhum tipo de pedido precise lembrar disso.
    public static let fridgeMagnetLenientEnums = CodingUserInfoKey(rawValue: "fridgeMagnet.lenientEnums")!
}

/// Enum `String` do contrato que o servidor pode ampliar depois que um app já foi publicado.
/// `unknownCase` só nasce de leitura tolerante e nunca é codificado.
public protocol WireEnum: RawRepresentable, CaseIterable, Hashable, Sendable where RawValue == String {
    static var unknownCase: Self { get }
}

extension WireEnum {
    /// Todos os casos menos o desconhecido, na ordem de declaração — o que a interface oferece
    /// e o que o servidor agrega.
    public static var knownCases: [Self] {
        allCases.filter { $0 != unknownCase }
    }

    /// Como `init?(rawValue:)`, mas nunca devolve `unknownCase`: é o que o servidor usa para
    /// ler valor gravado no banco.
    public init?(knownRawValue: String) {
        guard let value = Self(rawValue: knownRawValue), value != Self.unknownCase else {
            return nil
        }
        self = value
    }

    public static func decodeWire(from decoder: any Decoder) throws -> Self {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let known = Self(knownRawValue: raw) {
            return known
        }
        if decoder.userInfo[.fridgeMagnetLenientEnums] as? Bool == true {
            return unknownCase
        }
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "\(Self.self): valor fora do conjunto conhecido"
        )
    }

    public func encodeWire(to encoder: any Encoder) throws {
        guard self != Self.unknownCase else {
            throw EncodingError.invalidValue(
                rawValue,
                EncodingError.Context(
                    codingPath: encoder.codingPath,
                    debugDescription: "\(Self.self).unknown só existe na leitura e nunca é enviado"
                )
            )
        }
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
