import Foundation
import NaturalLanguage

public struct RedactionResult: Sendable, Equatable {
    public let redactedText: String
    public let hitCategories: [String]

    public var hasRedactions: Bool {
        !hitCategories.isEmpty
    }
}

/// 全表面本地脱敏守门员（E6 零漏检红线）：
/// 1. 高危凭证（PEM 私钥、裸 JWT、OpenAI/Anthropic/Stripe/GitHub/AWS/Google Key）
/// 2. 邮箱、身份证/银行卡号、带分隔符国内外手机号
/// 3. 中文全形态地址（路/街/大道/巷/弄/胡同/小区/花园/公寓/大厦）
/// 4. NaturalLanguage `NLTagger(.nameType)` 零白名单人名识别 + 百家姓称谓兜底 + 已知联系人名单
public struct PrivacyRedactor: Sendable {
    public let knownPersonNames: [String]

    private static let topSurnames = "赵钱孙李周吴郑王冯陈褚卫蒋沈韩杨朱秦尤许何吕施张孔曹严华金魏陶姜戚谢邹喻柏水窦章云苏潘葛奚范彭郎鲁韦昌马苗凤花方俞任袁柳酆鲍史唐费廉岑薛雷贺倪汤滕殷罗毕郝邬安常乐于时傅皮卞齐康伍余元卜顾孟平黄和穆萧尹姚邵湛汪祁毛禹狄米贝明臧计伏成戴谈宋茅庞熊纪舒屈项祝董梁杜阮蓝闵席季麻强贾路娄危江童颜郭梅盛林刁钟徐邱骆高夏蔡田樊胡凌霍虞万支柯昝管卢莫经房裘缪干解应宗丁宣贲邓郁单杭洪包诸左石崔吉钮龚程嵇邢滑裴陆荣翁荀羊於惠甄曲家封芮羿储靳汲邴糜松井段富巫乌焦巴弓牧隗山谷车侯宓蓬全郗班仰秋仲伊宫宁仇栾暴甘钭厉戎祖武符刘景詹束龙叶幸司韶郜黎蓟薄印宿白怀蒲邰从鄂索咸籍赖卓蔺屠蒙池乔阴鬱胥能苍双闻莘党翟谭贡劳逄姬申扶堵冉宰郦雍却璩桑桂濮牛寿通边扈燕冀郏浦尚农温别庄晏柴瞿阎充慕连茹习宦艾鱼容向古易慎戈廖庾终暨居衡步都耿满弘匡国文寇广禄阙东欧殳沃利蔚越夔隆师巩厍聂晁勾敖融冷辛阚那简饶空曾毋沙乜养鞠须丰巢关蒯相查后荆红游竺权逯盖益桓公"
    private static let compoundSurnames = "欧阳|司马|上官|诸葛|东方|皇甫|尉迟|公孙|慕容|长孙|宇文|夏侯|端木|独孤|南宫"

