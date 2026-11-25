import Foundation

/// 可选的本机个人测试预置读取器（仓库内不含任何真实密钥；如本机放置了 gitignored 的 LocalSecrets.plist，则自动读取并迁移至系统 Keychain）
enum EchoLocalPreset {
    private static let plist: [String: String] = {
        guard let url = Bundle.main.url(forResource: "LocalSecrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else {
            return [:]
        }
        return dict
    }()

    static let defaultBaseURL: String = plist["LLMBaseURL"] ?? "https://api.openai.com/v1"
    static let defaultModel: String = plist["LLMModel"] ?? "gpt-4.1-mini"
    static let bootstrapAPIKey: String = plist["LLMAPIKey"] ?? ""

    static let defaultBrainBaseURL: String = plist["SecondBrainBaseURL"] ?? ""
    static let bootstrapBrainToken: String = plist["SecondBrainToken"] ?? ""
}
