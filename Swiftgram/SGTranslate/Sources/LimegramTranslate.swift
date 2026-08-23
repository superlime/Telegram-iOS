import SGAzureTranslate
import SGGTranslate
import SGOpenAITranslate
import SGSimpleSettings
import SGOpenAIRealtimeTranslate
import SGOpenAICasualTranslate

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
            |> mapError { _ -> TranslationError in
                return .generic
            }
        return realtimeSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        let casualSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAICasualTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { _ -> TranslationError in
                return .generic
            }
        return casualSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openai.rawValue, isOpenAITranslateConfigured {
        let openAISignal: Signal<(String, [MessageTextEntity])?, TranslationError> = openAITranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { _ -> TranslationError in
                return .generic
            }
        return openAISignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
                        return originalError
                    }
            }
    }

    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.azure.rawValue, isAzureTranslateConfigured {
        let azureSignal: Signal<(String, [MessageTextEntity])?, TranslationError> = azureTranslate(text, toLang)
            |> map { translated -> (String, [MessageTextEntity])? in
                return (translated, [])
            }
            |> mapError { _ -> TranslationError in
                return .generic
            }
        return azureSignal
            |> `catch` { originalError -> Signal<(String, [MessageTextEntity])?, TranslationError> in
                return gtranslate(text, toLang)
                    |> map { translated -> (String, [MessageTextEntity])? in
                        return (translated, [])
                    }
                    |> mapError { _ -> TranslationError in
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
            |> mapError { _ -> TranslationError in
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
            |> mapError { _ -> TranslationError in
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
            |> mapError { _ -> TranslationError in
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
            |> mapError { _ -> TranslationError in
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
private func sgTranslateViaText(_ text: String, _ toLang: String) -> Signal<String, TranslateFetchError> {
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiRealtime.rawValue, isOpenAIRealtimeTranslateConfigured {
        return openAIRealtimeTranslate(text, toLang)
            |> mapError { _ -> TranslateFetchError in
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openaiCasual.rawValue, isOpenAICasualTranslateConfigured {
        return openAICasualTranslate(text, toLang)
            |> mapError { _ -> TranslateFetchError in
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.openai.rawValue, isOpenAITranslateConfigured {
        return openAITranslate(text, toLang)
            |> mapError { _ -> TranslateFetchError in
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    if SGSimpleSettings.shared.translationBackend == SGSimpleSettings.TranslationBackend.azure.rawValue, isAzureTranslateConfigured {
        return azureTranslate(text, toLang)
            |> mapError { _ -> TranslateFetchError in
                return .network
            }
            |> `catch` { _ -> Signal<String, TranslateFetchError> in
                return gtranslate(text, toLang)
            }
    }
    return gtranslate(text, toLang)
}

// Limegram's version of the per-message "via text" translation, used instead of Swiftgram's
// (same name, different labels, in SGTranslate.swift) when a Limegram backend is selected.
func _internal_translateMessagesViaText(account: Account, messagesDict: [EngineMessage.Id: String], fromLang: String?, toLang: String, enableLocalIfPossible: Bool, generateEntitiesFunction: @escaping (String) -> [MessageTextEntity]) -> Signal<Never, TranslationError> {
    var listOfSignals: [Signal<Void, TranslationError>] = []
    for (messageId, text) in messagesDict {
        listOfSignals.append(
            //                _internal_translate(network: account.network, text: text, toLang: toLang)
            //                |> mapToSignal { result -> Signal<Void, TranslationError> in
            //                guard let translatedText = result else {
            //                    return .complete()
            //                }
            sgTranslateViaText(text, toLang)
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
