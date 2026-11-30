import Foundation

/// Conjunto fechado de reações do mural (D-07) — enum fechado, nunca string livre.
/// `glyph` mora aqui, no pacote compartilhado, para as duas pontas (cliente/servidor) nunca
/// divergirem sobre qual emoji cada `rawValue` representa. O valor gravado na coluna
/// (`RecadoReaction.kind`) é sempre o `rawValue`, nunca o glifo.
/// Valor novo do servidor vira `.unknown` só na leitura do cliente; o servidor continua
/// recusando qualquer valor fora do conjunto.
public enum ReactionKind: String, Codable, Sendable, CaseIterable, WireEnum {
    case love
    case laugh
    case wow
    case sad
    case like
    case thanks
    /// Reação que esta versão do app não conhece (A18) — só nasce de leitura tolerante de
    /// resposta; a barra nunca a desenha e ela nunca é enviada ao servidor.
    case unknown = "_unknown"

    public static var unknownCase: ReactionKind { .unknown }

    public init(from decoder: any Decoder) throws {
        self = try Self.decodeWire(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try encodeWire(to: encoder)
    }

    public var glyph: String {
        switch self {
        case .love: "❤️"
        case .laugh: "😂"
        case .wow: "😮"
        case .sad: "😢"
        case .like: "👍"
        case .thanks: "🙏"
        case .unknown: "❔"
        }
    }
}

/// Referência a uma foto do carrossel, sem URL — quem assina URL de download é o
/// `RecadoPhotoController` do plano 02-04, em chamada própria, para uma URL assinada de
/// curta duração nunca ficar embutida num JSON de feed que o cliente pode cachear.
public struct RecadoPhotoRefDTO: Codable, Sendable {
    public var id: UUID
    public var position: Int
    /// Data de exibição da foto (D-11, plano 02-08) — **já resolvida pelo servidor** em
    /// `RecadoController.resolvedCapturedAt`: a data de captura do arquivo quando havia
    /// metadado plausível, senão a data de criação da linha. Não opcional de propósito:
    /// a ausência de metadado já foi resolvida na borda da DTO, então nenhuma view precisa
    /// de um `??` de fallback (02-ADDENDUM-RESEARCH.md Pitfall 6). O valor padrão no `init`
    /// existe só para os pontos de construção anteriores a este campo (fixtures de teste
    /// das ondas 1-4) — o servidor sempre passa explicitamente.
    public var capturedAt: Date

    public init(id: UUID, position: Int, capturedAt: Date = Date()) {
        self.id = id
        self.position = position
        self.capturedAt = capturedAt
    }
}

/// Localização opcional de um recado (D-12, plano 02-08) — um rótulo e uma coordenada,
/// nada além disso.
///
/// Duas propriedades a definem:
/// - É um **instantâneo**: a coordenada é capturada no momento de compor (busca MapKit no
///   aparelho) e nunca mais reconsultada — nada de re-geocodificar a cada render
///   (02-ADDENDUM-RESEARCH.md, Anti-Patterns).
/// - `text` é o rótulo que a pessoa escolheu, que pode ter sido editado à mão depois de
///   escolher o pino (Open Question 2) — nunca é derivado de volta da coordenada.
public struct RecadoLocationDTO: Codable, Sendable {
    public var text: String
    public var lat: Double
    public var lng: Double

    public init(text: String, lat: Double, lng: Double) {
        self.text = text
        self.lat = lat
        self.lng = lng
    }
}

/// Conjunto fechado de antecedências de lembrete de um recado (D-16, plano 02-14) — o
/// ponto ÚNICO do projeto onde o conjunto existe: o servidor valida contra ele
/// (`RecadoController.normalizeReminder`, via inicialização por raw value) e o cliente
/// monta o picker a partir de `allCases`, na ordem de declaração (02-UI-SPEC.md Addendum
/// 3: na hora, 5 min, 15 min, 30 min, 1 h, 1 dia). Duas listas de seis valores
/// divergiriam na primeira vez que alguém acrescentasse a sétima — mesmo espírito de
/// `ReactionKind`.
///
/// O raw value é a antecedência em SEGUNDOS antes do instante do evento — é o que viaja
/// no contrato (`eventAt` + `remindOffsetSeconds`) e o que a coluna
/// `recados.remind_offset_seconds` guarda.
public enum ReminderOffset: Int, Codable, Sendable, CaseIterable {
    case atTime = 0
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case thirtyMinutes = 1800
    case oneHour = 3600
    case oneDay = 86400

