import SGAzureTranslate
import SGGTranslate
import SGLogging
import SGOpenAICasualTranslate
import SGOpenAILunaTranslate
import SGOpenAIRealtimeTranslate
import SGOpenAITranslate
import SGSimpleSettings
import Postbox
import SwiftSignalKit

// MARK: Limegram
// Limegram's own translation backends. They run ahead of Swiftgram's dispatch (the
// sgSwiftgram* functions in SGTranslate.swift), which is passed in as `default` and used when
// the selected backend is not one of these, or is not configured.

func sgWrappedTranslateSingle(text: String, toLang: String, `default`: Signal<(String, [MessageTextEntity])?, TranslationError>) -> Signal<(String, [MessageTextEntity])?, TranslationError> {
    return lgWrappedTranslateSingle(text: text, toLang: toLang, default: sgSwiftgramWrappedTranslateSingle(text: text, toLang: toLang, default: `default`))
}

func sgWrappedTranslateMultiple(texts: [(String, [MessageTextEntity])], toLang: String, `default`: Signal<[(String, [MessageTextEntity])], TranslationError>) -> Signal<[(String, [MessageTextEntity])], TranslationError> {
    return lgWrappedTranslateMultiple(texts: texts, toLang: toLang, default: sgSwiftgramWrappedTranslateMultiple(texts: texts, toLang: toLang, default: `default`))
}

private func lgWrappedTranslateSingle(
    text: String,
    toLang: String,
    `default`: Signal<(String, [MessageTextEntity])?, TranslationError>
) -> Signal<(String, [MessageTextEntity])?, TranslationError> {
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiRealtime.rawValue, isOpenAIRealtimeTranslateConfigured {
        let realtimeSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAIRealtimeTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Realtime failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return realtimeSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Realtime error")
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiLuna.rawValue, isOpenAILunaTranslateConfigured {
        let lunaSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAILunaTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Luna failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return lunaSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Luna error")
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        let casualSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAICasualTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Casual failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return casualSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Casual error")
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openai.rawValue, isOpenAITranslateConfigured {
        let openAISignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAITranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return openAISignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI error")
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.azure.rawValue, isAzureTranslateConfigured {
        let azureSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = azureTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "Azure failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return azureSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after Azure error")
                        return originalError
                    }
            }
    }

    return `default`
}

