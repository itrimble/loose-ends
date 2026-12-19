import Foundation
import FoundationModels

/// Apple's on-device model has no Objective-C API, so this one file talks to it for the app.
/// The model only rewords a task the app already found. It never decides what is unfinished.
@objc(LEModelBridge) public final class ModelBridge: NSObject {
    @Generable struct Wording {
        @Guide(description: "The whole task as one plain instruction to the reader, 6 to 18 words, starting with a verb")
        var step: String
    }

    /// nil when the model is ready, otherwise why it is not.
    @objc public static func unavailableReason() -> String? {
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(let reason): return String(describing: reason)
        }
    }

    @objc public static func reword(_ task: String, project: String, reader: String, completion: @escaping @Sendable (String?) -> Void) {
        Task {
            var result: String?
            do {
                let session = LanguageModelSession(instructions: """
                    You turn a developer's shorthand note into one clear instruction for a reader who is easily distracted.
                    The notes call the reader \(reader). Never mention them by name: say "you" or "your".
                    Say what to do and to what, so it makes sense without the note. Keep product names and numbers.
                    Drop file paths, command flags and code. Do not swap in a smaller task and do not add facts.
                    If something must happen first, such as a permission or a decision, that is the instruction.
                    """)
                let reply = try await session.respond(to: "Project: \(project)\nTask: \(task.prefix(700))",
                                                      generating: Wording.self, options: GenerationOptions(temperature: 0))
                let step = reply.content.step.trimmingCharacters(in: .whitespacesAndNewlines)
                if !step.isEmpty { result = step }
            } catch {
                NSLog("On-device model: %@", String(describing: error))
            }
            let wording = result
            await MainActor.run { completion(wording) }
        }
    }
}