    /// Pertinência ao conjunto fechado — implementada pela própria inicialização por raw
    /// value, NUNCA por uma segunda lista escrita à mão (que divergiria da declaração
    /// acima em silêncio).
    public static func contains(_ seconds: Int) -> Bool {
        ReminderOffset(rawValue: seconds) != nil
    }
}

/// Uma @menção resolvida para exibição — sempre um `userID` real (D-06: seletor
/// estruturado, nunca texto livre), nunca um nome cru sem id por trás.
public struct MentionDTO: Codable, Sendable {
    public var userID: UUID
    public var displayName: String?

    public init(userID: UUID, displayName: String?) {
        self.userID = userID
        self.displayName = displayName
    }
}

/// Contagem de uma reação específica no recado — a barra de reações do feed soma por
/// `kind`, nunca lista cada reação individualmente. `Equatable` (aditivo, plano 02-07) — a
/// alternância otimista do cliente precisa comparar resumos completos (reversão exata em
/// falha, prova de teste).
public struct ReactionCountDTO: Codable, Sendable, Equatable {
    public var kind: ReactionKind
    public var count: Int

    public init(kind: ReactionKind, count: Int) {
        self.kind = kind
        self.count = count
    }
}

/// Um comentário em lista plana cronológica (D-08).
public struct CommentDTO: Codable, Sendable {
    public var id: UUID
    public var authorID: UUID
    public var authorDisplayName: String?
    public var text: String
    public var mentions: [MentionDTO]
    public var createdAt: Date
    /// Verdadeiro só na linha do próprio requisitante — sempre computado no servidor
    /// (comparação de `author_id` com o `sub` do JWT), nunca inferido no cliente por nome
    /// ou posição na lista, mesmo padrão de `MemberDTO.isSelf`.
    public var isMine: Bool