private func lgWrappedTranslateMultiple(
    texts: [(String, [MessageTextEntity])],
    toLang: String,
    `default`: Signal<[(String, [MessageTextEntity])], TranslationError>
) -> Signal<[(String, [MessageTextEntity])], TranslationError> {
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiRealtime.rawValue, isOpenAIRealtimeTranslateConfigured {
        let realtimeSignal: Signal<[(String, [MessageTextEntity])], TranslationError> = openAIRealtimeTranslateBatch(texts.map({ $0.0 }), toLang)
            |> map { translatedTexts -> [(String, [MessageTextEntity])] in
                return translatedTexts.map({ ($0, []) })
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Realtime failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return realtimeSignal
            |> `catch` { originalError -> Signal<[(String, [MessageTextEntity])], TranslationError> in
                let translatedSignals: [Signal<(String, [MessageTextEntity]), TranslationError>] = texts.map { (text, _) in
                    gtranslate(text, toLang)
                        |> map { translated -> (String, [MessageTextEntity]) in
                            return (translated, [])
                        }
                        |> mapError { _ -> TranslationError in
                            SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Realtime error")
                            return originalError
                        }
                }
                return combineLatest(translatedSignals)
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiLuna.rawValue, isOpenAILunaTranslateConfigured {
        let lunaSignal: Signal<[(String, [MessageTextEntity])], TranslationError> = openAILunaTranslateBatch(texts.map({ $0.0 }), toLang)
            |> map { translatedTexts -> [(String, [MessageTextEntity])] in
                return translatedTexts.map({ ($0, []) })
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Luna failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return lunaSignal
            |> `catch` { originalError -> Signal<[(String, [MessageTextEntity])], TranslationError> in
                let translatedSignals: [Signal<(String, [MessageTextEntity]), TranslationError>] = texts.map { (text, _) in
                    gtranslate(text, toLang)
                        |> map { translated -> (String, [MessageTextEntity]) in
                            return (translated, [])
                        }
                        |> mapError { _ -> TranslationError in
                            SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Luna error")
                            return originalError
                        }
                }
                return combineLatest(translatedSignals)
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        let casualSignal: Signal<[(String, [MessageTextEntity])], TranslationError> = openAICasualTranslateBatch(texts.map({ $0.0 }), toLang)
            |> map { translatedTexts -> [(String, [MessageTextEntity])] in
                return translatedTexts.map({ ($0, []) })
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI Casual failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return casualSignal
            |> `catch` { originalError -> Signal<[(String, [MessageTextEntity])], TranslationError> in
                let translatedSignals: [Signal<(String, [MessageTextEntity]), TranslationError>] = texts.map { (text, _) in
                    gtranslate(text, toLang)
                        |> map { translated -> (String, [MessageTextEntity]) in
                            return (translated, [])
                        }
                        |> mapError { _ -> TranslationError in
                            SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI Casual error")
                            return originalError
                        }
                }
                return combineLatest(translatedSignals)
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openai.rawValue, isOpenAITranslateConfigured {
        let openAISignal: Signal<[(String, [MessageTextEntity])], TranslationError> = openAITranslateBatch(texts.map({ $0.0 }), toLang)
            |> map { translatedTexts -> [(String, [MessageTextEntity])] in
                return translatedTexts.map({ ($0, []) })
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "OpenAI failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return openAISignal
            |> `catch` { originalError -> Signal<[(String, [MessageTextEntity])], TranslationError> in
                let translatedSignals: [Signal<(String, [MessageTextEntity]), TranslationError>] = texts.map { (text, _) in
                    gtranslate(text, toLang)
                        |> map { translated -> (String, [MessageTextEntity]) in
                            return (translated, [])
                        }
                        |> mapError { _ -> TranslationError in
                            SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after OpenAI error")
                            return originalError
                        }
                }
                return combineLatest(translatedSignals)
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.azure.rawValue, isAzureTranslateConfigured {
        let azureSignal: Signal<[(String, [MessageTextEntity])], TranslationError> = azureTranslateBatch(texts.map({ $0.0 }), toLang)
            |> map { translatedTexts -> [(String, [MessageTextEntity])] in
                return translatedTexts.map({ ($0, []) })
            }
            |> mapError { error -> TranslationError in
                SGLogger.shared.log("SGTranslate", "Azure failed: \(error). Falling back to GTranslate")
                return .generic
            }
        return azureSignal
            |> `catch` { originalError -> Signal<[(String, [MessageTextEntity])], TranslationError> in
                let translatedSignals: [Signal<(String, [MessageTextEntity]), TranslationError>] = texts.map { (text, _) in
                    gtranslate(text, toLang)
                        |> map { translated -> (String, [MessageTextEntity]) in
                            return (translated, [])
                        }
                        |> mapError { _ -> TranslationError in
                            SGLogger.shared.log("SGTranslate", "GTranslate fallback also failed after Azure error")
                            return originalError
                        }
                }
                return combineLatest(translatedSignals)
            }
    }

    return `default`
}

// True when the selected backend is one of Limegram's rather than Swiftgram's.
func lgIsLimegramTranslationBackendSelected() -> Bool {
    switch SGSimpleSettings.shared.translationBackendEnum {
    case .default, .gtranslate, .system:
        return false
    default:
        return true
    }
}

func lgTranslateViaText(_ text: String, _ toLang: String) -> Signal<String, TranslateFetchError> {
    return sgTranslateViaText(text, toLang)
}

// MARK: Swiftgram
private func sgTranslateViaText(_ text: String, _ toLang: String, _ context: [SGCasualTranslateContextMessage] = []) -> Signal<String, TranslateFetchError> {
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiRealtime.rawValue, isOpenAIRealtimeTranslateConfigured {
        return openAIRealtimeTranslate(text, toLang)
            |> mapError { error -> TranslateFetchError in
                SGLogger.shared.log("SGTranslate", "OpenAI Realtime failed: \(error). Falling back to GTranslate")
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiLuna.rawValue, isOpenAILunaTranslateConfigured {
        return openAILunaTranslate(text, toLang, context: context)
            |> mapError { error -> TranslateFetchError in
                SGLogger.shared.log("SGTranslate", "OpenAI Luna failed: \(error). Falling back to GTranslate")
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        return openAICasualTranslate(text, toLang, context: context)
            |> mapError { error -> TranslateFetchError in
                SGLogger.shared.log("SGTranslate", "OpenAI Casual failed: \(error). Falling back to GTranslate")
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openai.rawValue, isOpenAITranslateConfigured {
        return openAITranslate(text, toLang)
            |> mapError { error -> TranslateFetchError in
                SGLogger.shared.log("SGTranslate", "OpenAI failed: \(error). Falling back to GTranslate")
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.azure.rawValue, isAzureTranslateConfigured {
        return azureTranslate(text, toLang)
            |> mapError { error -> TranslateFetchError in
                SGLogger.shared.log("SGTranslate", "Azure failed: \(error). Falling back to GTranslate")
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    return gtranslate(text, toLang)
}

// MARK: Swiftgram
// A short sender label for the context window: a first name where there is one,
// "You" for the account's own messages. Deliberately not the full display title
// - the model needs just enough to tell participants apart and pick gendered
// agreement and formality; a phone number or full contact name is more than
// that, and it would be leaving the device.
private func sgContextSenderLabel(_ message: Message, accountPeerId: PeerId) -> String? {
    if !message.flags.contains(.Incoming) {
        return "You"
    }
    guard let author = message.author else {
        return nil
    }
    if author.id == accountPeerId {
        return "You"
    }
    if let user = author as? TelegramUser {
        if let firstName = user.firstName, !firstName.isEmpty {
            return firstName
        }
    }
    let title = author.debugDisplayTitle
    return title.isEmpty ? nil : title
}

// MARK: Swiftgram
// Collects the messages immediately preceding each one being translated, so the
// casual backend can resolve pronouns, referents and register.
//
// Only gathered for that one backend - every other backend still sees a bare
// message, and this returns empty without touching the postbox for them. That
// matters: context means sending neighbouring messages, including other
// people's and ones nobody asked to translate, to a third party.
// MARK: Swiftgram
// How many preceding messages the selected backend wants, or nil for the
// backends that take none. Keeping this in one place is what stops a new
// context-taking provider from silently getting no context.
private func sgSelectedBackendContextWindow() -> Int? {
    let backend: String = SGSimpleSettings.shared.translationBackend
    if backend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        return SGOpenAICasualTranslateConfig.contextMessageCount
    }
    if backend == SGSimpleSettings.TranslationBackend.openaiLuna.rawValue, isOpenAILunaTranslateConfigured {
        return SGOpenAILunaTranslateConfig.contextMessageCount
    }
    return nil
}

private func sgGatherCasualContext(account: Account, messageIds: [EngineMessage.Id]) -> Signal<[EngineMessage.Id: [SGCasualTranslateContextMessage]], NoError> {
    guard let window: Int = sgSelectedBackendContextWindow() else {
        return .single([:])
    }
    if messageIds.isEmpty {
        return .single([:])
    }
    return account.postbox.transaction { transaction -> [EngineMessage.Id: [SGCasualTranslateContextMessage]] in
        var result: [EngineMessage.Id: [SGCasualTranslateContextMessage]] = [:]
        let accountPeerId: PeerId = account.peerId
        for messageId in messageIds {
            guard let target = transaction.getMessage(messageId) else {
                continue
            }
            // Over-fetch: service messages, media without captions and the
            // anchor itself all get filtered out below.
            let view = transaction.getMessagesHistoryViewState(
                input: .single(peerId: messageId.peerId, threadId: target.threadId),
                ignoreMessagesInTimestampRange: nil,
                ignoreMessageIds: Set(),
                count: window * 4,
                clipHoles: true,
                anchor: .message(messageId),
                namespaces: .just(Set([Namespaces.Message.Cloud]))
            )
            var collected: [SGCasualTranslateContextMessage] = []
            for entry in view.entries {
                let message = entry.message
                if message.id == messageId {
                    continue
                }
                // Strictly preceding - a later message is not context the
                // sender could have been responding to.
                if message.index >= target.index {
                    continue
                }
                if message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continue
                }
                collected.append(SGCasualTranslateContextMessage(
                    sender: sgContextSenderLabel(message, accountPeerId: accountPeerId),
                    text: message.text
                ))
            }
            // entries run oldest-first, so the nearest context is at the end.
            if collected.count > window {
                collected = Array(collected.suffix(window))
            }
            if !collected.isEmpty {
                result[messageId] = collected
            }
        }
        return result
    }
}

func _internal_translateMessagesViaText(account: Account, messagesDict: [EngineMessage.Id: String], fromLang: String?, toLang: String, enableLocalIfPossible: Bool, generateEntitiesFunction: @escaping (String) -> [MessageTextEntity]) -> Signal<Never, TranslationError> {
    return sgGatherCasualContext(account: account, messageIds: Array(messagesDict.keys))
    |> castError(TranslationError.self)
    |> mapToSignal { contextByMessageId -> Signal<Never, TranslationError> in
    var listOfSignals: [Signal<Void, TranslationError>] = []
    for (messageId, text) in messagesDict {
        listOfSignals.append(
            //                _internal_translate(network: account.network, text: text, toLang: toLang)
            //                |> mapToSignal { result -> Signal<Void, TranslationError> in
            //                guard let translatedText = result else {
            //                    return .complete()
            //                }
            sgTranslateViaText(text, toLang, contextByMessageId[messageId] ?? [])
            |> mapError { _ -> TranslationError in
                return .generic
            }
            |> mapToSignal { translatedText -> Signal<Void, TranslationError> in
//                guard case let .result(translatedText) = result else {
//                    return .complete()
//                }
                return account.postbox.transaction { transaction in
                    transaction.updateMessage(messageId, update: { currentMessage in
                        let updatedAttribute: TranslationMessageAttribute = TranslationMessageAttribute(text: translatedText, entities: generateEntitiesFunction(translatedText), toLang: toLang)
                        let storeForwardInfo = currentMessage.forwardInfo.flatMap(StoreMessageForwardInfo.init)
                        var attributes = currentMessage.attributes.filter { !($0 is TranslationMessageAttribute) }

                        attributes.append(updatedAttribute)

                        return .update(StoreMessage(id: currentMessage.id, customStableId: nil, globallyUniqueId: currentMessage.globallyUniqueId, groupingKey: currentMessage.groupingKey, threadId: currentMessage.threadId, timestamp: currentMessage.timestamp, flags: StoreMessageFlags(currentMessage.flags), tags: currentMessage.tags, globalTags: currentMessage.globalTags, localTags: currentMessage.localTags, forwardInfo: storeForwardInfo, authorId: currentMessage.author?.id, text: currentMessage.text, attributes: attributes, media: currentMessage.media))
                    })
                }
                |> castError(TranslationError.self)
//                |> castError(TranslateFetchError.self)
            }
        )
    }
    return combineLatest(listOfSignals) |> ignoreValues
    }
}
