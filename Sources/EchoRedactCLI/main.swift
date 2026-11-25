import EchoCore
import Foundation

/// 供 evals/run_eval_check.py 直接调用真实 Swift `PrivacyRedactor` 的无状态命令行守门工具（彻底消除双轨假测试）
let inputData = FileHandle.standardInput.readDataToEndOfFile()
let inputText = String(data: inputData, encoding: .utf8) ?? ""
let redactor = PrivacyRedactor()
let result = redactor.redact(inputText)
FileHandle.standardOutput.write(Data(result.redactedText.utf8))