    public init(
        id: UUID,
        authorID: UUID,
        authorDisplayName: String?,
        text: String,
        mentions: [MentionDTO],
        createdAt: Date,
        isMine: Bool
    ) {
        self.id = id
        self.authorID = authorID
        self.authorDisplayName = authorDisplayName
        self.text = text
        self.mentions = mentions
        self.createdAt = createdAt
        self.isMine = isMine
    }
}

/// Um recado do mural, do ponto de vista do membro autenticado que fez o request.
public struct RecadoDTO: Codable, Sendable {
    public var id: UUID
    public var authorID: UUID
    public var authorDisplayName: String?
    /// Verdadeiro só quando `authorID` é o próprio requisitante — sempre calculado no
    /// servidor comparando `author_id` com o `sub` do JWT, mesmo papel de
    /// `MemberDTO.isSelf`. É o que habilita o menu de editar/apagar só no recado do próprio
    /// autor (D-03) — nunca inferido no cliente.
    public var isMine: Bool
    public var text: String?
    public var sequence: Int64
    public var createdAt: Date
    public var updatedAt: Date
    public var photos: [RecadoPhotoRefDTO]
    public var mentions: [MentionDTO]
    public var reactions: [ReactionCountDTO]
    public var myReaction: ReactionKind?
    public var commentCount: Int
    public var latestComments: [CommentDTO]
    /// Instante da fixação (D-14, plano 02-11) — nulo é "não fixado". Um único campo
    /// carrega o booleano ("está fixado?") E a chave de ordenação do bloco de fixados
    /// (mais recente primeiro): o cliente nunca precisa de um segundo campo derivado.
    public var pinnedAt: Date?
    /// Instante do arquivamento (D-15, plano 02-11) — nulo é "não arquivado". No feed é
    /// sempre nulo por construção (recado arquivado não aparece); só a listagem de
    /// arquivados do admin devolve valor preenchido.
    public var archivedAt: Date?
    /// D-14: o requisitante pode fixar/desafixar ESTE recado — verdadeiro para o autor ou
    /// para quem tem papel de admin, calculado no servidor no mesmo ponto que `isMine`.
    /// Três sinais e não um (`canPin`/`canArchive`/`canUnarchive`): D-14 e D-15 declaram
    /// regras diferentes, e colapsá-las gravaria no cliente a suposição de que andam
    /// juntas. Esconder um item de menu com base nele é conveniência de interface — a
    /// linha de defesa é a checagem do handler no servidor.
    public var canPin: Bool
    /// D-15: o requisitante pode arquivar ESTE recado — autor ou admin, calculado no
    /// servidor. Mesma nota de `canPin`: sinal de interface, nunca a linha de defesa.
    public var canArchive: Bool
    /// D-15: o requisitante pode desarquivar — estritamente admin (o autor não-admin que
    /// arquivou o próprio recado NÃO o recupera sozinho, decisão explícita do usuário).
    /// Calculado no servidor; sinal de interface, nunca a linha de defesa.
    public var canUnarchive: Bool
    /// Localização opcional do recado (D-12, plano 02-08) — ausente é ausente: o servidor
    /// só devolve o objeto quando as três colunas estão preenchidas, nunca um objeto vazio
    /// ou com coordenada zero.
    public var location: RecadoLocationDTO?
    /// Instante do EVENTO do lembrete opcional (D-16, plano 02-14) — nulo é "sem
    /// lembrete". Anda junto de `remindOffsetSeconds` POR CONSTRUÇÃO: o servidor nunca
    /// emite um sem o outro (`buildDTO` só monta o par quando as duas colunas estão
    /// preenchidas; combinação parcial no banco vira ausência nas duas pontas) — o
    /// cliente nunca precisa defender um lembrete meio montado.
    public var eventAt: Date?
    /// Antecedência do lembrete em segundos antes de `eventAt` (D-16) — nulo é "sem
    /// lembrete"; ver `eventAt` para o par indivisível. Sempre um valor do conjunto
    /// fechado `ReminderOffset`, nunca negativa (validado no servidor na escrita).
    public var remindOffsetSeconds: Int?

    // Os parâmetros aditivos entram com valor padrão de propósito: `RecadoDTO` é
    // construído em dezenas de pontos de teste (backend e cliente, ondas 1 a 10) e um
    // parâmetro obrigatório novo quebraria a compilação de todos eles — mesmo precedente
    // dos campos aditivos anteriores. O servidor sempre passa todos explicitamente; o
    // padrão existe só para os pontos de construção antigos.
    public init(
        id: UUID,
        authorID: UUID,
        authorDisplayName: String?,
        isMine: Bool,
        text: String?,
        sequence: Int64,
        createdAt: Date,
        updatedAt: Date,
        photos: [RecadoPhotoRefDTO],
        mentions: [MentionDTO],
        reactions: [ReactionCountDTO],
        myReaction: ReactionKind?,
        commentCount: Int,
        latestComments: [CommentDTO],
        pinnedAt: Date? = nil,
        archivedAt: Date? = nil,
        canPin: Bool = false,
        canArchive: Bool = false,
        canUnarchive: Bool = false,
        location: RecadoLocationDTO? = nil,
        eventAt: Date? = nil,
        remindOffsetSeconds: Int? = nil
    ) {
        self.id = id
        self.authorID = authorID
        self.authorDisplayName = authorDisplayName
        self.isMine = isMine
        self.text = text
        self.sequence = sequence
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.photos = photos
        self.mentions = mentions
        self.reactions = reactions
        self.myReaction = myReaction
        self.commentCount = commentCount
        self.latestComments = latestComments
        self.pinnedAt = pinnedAt
        self.archivedAt = archivedAt
        self.canPin = canPin
        self.canArchive = canArchive
        self.canUnarchive = canUnarchive
        self.location = location
        self.eventAt = eventAt
        self.remindOffsetSeconds = remindOffsetSeconds
    }
}

/// Página do feed do mural (MURAL-05) — paginação por cursor (`sequence`, nunca
/// deslocamento numérico, 02-RESEARCH.md Pitfall 2). `nextCursor` é `nil` quando não há
/// mais páginas.
public struct RecadoFeedPage: Codable, Sendable {
    public var items: [RecadoDTO]
    public var nextCursor: Int64?
    /// Bloco de fixados (D-14, plano 02-11) — FORA da paginação por cursor: só vem
    /// preenchido na primeira página (requisição sem cursor) e é vazio nas seguintes.
    /// Recados fixados são excluídos de `items` (o fluxo cronológico), de modo que nenhum
    /// recado é renderizado duas vezes na mesma resposta. Ordenado do mais recentemente
    /// fixado para o mais antigo.
    public var pinned: [RecadoDTO]

