/// Origem dos valores usados no pacote. Os commits são fixos para que qualquer valor possa ser
/// conferido contra a fonte (detalhes de licença no arquivo NOTICE).
public enum MDSource {
    /// Repositório de onde os tokens do Material 3 foram convertidos.
    public static let materialWebRepository = "https://github.com/material-components/material-web"
    /// Commit exato do repositório de tokens.
    public static let materialWebCommit = "875a8b6b8827de2efdd51fc0c387c90b9954404a"
    /// Versão dos tokens em `tokens/versions/latest/sass/`.
    public static let tokenVersion = "34.0.21"
    /// Versão usada só para o botão segmentado (`tokens/versions/v0_192/`).
    public static let segmentedButtonTokenVersion = "v0.192"
    /// Biblioteca que calculou as constantes de cor (executada fora deste repositório).
    public static let colorUtilitiesRepository = "https://github.com/material-foundation/material-color-utilities"
    /// Commit exato da biblioteca de cor.
    public static let colorUtilitiesCommit = "0f07b68759989d4e065b806229daba6ad000695d"
}