    public init(knownPersonNames: [String] = []) {
        self.knownPersonNames = knownPersonNames.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    public func redact(_ input: String) -> RedactionResult {
        var output = input
        var categories: [String] = []

        func mark(_ cat: String) {
            if !categories.contains(cat) { categories.append(cat) }
        }

        let rules: [(category: String, pattern: String, replacement: String)] = [
            // 1. PEM 私钥块与头尾
            (
                "credential_pem",
                #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z0-9 ]*PRIVATE KEY-----|$)"#,
                "[已隐去私钥]"
            ),
            // 2. 裸 JWT（eyJ...eyJ...）与 Bearer Token
            (
                "credential_jwt",
                #"(?:Bearer\s+)?eyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}(?:\.[A-Za-z0-9_\-]{6,})?"#,
                "[已隐去令牌]"
            ),
            // 3. 常见云与 AI 平台 API Keys（OpenAI/Anthropic/Stripe/GitHub/AWS/Google/Bearer）
            (
                "credential",
                #"(?:sk[_\-](?:proj[_\-]|ant[_\-]|live[_\-]|test[_\-])?[A-Za-z0-9_\-]{12,}|github_pat_[A-Za-z0-9_]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_\-]{30,}|(?:rk|pk)_(?:live|test)_[A-Za-z0-9]{14,}|Bearer\s+[A-Za-z0-9\-._~+/=]{12,})"#,
                "[已隐去密钥]"
            ),
            // 4. 邮箱
            (
                "email",
                #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
                "[已隐去邮箱]"
            ),
            // 5. 18位身份证或 16-19 位银行卡号（支持 4 位空格/横线分组）
            (
                "id_or_card",
                #"(?<!\d)(?:\d{17}[\dXx]|(?:\d{4}[\s\-]?){3}\d{4,7})(?!\d)"#,
                "[已隐去号码]"
            ),
            // 6. 国内外手机号（支持空格/短横线分隔 + 前后数字边界）
            (
                "phone",
                #"(?<!\d)(?:(?:\+?86[\s\-]?)?1[3-9]\d[\s\-]?\d{4}[\s\-]?\d{4}|\+65[\s\-]?[689]\d{3}[\s\-]?\d{4}|(?<![0-9])[89]\d{3}[\s\-]?\d{4})(?!\d)"#,
                "[已隐去电话]"
            ),
            // 7. 中文及中英混排详细地址（街道/弄/胡同 + 门牌，小区/花园/公寓/大厦/SOHO + 栋/座/室）
            (
                "address",
                #"(?:[\u4e00-\u9fa5]{2,10}(?:路|街|大道|巷|弄|胡同)\d{1,5}(?:号|弄)[\u4e00-\u9fa5A-Za-z0-9\-]{0,14}(?:室|栋|幢|座|楼|单元|号楼)?|[\u4e00-\u9fa5A-Za-z]{2,14}(?:花园|小区|公寓|家园|大厦|广场|公馆|中心|苑|新村|SOHO|Plaza|Tower)\s*[A-Za-z0-9一二三四五六七八九十]{1,4}(?:栋|幢|座|号楼|单元|楼)[\u4e00-\u9fa5A-Za-z0-9\-]{0,10}(?:室|房|户)?)"#,
                "某地"
            ),
            // 8. 百家姓 + 复姓称谓模式（老X / 小X / X总 / X哥 / X姐 / X医生 / X老师 / X经理 / X工 / X董 / X主任 / X博 / X律师）
            (
                "honorific_person",
                "(?:(?:老|小)[\(Self.topSurnames)]|(?:(?:\(Self.compoundSurnames))|[\(Self.topSurnames)])(?:总|哥|姐|叔|姨|医生|大夫|律师|老师|经理|主任|院长|校长|工|董|博|女士|先生|小姐))",
                "某人"
            )
        ]

        for rule in rules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern) else { continue }
            let range = NSRange(output.startIndex..., in: output)
            if regex.firstMatch(in: output, range: range) != nil {
                mark(rule.category)
                output = regex.stringByReplacingMatches(in: output, range: range, withTemplate: rule.replacement)
            }
        }

        // 9. 显式已知联系人姓名替换（按长度降序防止前缀截断）
        for name in knownPersonNames.sorted(by: { $0.count > $1.count }) {
            if output.contains(name) {
                mark("known_person")
                output = output.replacingOccurrences(of: name, with: "某人")
            }
        }

        // 10. 系统 NaturalLanguage NLTagger(.nameType) 零白名单自然语言人名检测（中英文全名）
        let nlNames = detectNaturalLanguagePersonNames(in: output)
        for detected in nlNames.sorted(by: { $0.count > $1.count }) {
            if output.contains(detected) {
                mark("nl_person")
                output = output.replacingOccurrences(of: detected, with: "某人")
            }
        }

        // 11. 高精度中文上下文人名兜底（如「和/跟/找/给/问 + 2-3字百家姓姓名 + 聊/谈/说/回/发/见/开会」）
        let contextNamePattern = #"(?<=和|跟|找|给|问|约|见|回复|联系)((?:(?:\#(Self.compoundSurnames))[\u4e00-\u9fa5]{1,2}|[\#(Self.topSurnames)][\u4e00-\u9fa5]{1,2}))(?=(?:聊|谈|说|发|回|见|开会|汇报|确认|吃|打电话|发消息|的|在|一起|合作|对接))"#
        if let ctxRegex = try? NSRegularExpression(pattern: contextNamePattern) {
            let range = NSRange(output.startIndex..., in: output)
            let matches = ctxRegex.matches(in: output, range: range).reversed()
            for m in matches {
                if let r = Range(m.range(at: 1), in: output) {
                    let candidate = String(output[r])
                    if !Self.contextNonNames.contains(candidate) && !candidate.contains("某人") {
                        mark("context_person")
                        output.replaceSubrange(r, with: "某人")
                    }
                }
            }
        }

        return RedactionResult(redactedText: output, hitCategories: categories)
    }

    private func detectNaturalLanguagePersonNames(in text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace, .joinNames]
        var found: [String] = []

        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: options) { tag, tokenRange in
            if tag == .personalName {
                let token = String(text[tokenRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if token.count >= 2 && !Self.nlFalsePositives.contains(token) && !token.contains("某人") {
                    found.append(token)
                }
            }
            return true
        }
        return found
    }

    private static let nlFalsePositives: Set<String> = [
        "回声", "明早", "今天", "明天", "昨天", "下周", "周末", "支付", "重构", "上线", "模型", "版本"
    ]

    private static let contextNonNames: Set<String> = [
        "自己", "大家", "同事", "朋友", "客户", "团队", "产品", "项目", "接口", "方案", "时间", "问题", "一起", "别人", "对方", "我们", "你们", "他们"
    ]
}