    public init(items: [RecadoDTO], nextCursor: Int64?, pinned: [RecadoDTO] = []) {
        self.items = items
        self.nextCursor = nextCursor
        self.pinned = pinned
    }

    private enum CodingKeys: String, CodingKey {
        case items
        case nextCursor
        case pinned
    }

    // Init manual (mesma razão de `CreateRecadoRequest.init(from:)`): `pinned` ausente do
    // JSON decodifica como coleção vazia, não como erro. Assimetria deliberada com
    // `RecadoDTO`, que NÃO ganha decodificação tolerante — o critério é o custo da falha,
    // não a elegância: um cliente novo contra um servidor ainda não atualizado renderizaria
    // tela preta no feed (a primeira tela do app), e o feed é a única resposta em que um
    // campo de coleção pode legitimamente não existir. Dentro de um `RecadoDTO` que o
    // servidor já mandou, todos os campos vêm juntos: os três sinais de permissão são tão
    // obrigatórios quanto `isMine`, decodificado sem tolerância desde o plano 02-01.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.items = try container.decode([RecadoDTO].self, forKey: .items)
        self.nextCursor = try container.decodeIfPresent(Int64.self, forKey: .nextCursor)
        self.pinned = try container.decodeIfPresent([RecadoDTO].self, forKey: .pinned) ?? []
    }
}

/// Corpo de `POST /api/v1/recados`.
///
/// Deliberadamente não carrega `authorId` nem `householdId`: ambos são resolvidos no
/// servidor a partir do JWT verificado e do contexto de sessão — um campo que não existe no
/// tipo não pode ser lido por engano, mesmo que o corpo JSON bruto do request contenha essas
/// chaves (zero-trust do front-end, `.claude/CLAUDE.md`).
///
/// `mentionedUserIDs` carrega os identificadores de membro escolhidos num seletor
/// estruturado (D-06) — o servidor nunca faz varredura de texto procurando `@nome`, então a
/// ambiguidade de digitação deixa de existir por construção e a marcação sempre aponta para
/// a pessoa certa. A lista NÃO carrega estado de conclusão: D-04 fixa a marcação como
/// social, sem "resolvido/pendente".
public struct CreateRecadoRequest: Codable, Sendable {
    public var text: String?
    public var mentionedUserIDs: [UUID]
    /// Localização opcional (D-12, plano 02-08) — chave ausente do JSON é localização
    /// ausente, nunca erro. Os TRÊS lugares (propriedade, `CodingKeys`, `init(from:)`)
    /// carregam o campo: um corpo real que não passasse pelo `init(from:)` atualizado
    /// decodificaria a localização como nula silenciosamente.
    public var location: RecadoLocationDTO?
    /// Instante do evento do lembrete opcional (D-16, plano 02-14) — mesmo contrato de
    /// três lugares de `location`. Na CRIAÇÃO não existe o caso "não veio versus veio
    /// nulo": não há estado anterior a preservar, então chave ausente e chave nula
    /// significam a mesma coisa — sem lembrete. A distinção é o ponto inteiro da EDIÇÃO:
    /// ver `UpdateRecadoRequest.reminder`. O par é indivisível — só um dos dois
    /// preenchidos é recusado pelo servidor com 400, nunca persistido pela metade.
    public var eventAt: Date?
    /// Antecedência do lembrete em segundos (D-16) — ver `eventAt` para a assimetria
    /// criação/edição e o par indivisível. Sempre um valor do conjunto fechado
    /// `ReminderOffset` (validado no servidor).
    public var remindOffsetSeconds: Int?

    public init(
        text: String?,
        mentionedUserIDs: [UUID] = [],
        location: RecadoLocationDTO? = nil,
        eventAt: Date? = nil,
        remindOffsetSeconds: Int? = nil
    ) {
        self.text = text
        self.mentionedUserIDs = mentionedUserIDs
        self.location = location
        self.eventAt = eventAt
        self.remindOffsetSeconds = remindOffsetSeconds
    }

    private enum CodingKeys: String, CodingKey {
        case text
        case mentionedUserIDs
        case location
        case eventAt
        case remindOffsetSeconds
    }

    // Init manual (não synthesized): `mentionedUserIDs` precisa decodificar como `[]` quando
    // a chave está AUSENTE do JSON (um cliente anterior a este plano, ou qualquer chamador
    // que não marque ninguém, nunca envia a chave) — o `= []` do init acima só cobre
    // construção em Swift, nunca decodificação de um corpo de request real.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.mentionedUserIDs = try container.decodeIfPresent([UUID].self, forKey: .mentionedUserIDs) ?? []
        self.location = try container.decodeIfPresent(RecadoLocationDTO.self, forKey: .location)
        self.eventAt = try container.decodeIfPresent(Date.self, forKey: .eventAt)
        self.remindOffsetSeconds = try container.decodeIfPresent(Int.self, forKey: .remindOffsetSeconds)
    }
}

/// Semântica de PRESENÇA do lembrete numa edição de recado (D-16, plano 02-14) — "não
/// veio" e "veio nulo" são estados distintos do contrato, não sinônimos.
///
/// Por que um tipo de presença e não dois opcionais: `decodeIfPresent` devolve nulo TANTO
/// para chave ausente QUANTO para chave presente com valor nulo, então dois opcionais não
/// conseguem, nem em princípio, carregar a distinção que D-16 exige — o contrato deixaria
/// de existir silenciosamente, mesmo com os campos declarados. E não a semântica de
/// substituição da localização (ausente = limpar) porque ela quebraria a regra de edição
/// de lembrete passado do 02-UI-SPEC.md: o cliente teria de reenviar o par guardado a
/// cada salvamento, e um recado antigo com lembrete vencido reenviaria um par que a
/// validação de passado recusaria — corrigir a digitação de um recado do mês passado
/// viraria 400 permanente.
///
/// Por que quatro casos e não três: o caso malformado deixa o erro EXPLÍCITO no tipo em
/// vez de virar exceção de decodificação, o que preserva o corpo de erro tipado do
/// projeto (código `validation`) em vez do 400 genérico do framework. O caso malformado
/// nunca é construído pelo cliente — só nasce de decodificação — e codifica como ausente.
public enum ReminderUpdate: Sendable, Equatable {
    case absent
    case cleared
    case set(eventAt: Date, remindOffsetSeconds: Int)
    case malformed
}

/// Corpo de `PATCH /api/v1/recados/:recadoID`.
///
/// `mentionedUserIDs` tem semântica de PRESENÇA, como `reminder` (A11): chave ausente ou
/// nula preserva as menções do recado, `[]` tira todas e uma lista é o conjunto novo
/// inteiro (não soma). Ver `CreateRecadoRequest.mentionedUserIDs` para o mesmo contrato de
/// seletor estruturado (D-06) e de marcação sem estado (D-04).
///
/// Regra para campo novo deste tipo (B31): semântica de presença — chave ausente nunca
/// apaga nada. A localização é a única que continua com substituição.
public struct UpdateRecadoRequest: Codable, Sendable {
    public var text: String?
    /// `nil` preserva as menções; `[]` tira todas; lista é o conjunto novo inteiro (A11).
    public var mentionedUserIDs: [UUID]?
    /// Localização opcional (D-12) — semântica de SUBSTITUIÇÃO, a única que restou neste
    /// tipo: editar sem enviar localização limpa a localização do recado, nunca a preserva.
    /// Mesmo contrato de três lugares de `CreateRecadoRequest.location`.
    public var location: RecadoLocationDTO?
    /// Lembrete opcional (D-16, plano 02-14) — semântica de PRESENÇA, deliberadamente
    /// diferente da substituição de `location` logo acima (ver o doc de `ReminderUpdate`
    /// para o porquê). O padrão `absent` no init é o que mantém todos os pontos de
    /// construção das ondas 1 a 10 compilando E o que garante que um cliente que não
    /// conhece lembrete nunca apague o de ninguém.
    public var reminder: ReminderUpdate

    public init(
        text: String?,
        mentionedUserIDs: [UUID]? = nil,
        location: RecadoLocationDTO? = nil,
        reminder: ReminderUpdate = .absent
    ) {
        self.text = text
        self.mentionedUserIDs = mentionedUserIDs
        self.location = location
        self.reminder = reminder
    }

    private enum CodingKeys: String, CodingKey {
        case text
        case mentionedUserIDs
        case location
        case eventAt
        case remindOffsetSeconds
    }

    /// `mentionedUserIDs` ausente ou nulo decodifica como `nil` (preserva), nunca como `[]`:
    /// ler ausente como lista vazia era o que apagava as menções a cada edição (A11). Aqui
    /// `decodeIfPresent` basta, porque ausente e nulo significam o mesmo e `[]` já diz "tirar
    /// todas" — não há o terceiro estado do lembrete. Para o lembrete, a checagem de
    /// PRESENÇA (`container.contains(_:)`) é obrigatória e não substituível por
    /// `decodeIfPresent`: é a única forma que existe de distinguir chave ausente de chave
    /// presente e nula — sem ela o contrato de D-16 não existe.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.mentionedUserIDs = try container.decodeIfPresent([UUID].self, forKey: .mentionedUserIDs)
        self.location = try container.decodeIfPresent(RecadoLocationDTO.self, forKey: .location)

        let hasEventAt = container.contains(.eventAt)
        let hasOffset = container.contains(.remindOffsetSeconds)
        if !hasEventAt, !hasOffset {
            self.reminder = .absent
        } else if hasEventAt, hasOffset {
            let eventAtIsNull = (try? container.decodeNil(forKey: .eventAt)) ?? false
            let offsetIsNull = (try? container.decodeNil(forKey: .remindOffsetSeconds)) ?? false
            if eventAtIsNull, offsetIsNull {
                self.reminder = .cleared
            } else if let eventAt = try? container.decode(Date.self, forKey: .eventAt),
                      let offsetSeconds = try? container.decode(Int.self, forKey: .remindOffsetSeconds) {
                self.reminder = .set(eventAt: eventAt, remindOffsetSeconds: offsetSeconds)
            } else {
                // Uma chave nula e a outra preenchida, ou valor de tipo errado — erro
                // explícito no tipo, para o handler responder com o 400 tipado do projeto.
                self.reminder = .malformed
            }
        } else {
            // Exatamente uma das duas chaves presente — o par é indivisível.
            self.reminder = .malformed
        }
    }

    /// Encode MANUAL (o sintetizado deixa de servir assim que o campo de presença
    /// existe). Texto, menções e localização usam codificação condicional (chave omitida
    /// quando `nil`): para a localização é o que a substituição espera, e para as menções é
    /// o que diz "preservar" ao servidor (A11). O bloco de lembrete: ausente e malformado
    /// não emitem nenhuma das duas chaves; limpo emite as duas com nulo explícito;
    /// definido emite as duas com valor.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(text, forKey: .text)
        try container.encodeIfPresent(mentionedUserIDs, forKey: .mentionedUserIDs)
        try container.encodeIfPresent(location, forKey: .location)

        switch reminder {
        case .absent, .malformed:
            break
        case .cleared:
            try container.encodeNil(forKey: .eventAt)
            try container.encodeNil(forKey: .remindOffsetSeconds)
        case let .set(eventAt, remindOffsetSeconds):
            try container.encode(eventAt, forKey: .eventAt)
            try container.encode(remindOffsetSeconds, forKey: .remindOffsetSeconds)
        }
    }
}

/// Corpo de `PUT /api/v1/recados/:recadoID/reactions`.
///
/// `kind` é o enum fechado `ReactionKind` (D-07): um valor fora do conjunto falha na
/// decodificação automaticamente (400), sem nenhuma comparação de string escrita à mão. O
/// tipo deliberadamente não carrega `userId` nem `recadoId` — ambos resolvidos no servidor a
/// partir do JWT verificado e do parâmetro de rota, mesmo motivo de
/// `DeviceRegistrationRequest`.
public struct SetReactionRequest: Codable, Sendable {
    public var kind: ReactionKind

    public init(kind: ReactionKind) {
        self.kind = kind
    }
}

/// Resposta de `PUT /api/v1/recados/:recadoID/reactions` — mesmo formato que
/// `RecadoDTO.reactions`/`RecadoDTO.myReaction` usam, calculado pelo mesmo helper
/// (`RecadoController.reactionSummary`) para o feed e a resposta de reação nunca divergirem.
public struct RecadoReactionSummaryDTO: Codable, Sendable {
    public var reactions: [ReactionCountDTO]
    public var myReaction: ReactionKind?

    public init(reactions: [ReactionCountDTO], myReaction: ReactionKind?) {
        self.reactions = reactions
        self.myReaction = myReaction
    }
}

/// Corpo de `POST /api/v1/recados/:recadoID/comments`.
///
/// Deliberadamente não carrega `authorId` nem `householdId` (mesmo motivo de
/// `DeviceRegistrationRequest`/`CreateRecadoRequest`): ambos resolvidos no servidor a partir
/// do JWT verificado e do contexto de sessão. `mentionedUserIDs` usa o mesmo seletor
/// estruturado do recado (D-06) — marcar dentro de um comentário notifica pelo mesmo
/// mecanismo do recado (D-09).
public struct CreateCommentRequest: Codable, Sendable {
    public var text: String
    public var mentionedUserIDs: [UUID]

    public init(text: String, mentionedUserIDs: [UUID] = []) {
        self.text = text
        self.mentionedUserIDs = mentionedUserIDs
    }

    private enum CodingKeys: String, CodingKey {
        case text
        case mentionedUserIDs
    }

    // Mesma razão de CreateRecadoRequest.init(from:): mentionedUserIDs ausente no JSON
    // decodifica como [], não como erro.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decode(String.self, forKey: .text)
        self.mentionedUserIDs = try container.decodeIfPresent([UUID].self, forKey: .mentionedUserIDs) ?? []
    }
}


/// Corpo de `POST /api/v1/recados/reminders/active` (A10) — os ids dos recados que ESTE
/// aparelho tem com lembrete pendente. O servidor responde quais deles continuam vivos, e o
/// aparelho remove só os que não voltaram (nunca remove nada se a consulta falhar).
///
/// `maxRecadoIDs` é o teto aplicado no servidor (acima dele, 400 `validation`) e respeitado
/// pelo cliente; o próprio sistema já limita as notificações pendentes de um app a 64.
/// Codable sintetizado: chave ausente é recusada na decodificação, como em
/// `PhotoDownloadURLsRequest`.
public struct ActiveReminderLookupRequest: Codable, Sendable {
    public static let maxRecadoIDs = 100

    public var recadoIDs: [UUID]

    public init(recadoIDs: [UUID]) {
        self.recadoIDs = recadoIDs
    }
}

/// Resposta de `POST /api/v1/recados/reminders/active` (A10) — dos ids pedidos, só os de
/// recado da casa que existe, não está arquivado e tem o par de lembrete preenchido. Sem
/// filtro de horário: um disparo já passado continua vivo, porque o lembrete pode ter sido
/// adiado no aparelho. Na ordem do pedido e sem repetição; apagado e arquivado respondem
/// igual (os dois simplesmente não aparecem).
public struct ActiveReminderLookupResponse: Codable, Sendable {
    public var activeRecadoIDs: [UUID]

    public init(activeRecadoIDs: [UUID]) {
        self.activeRecadoIDs = activeRecadoIDs
    }
}
