import Foundation
import SGAppGroupIdentifier
import SGLogging

let APP_GROUP_IDENTIFIER = sgAppGroupIdentifier()

public class SGSimpleSettings {
    
    public static let shared = SGSimpleSettings()
    
    private init() {
        setDefaultValues()
        migrate()
        preCacheValues()
    }
    
    private func setDefaultValues() {
        UserDefaults.standard.register(defaults: SGSimpleSettings.defaultValues)
        // Just in case group defaults will be nil
        UserDefaults.standard.register(defaults: SGSimpleSettings.groupDefaultValues)
        if let groupUserDefaults = UserDefaults(suiteName: APP_GROUP_IDENTIFIER) {
            groupUserDefaults.register(defaults: SGSimpleSettings.groupDefaultValues)
        }
    }
    
    private func migrate() {
        if !Bundle.main.bundlePath.hasSuffix(".appex"), let defaults = UserDefaults(suiteName: APP_GROUP_IDENTIFIER) {
            defaults.set(self.sendLargePhotos, forKey: Keys.sendLargePhotos.rawValue)
            defaults.set(self.outgoingPhotoQuality, forKey: Keys.outgoingPhotoQuality.rawValue)
        }
        let showRepostToStoryMigrationKey = "migrated_\(Keys.showRepostToStory.rawValue)"
        if let groupUserDefaults = UserDefaults(suiteName: APP_GROUP_IDENTIFIER) {
            if !groupUserDefaults.bool(forKey: showRepostToStoryMigrationKey) {
                self.showRepostToStoryV2 = self.showRepostToStory
                groupUserDefaults.set(true, forKey: showRepostToStoryMigrationKey)
                SGLogger.shared.log("SGSimpleSettings", "Migrated showRepostToStory. \(self.showRepostToStory) -> \(self.showRepostToStoryV2)")
            }
        } else {
            SGLogger.shared.log("SGSimpleSettings", "Unable to migrate showRepostToStory. Shared UserDefaults suite is not available for '\(APP_GROUP_IDENTIFIER)'.")
        }

        let chatListLinesMigrationKey = "migrated_\(Keys.chatListLines.rawValue)"
        if !UserDefaults.standard.bool(forKey: chatListLinesMigrationKey) {
            let legacyCompactMessagePreviewKey = "compactMessagePreview"
            if UserDefaults.standard.object(forKey: legacyCompactMessagePreviewKey) != nil {
                if UserDefaults.standard.bool(forKey: legacyCompactMessagePreviewKey) {
                    self.chatListLines = ChatListLines.one.rawValue
                }
                UserDefaults.standard.removeObject(forKey: legacyCompactMessagePreviewKey)
                SGLogger.shared.log("SGSimpleSettings", "Migrated compactMessagePreview -> chatListLines. \(self.chatListLines)")
            }
            UserDefaults.standard.set(true, forKey: chatListLinesMigrationKey)
        }
    }
    
    private func preCacheValues() {
        // let dispatchGroup = DispatchGroup()

        let tasks = [
//            { let _ = self.allChatsFolderPositionOverride },
            { let _ = self.tabBarSearchEnabled },
            { let _ = self.allChatsHidden },
            { let _ = self.hideTabBar },
            { let _ = self.bottomTabStyle },
            { let _ = self.compactChatList },
            { let _ = self.chatListLines },
            { let _ = self.compactFolderNames },
            { let _ = self.disableSwipeToRecordStory },
            { let _ = self.rememberLastFolder },
            { let _ = self.quickTranslateButton },
            { let _ = self.stickerSize },
            { let _ = self.stickerTimestamp },
            { let _ = self.hideReactions },
            { let _ = self.disableGalleryCamera },
            { let _ = self.disableSendAsButton },
            { let _ = self.disableSnapDeletionEffect },
            { let _ = self.startTelescopeWithRearCam },
            { let _ = self.hideRecordingButton },
            { let _ = self.inputToolbar },
            { let _ = self.dismissedSGSuggestions },
            { let _ = self.customAppBadge }
        ]

        tasks.forEach { task in
            DispatchQueue.global(qos: .background).async(/*group: dispatchGroup*/) {
                task()
            }
        }

        // dispatchGroup.notify(queue: DispatchQueue.main) {}
    }
    
    public func synchronizeShared() {
        if let groupUserDefaults = UserDefaults(suiteName: APP_GROUP_IDENTIFIER) {
            groupUserDefaults.synchronize()
        }
    }
    
    public enum Keys: String, CaseIterable {
        case hidePhoneInSettings
        case showTabNames
        case startTelescopeWithRearCam
        case accountColorsSaturation
        case uploadSpeedBoost
        case downloadSpeedBoost
        case bottomTabStyle
        case rememberLastFolder
        case lastAccountFolders
        case localDNSForProxyHost
        case sendLargePhotos
        case outgoingPhotoQuality
        case storyStealthMode
        case canUseStealthMode
        case disableSwipeToRecordStory
        case quickTranslateButton
        case outgoingLanguageTranslation
        // MARK: Swiftgram — per-contact call translation
        case contactNativeLanguage
        case callTranslationTargetLanguage
        case callTranslationEnabled
        case hideReactions
        case showRepostToStory
        case showRepostToStoryV2
        case contextShowSelectFromUser
        case contextShowSaveToCloud
        case contextShowRestrict
        // case contextShowBan
        case contextShowHideForwardName
        case contextShowReport
        case contextShowReply
        case contextShowPin
        case contextShowSaveMedia
        case contextShowMessageReplies
        case contextShowJson
        case contextTranslationCompare
        case disableScrollToNextChannel
        case disableScrollToNextTopic
        case disableChatSwipeOptions
        case disableDeleteChatSwipeOption
        case disableGalleryCamera
        case disableGalleryCameraPreview
        case disableSendAsButton
        case disableSnapDeletionEffect
        case stickerSize
        case stickerTimestamp
        case hideRecordingButton
        case hideTabBar
        case showDC
        case showCreationDate
        case showRegDate
        case regDateCache
        case compactChatList
        case chatListLines
        case compactFolderNames
        case allChatsTitleLengthOverride
//        case allChatsFolderPositionOverride
        case allChatsHidden
        case defaultEmojisFirst
        case messageDoubleTapActionOutgoing
        case wideChannelPosts
        case forceEmojiTab
        case forceBuiltInMic
        case secondsInMessages
        case hideChannelBottomButton
        case forceSystemSharing
        case confirmCalls
        case videoPIPSwipeDirection
        case legacyNotificationsFix
        case messageFilterKeywords
        case inputToolbar
        case pinnedMessageNotifications
        case mentionsAndRepliesNotifications
        case primaryUserId
        case status
        case dismissedSGSuggestions
        case duckyAppIconAvailable
        case transcriptionBackend
        case translationBackend
        case translatorLogsExpiration
        case customAppBadge
        case canUseNY
        case nyStyle
        case wideTabBar
        case tabBarSearchEnabled
        case hideStories
        case warnOnStoriesOpen
        case showProfileId
        case sendWithReturnKey
        case videoControlsInFooter
        case combinedMediaViewer
        case hideAccountInNotifications
        // MARK: Swiftgram - cooler video calls
        case callVideoResolution
        case callVideoFrameRate
        case callVideoMaxBitrate
        case callThermalAutoThrottle
        case callDimScreen
        case callReduceVideoEffects
        case callShowThermalStatus
    }

    // MARK: Swiftgram - cooler video calls
    // Limits applied to the outgoing camera video of a call. Each lower value
    // means less work for the camera ISP, the CPU colour conversion, the
    // hardware encoder and the radio, which is what keeps a phone cool on a
    // long video call. The first case of each enum is stock Telegram behaviour.

    /// Largest short side of the outgoing video, in pixels.
    public enum CallVideoResolution: String, CaseIterable {
        case p720
        case p540
        case p480
        case p360

        public var maxShortSide: Int32 {
            switch self {
            case .p720: return 0
            case .p540: return 540
            case .p480: return 480
            case .p360: return 360
            }
        }
    }

    public enum CallVideoFrameRate: String, CaseIterable {
        case fps30
        case fps24
        case fps20
        case fps15
        case fps12

        public var maxFps: Int32 {
            switch self {
            case .fps30: return 0
            case .fps24: return 24
            case .fps20: return 20
            case .fps15: return 15
            case .fps12: return 12
            }
        }
    }

    public enum CallVideoMaxBitrate: String, CaseIterable {
        case standard
        case kbps700
        case kbps500
        case kbps350
        case kbps250

        public var maxKbps: Int32 {
            switch self {
            case .standard: return 0
            case .kbps700: return 700
            case .kbps500: return 500
            case .kbps350: return 350
            case .kbps250: return 250
            }
        }
    }

    public enum CallDimScreen: String, CaseIterable {
        case off
        case whenHot
        case always
    }
    
    public enum DownloadSpeedBoostValues: String, CaseIterable {
        case none
        case medium
        case maximum
    }
    
    public enum BottomTabStyleValues: String, CaseIterable {
        case telegram
        case ios
    }
    
    public enum AllChatsTitleLengthOverride: String, CaseIterable {
        case none
        case short
        case long
    }
    
    public enum AllChatsFolderPositionOverride: String, CaseIterable {
        case none
        case last
        case hidden
    }

    public enum ChatListLines: String, CaseIterable {
        case three = "3"
        case two = "2"
        case one = "1"

        public static let defaultValue: ChatListLines = .three
    }
    
    public enum MessageDoubleTapAction: String, CaseIterable {
        case `default`
        case none
        case edit
    }
    
    public enum VideoPIPSwipeDirection: String, CaseIterable {
        case up
        case down
        case none
    }

    public enum TranscriptionBackend: String, CaseIterable {
        case `default`
        case apple
    }

    public enum TranslationBackend: String, CaseIterable {
        case `default`
        case gtranslate
        case system
        case azure
        case openai
        case openaiRealtime
        case openaiCasual
        case openaiLuna
        // NOTE: the old "update TranslationConfiguration" note here was stale.
        // TranslationConfiguration (AccountContext) is Telegram's *server*
        // app-config for translations_manual_enabled / translations_auto_enabled
        // and has nothing to do with these cases. Adding a case means updating
        // translationBackendUsesLocalText below, the three dispatch functions in
        // TelegramCore, the SGSettingsController picker, SGTranslationCompareModel
        // (both its init and start()), and the Backend.<case> string.
    }
        
    public enum PinnedMessageNotificationsSettings: String, CaseIterable {
        case `default`
        case silenced
        case disabled
    }
    
    public enum MentionsAndRepliesNotificationsSettings: String, CaseIterable {
        case `default`
        case silenced
        case disabled
    }

    public enum NYStyle: String, CaseIterable {
        case `default`
        case snow
        case lightning
    }
    
    public static let defaultValues: [String: Any] = [
        Keys.hidePhoneInSettings.rawValue: true,
        Keys.showTabNames.rawValue: true,
        Keys.startTelescopeWithRearCam.rawValue: false,
        Keys.accountColorsSaturation.rawValue: 100,
        Keys.uploadSpeedBoost.rawValue: false,
        Keys.downloadSpeedBoost.rawValue: DownloadSpeedBoostValues.none.rawValue,
        Keys.rememberLastFolder.rawValue: false,
        Keys.bottomTabStyle.rawValue: BottomTabStyleValues.telegram.rawValue,
        Keys.lastAccountFolders.rawValue: [:],
        Keys.localDNSForProxyHost.rawValue: false,
        Keys.sendLargePhotos.rawValue: false,
        Keys.outgoingPhotoQuality.rawValue: 70,
        Keys.storyStealthMode.rawValue: false,
        Keys.canUseStealthMode.rawValue: true,
        Keys.disableSwipeToRecordStory.rawValue: false,
        Keys.quickTranslateButton.rawValue: false,
        Keys.outgoingLanguageTranslation.rawValue: [:],
        Keys.contactNativeLanguage.rawValue: [:],
        Keys.callTranslationTargetLanguage.rawValue: [:],
        Keys.callTranslationEnabled.rawValue: [:],
        Keys.hideReactions.rawValue: false,
        Keys.showRepostToStory.rawValue: true,
        Keys.contextShowSelectFromUser.rawValue: true,
        Keys.contextShowSaveToCloud.rawValue: true,
        Keys.contextShowRestrict.rawValue: true,
        // Keys.contextShowBan.rawValue: true,
        Keys.contextShowHideForwardName.rawValue: true,
        Keys.contextShowReport.rawValue: true,
        Keys.contextShowReply.rawValue: true,
        Keys.contextShowPin.rawValue: true,
        Keys.contextShowSaveMedia.rawValue: true,
        Keys.contextShowMessageReplies.rawValue: true,
        Keys.contextShowJson.rawValue: false,
        Keys.contextTranslationCompare.rawValue: false,
        Keys.disableScrollToNextChannel.rawValue: false,
        Keys.disableScrollToNextTopic.rawValue: false,
        Keys.disableChatSwipeOptions.rawValue: false,
        Keys.disableDeleteChatSwipeOption.rawValue: false,
        Keys.disableGalleryCamera.rawValue: false,
        Keys.disableGalleryCameraPreview.rawValue: false,
        Keys.disableSendAsButton.rawValue: false,
        Keys.disableSnapDeletionEffect.rawValue: false,
        Keys.stickerSize.rawValue: 100,
        Keys.stickerTimestamp.rawValue: true,
        Keys.hideRecordingButton.rawValue: false,
        Keys.hideTabBar.rawValue: false,
        Keys.showDC.rawValue: false,
        Keys.showCreationDate.rawValue: true,
        Keys.showRegDate.rawValue: true,
        Keys.regDateCache.rawValue: [:],
        Keys.compactChatList.rawValue: false,
        Keys.chatListLines.rawValue: ChatListLines.defaultValue.rawValue,
        Keys.compactFolderNames.rawValue: false,
        Keys.allChatsTitleLengthOverride.rawValue: AllChatsTitleLengthOverride.none.rawValue,
//        Keys.allChatsFolderPositionOverride.rawValue: AllChatsFolderPositionOverride.none.rawValue
        Keys.allChatsHidden.rawValue: false,
        Keys.defaultEmojisFirst.rawValue: false,
        Keys.messageDoubleTapActionOutgoing.rawValue: MessageDoubleTapAction.default.rawValue,
        Keys.wideChannelPosts.rawValue: false,
        Keys.forceEmojiTab.rawValue: false,
        Keys.hideChannelBottomButton.rawValue: false,
        Keys.secondsInMessages.rawValue: false,
        Keys.forceSystemSharing.rawValue: false,
        Keys.confirmCalls.rawValue: true,
        Keys.videoPIPSwipeDirection.rawValue: VideoPIPSwipeDirection.up.rawValue,
        Keys.messageFilterKeywords.rawValue: [],
        Keys.inputToolbar.rawValue: false,
        Keys.primaryUserId.rawValue: "",
        Keys.dismissedSGSuggestions.rawValue: [],
        Keys.duckyAppIconAvailable.rawValue: true,
        Keys.transcriptionBackend.rawValue: TranscriptionBackend.default.rawValue,
        Keys.translationBackend.rawValue: TranslationBackend.default.rawValue,
        Keys.translatorLogsExpiration.rawValue: 0.0,
        Keys.customAppBadge.rawValue: "",
        Keys.canUseNY.rawValue: false,
        Keys.nyStyle.rawValue: NYStyle.default.rawValue,
        Keys.wideTabBar.rawValue: false,
        Keys.tabBarSearchEnabled.rawValue: true,
        Keys.hideStories.rawValue: false,
        Keys.warnOnStoriesOpen.rawValue: false,
        Keys.showProfileId.rawValue: true,
        Keys.sendWithReturnKey.rawValue: false,
        Keys.videoControlsInFooter.rawValue: false,
        Keys.combinedMediaViewer.rawValue: false,
        Keys.callVideoResolution.rawValue: CallVideoResolution.p720.rawValue,
        Keys.callVideoFrameRate.rawValue: CallVideoFrameRate.fps30.rawValue,
        Keys.callVideoMaxBitrate.rawValue: CallVideoMaxBitrate.standard.rawValue,
        Keys.callThermalAutoThrottle.rawValue: true,
        Keys.callDimScreen.rawValue: CallDimScreen.off.rawValue,
        Keys.callReduceVideoEffects.rawValue: false,
        Keys.callShowThermalStatus.rawValue: true
    ]
    
    public static let groupDefaultValues: [String: Any] = [
        Keys.legacyNotificationsFix.rawValue: false,
        Keys.pinnedMessageNotifications.rawValue: PinnedMessageNotificationsSettings.default.rawValue,
        Keys.mentionsAndRepliesNotifications.rawValue: MentionsAndRepliesNotificationsSettings.default.rawValue,
        Keys.status.rawValue: 1,
        Keys.showRepostToStoryV2.rawValue: true,
        Keys.hideAccountInNotifications.rawValue: false,
    ]
    
    @UserDefault(key: Keys.hidePhoneInSettings.rawValue)
    public var hidePhoneInSettings: Bool
    
    @UserDefault(key: Keys.showTabNames.rawValue)
    public var showTabNames: Bool
    
    @UserDefault(key: Keys.startTelescopeWithRearCam.rawValue)
    public var startTelescopeWithRearCam: Bool
    
    @UserDefault(key: Keys.accountColorsSaturation.rawValue)
    public var accountColorsSaturation: Int32
    
    @UserDefault(key: Keys.uploadSpeedBoost.rawValue)
    public var uploadSpeedBoost: Bool
    
    @UserDefault(key: Keys.downloadSpeedBoost.rawValue)
    public var downloadSpeedBoost: String
    
    @UserDefault(key: Keys.rememberLastFolder.rawValue)
    public var rememberLastFolder: Bool
    
    // Disabled while Telegram is migrating to Glass
    // @UserDefault(key: Keys.bottomTabStyle.rawValue)
    public var bottomTabStyle: String {
        set {}
        get {
            return BottomTabStyleValues.ios.rawValue
        }
    }
    
    public var lastAccountFolders = UserDefaultsBackedDictionary<String, Int32>(userDefaultsKey: Keys.lastAccountFolders.rawValue, threadSafe: false)
    
    @UserDefault(key: Keys.localDNSForProxyHost.rawValue)
    public var localDNSForProxyHost: Bool
    
    @UserDefault(key: Keys.sendLargePhotos.rawValue)
    public var sendLargePhotos: Bool {
        didSet { UserDefaults(suiteName: APP_GROUP_IDENTIFIER)?.set(self.sendLargePhotos, forKey: Keys.sendLargePhotos.rawValue) }
    }
    
    @UserDefault(key: Keys.outgoingPhotoQuality.rawValue)
    public var outgoingPhotoQuality: Int32 {
        didSet { UserDefaults(suiteName: APP_GROUP_IDENTIFIER)?.set(self.outgoingPhotoQuality, forKey: Keys.outgoingPhotoQuality.rawValue) }
    }

    // Read fresh values across processes; extension-local defaults do not contain the app's preferences.
    public var sharePhotoSettings: (sendLargePhotos: Bool, quality: Double) {
        let defaults = UserDefaults(suiteName: APP_GROUP_IDENTIFIER)
        let large = defaults?.object(forKey: Keys.sendLargePhotos.rawValue) as? Bool ?? false
        let quality = defaults?.object(forKey: Keys.outgoingPhotoQuality.rawValue) as? NSNumber
        return (large, Double(min(100, max(0, quality?.intValue ?? 70))) / 100.0)
    }

    @UserDefault(key: Keys.hideStories.rawValue)
    public var hideStories: Bool

    @UserDefault(key: Keys.warnOnStoriesOpen.rawValue)
    public var warnOnStoriesOpen: Bool
    
    @UserDefault(key: Keys.storyStealthMode.rawValue)
    public var storyStealthMode: Bool
    
    @UserDefault(key: Keys.canUseStealthMode.rawValue)
    public var canUseStealthMode: Bool    
    
    @UserDefault(key: Keys.disableSwipeToRecordStory.rawValue)
    public var disableSwipeToRecordStory: Bool   
    
    @UserDefault(key: Keys.quickTranslateButton.rawValue)
    public var quickTranslateButton: Bool
    
    public var outgoingLanguageTranslation = UserDefaultsBackedDictionary<String, String>(userDefaultsKey: Keys.outgoingLanguageTranslation.rawValue, threadSafe: false)

    // MARK: Swiftgram
    // The language the contact actually speaks, as an IETF BCP 47 tag ("pt-BR",
    // "es", "zh-Hans"). Set by hand from the contact's info screen; there is no
    // reliable way to learn it from Telegram — `Api.User.langCode` is the
    // client's *interface* language and is discarded by TelegramCore anyway.
    // Keyed by makeContactLanguageKey(accountId:peerId:).
    public var contactNativeLanguage = UserDefaultsBackedDictionary<String, String>(userDefaultsKey: Keys.contactNativeLanguage.rawValue, threadSafe: true)

    // MARK: Swiftgram
    // Explicit per-contact override of the call-translation target language.
    // Absent means "follow contactNativeLanguage"; once the user picks a
    // language from the in-call menu we record it here so it survives the call.
    public var callTranslationTargetLanguage = UserDefaultsBackedDictionary<String, String>(userDefaultsKey: Keys.callTranslationTargetLanguage.rawValue, threadSafe: true)

    // MARK: Swiftgram
    // Whether live call translation is on for this contact. Absent means off:
    // translation is opt-in per contact, and the choice is remembered.
    public var callTranslationEnabled = UserDefaultsBackedDictionary<String, Bool>(userDefaultsKey: Keys.callTranslationEnabled.rawValue, threadSafe: true)
    
    @UserDefault(key: Keys.hideReactions.rawValue)
    public var hideReactions: Bool

    // @available(*, deprecated, message: "Use showRepostToStoryV2 instead")
    @UserDefault(key: Keys.showRepostToStory.rawValue)
    public var showRepostToStory: Bool

    @UserDefault(key: Keys.showRepostToStoryV2.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var showRepostToStoryV2: Bool

    @UserDefault(key: Keys.contextShowRestrict.rawValue)
    public var contextShowRestrict: Bool

    /*@UserDefault(key: Keys.contextShowBan.rawValue)
    public var contextShowBan: Bool*/

    @UserDefault(key: Keys.contextShowSelectFromUser.rawValue)
    public var contextShowSelectFromUser: Bool

    @UserDefault(key: Keys.contextShowSaveToCloud.rawValue)
    public var contextShowSaveToCloud: Bool

    @UserDefault(key: Keys.contextShowHideForwardName.rawValue)
    public var contextShowHideForwardName: Bool

    @UserDefault(key: Keys.contextShowReport.rawValue)
    public var contextShowReport: Bool

    @UserDefault(key: Keys.contextShowReply.rawValue)
    public var contextShowReply: Bool

    @UserDefault(key: Keys.contextShowPin.rawValue)
    public var contextShowPin: Bool

    @UserDefault(key: Keys.contextShowSaveMedia.rawValue)
    public var contextShowSaveMedia: Bool

    @UserDefault(key: Keys.contextShowMessageReplies.rawValue)
    public var contextShowMessageReplies: Bool
    
    @UserDefault(key: Keys.contextShowJson.rawValue)
    public var contextShowJson: Bool

    @UserDefault(key: Keys.contextTranslationCompare.rawValue)
    public var contextTranslationCompare: Bool
    
    @UserDefault(key: Keys.disableScrollToNextChannel.rawValue)
    public var disableScrollToNextChannel: Bool

    @UserDefault(key: Keys.disableScrollToNextTopic.rawValue)
    public var disableScrollToNextTopic: Bool

    @UserDefault(key: Keys.disableChatSwipeOptions.rawValue)
    public var disableChatSwipeOptions: Bool

    @UserDefault(key: Keys.disableDeleteChatSwipeOption.rawValue)
    public var disableDeleteChatSwipeOption: Bool

    @UserDefault(key: Keys.disableGalleryCamera.rawValue)
    public var disableGalleryCamera: Bool

    @UserDefault(key: Keys.disableGalleryCameraPreview.rawValue)
    public var disableGalleryCameraPreview: Bool

    @UserDefault(key: Keys.disableSendAsButton.rawValue)
    public var disableSendAsButton: Bool

    @UserDefault(key: Keys.disableSnapDeletionEffect.rawValue)
    public var disableSnapDeletionEffect: Bool
    
    @UserDefault(key: Keys.stickerSize.rawValue)
    public var stickerSize: Int32
    
    @UserDefault(key: Keys.stickerTimestamp.rawValue)
    public var stickerTimestamp: Bool    

    @UserDefault(key: Keys.hideRecordingButton.rawValue)
    public var hideRecordingButton: Bool
    
    @UserDefault(key: Keys.hideTabBar.rawValue)
    public var hideTabBar: Bool

    @UserDefault(key: Keys.showProfileId.rawValue)
    public var showProfileId: Bool
    
    @UserDefault(key: Keys.showDC.rawValue)
    public var showDC: Bool
    
    @UserDefault(key: Keys.showCreationDate.rawValue)
    public var showCreationDate: Bool

    @UserDefault(key: Keys.showRegDate.rawValue)
    public var showRegDate: Bool

    public var regDateCache = UserDefaultsBackedDictionary<String, Data>(userDefaultsKey: Keys.regDateCache.rawValue, threadSafe: false)
    
    @UserDefault(key: Keys.compactChatList.rawValue)
    public var compactChatList: Bool

    @UserDefault(key: Keys.chatListLines.rawValue)
    public var chatListLines: String

    @UserDefault(key: Keys.compactFolderNames.rawValue)
    public var compactFolderNames: Bool
    
    @UserDefault(key: Keys.allChatsTitleLengthOverride.rawValue)
    public var allChatsTitleLengthOverride: String
//    
//    @UserDefault(key: Keys.allChatsFolderPositionOverride.rawValue)
//    public var allChatsFolderPositionOverride: String
    @UserDefault(key: Keys.allChatsHidden.rawValue)
    public var allChatsHidden: Bool

    @UserDefault(key: Keys.defaultEmojisFirst.rawValue)
    public var defaultEmojisFirst: Bool
    
    @UserDefault(key: Keys.messageDoubleTapActionOutgoing.rawValue)
    public var messageDoubleTapActionOutgoing: String
    
    @UserDefault(key: Keys.wideChannelPosts.rawValue)
    public var wideChannelPosts: Bool

    @UserDefault(key: Keys.forceEmojiTab.rawValue)
    public var forceEmojiTab: Bool
    
    @UserDefault(key: Keys.forceBuiltInMic.rawValue)
    public var forceBuiltInMic: Bool
    
    @UserDefault(key: Keys.secondsInMessages.rawValue)
    public var secondsInMessages: Bool
    
    @UserDefault(key: Keys.hideChannelBottomButton.rawValue)
    public var hideChannelBottomButton: Bool

    @UserDefault(key: Keys.forceSystemSharing.rawValue)
    public var forceSystemSharing: Bool

    @UserDefault(key: Keys.confirmCalls.rawValue)
    public var confirmCalls: Bool
    
    @UserDefault(key: Keys.videoPIPSwipeDirection.rawValue)
    public var videoPIPSwipeDirection: String

    @UserDefault(key: Keys.legacyNotificationsFix.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var legacyNotificationsFix: Bool
    
    @UserDefault(key: Keys.status.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var status: Int64

    public var ephemeralStatus: Int64 = 1
    
    @UserDefault(key: Keys.messageFilterKeywords.rawValue)
    public var messageFilterKeywords: [String]
    
    @UserDefault(key: Keys.inputToolbar.rawValue)
    public var inputToolbar: Bool

    @UserDefault(key: Keys.sendWithReturnKey.rawValue)
    public var sendWithReturnKey: Bool
    
    @UserDefault(key: Keys.pinnedMessageNotifications.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var pinnedMessageNotifications: String
    
    @UserDefault(key: Keys.mentionsAndRepliesNotifications.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var mentionsAndRepliesNotifications: String
    
    @UserDefault(key: Keys.primaryUserId.rawValue)
    public var primaryUserId: String

    @UserDefault(key: Keys.dismissedSGSuggestions.rawValue)
    public var dismissedSGSuggestions: [String]

    @UserDefault(key: Keys.duckyAppIconAvailable.rawValue)
    public var duckyAppIconAvailable: Bool

    @UserDefault(key: Keys.transcriptionBackend.rawValue)
    public var transcriptionBackend: String

    @UserDefault(key: Keys.translationBackend.rawValue)
    public var translationBackend: String

    @UserDefault(key: Keys.translatorLogsExpiration.rawValue)
    private var translatorLogsExpiration: Double

    public var translatorLogsEnabled: Bool {
        if self.translatorLogsExpiration > Date().timeIntervalSince1970 {
            return true
        }
        if self.translatorLogsExpiration != 0.0 {
            self.translatorLogsExpiration = 0.0
        }
        return false
    }

    public func setTranslatorLogsEnabled(_ enabled: Bool) {
        self.translatorLogsExpiration = enabled ? Date().addingTimeInterval(24.0 * 60.0 * 60.0).timeIntervalSince1970 : 0.0
    }

    @UserDefault(key: Keys.customAppBadge.rawValue)
    public var customAppBadge: String

    @UserDefault(key: Keys.canUseNY.rawValue)
    public var canUseNY: Bool

    @UserDefault(key: Keys.nyStyle.rawValue)
    public var nyStyle: String

    @UserDefault(key: Keys.wideTabBar.rawValue)
    public var wideTabBar: Bool
    
    @UserDefault(key: Keys.tabBarSearchEnabled.rawValue)
    public var tabBarSearchEnabled: Bool

    @UserDefault(key: Keys.videoControlsInFooter.rawValue)
    public var videoControlsInFooter: Bool

    @UserDefault(key: Keys.combinedMediaViewer.rawValue)
    public var combinedMediaViewer: Bool

    @UserDefault(key: Keys.hideAccountInNotifications.rawValue, userDefaults: UserDefaults(suiteName: APP_GROUP_IDENTIFIER) ?? .standard)
    public var hideAccountInNotifications: Bool
    // MARK: Swiftgram - cooler video calls
    @UserDefault(key: Keys.callVideoResolution.rawValue)
    public var callVideoResolution: String

    @UserDefault(key: Keys.callVideoFrameRate.rawValue)
    public var callVideoFrameRate: String

    @UserDefault(key: Keys.callVideoMaxBitrate.rawValue)
    public var callVideoMaxBitrate: String

    @UserDefault(key: Keys.callThermalAutoThrottle.rawValue)
    public var callThermalAutoThrottle: Bool

    @UserDefault(key: Keys.callDimScreen.rawValue)
    public var callDimScreen: String

    @UserDefault(key: Keys.callReduceVideoEffects.rawValue)
    public var callReduceVideoEffects: Bool

    @UserDefault(key: Keys.callShowThermalStatus.rawValue)
    public var callShowThermalStatus: Bool
}

extension SGSimpleSettings {
    public var callVideoResolutionEnum: CallVideoResolution {
        return CallVideoResolution(rawValue: self.callVideoResolution) ?? .p720
    }

    public var callVideoFrameRateEnum: CallVideoFrameRate {
        return CallVideoFrameRate(rawValue: self.callVideoFrameRate) ?? .fps30
    }

    public var callVideoMaxBitrateEnum: CallVideoMaxBitrate {
        return CallVideoMaxBitrate(rawValue: self.callVideoMaxBitrate) ?? .standard
    }

    public var callDimScreenEnum: CallDimScreen {
        return CallDimScreen(rawValue: self.callDimScreen) ?? .off
    }
}

extension SGSimpleSettings {
    public var isStealthModeEnabled: Bool {
        return storyStealthMode && canUseStealthMode
    }
    
    public static func makeOutgoingLanguageTranslationKey(accountId: Int64, peerId: Int64) -> String {
        return "\(accountId):\(peerId)"
    }

    // MARK: Swiftgram
    // Shares the "accountId:peerId" shape with the outgoing-translation key, but
    // is deliberately a separate function: these settings live in their own
    // dictionaries and should not silently inherit each other's key format if
    // one of them ever changes.
    public static func makeContactLanguageKey(accountId: Int64, peerId: Int64) -> String {
        return "\(accountId):\(peerId)"
    }
}

// MARK: Swiftgram — per-contact call translation
extension SGSimpleSettings {
    /// The contact's native language as an IETF BCP 47 tag, or nil if unset.
    public func contactNativeLanguageCode(accountId: Int64, peerId: Int64) -> String? {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        guard let value = self.contactNativeLanguage[key], !value.isEmpty else {
            return nil
        }
        return value
    }

    public func setContactNativeLanguage(_ language: String?, accountId: Int64, peerId: Int64) {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        if let language = language, !language.isEmpty {
            self.contactNativeLanguage[key] = language
        } else {
            self.contactNativeLanguage[key] = nil
        }
    }

    /// The language calls with this contact are translated *into*.
    ///
    /// An explicit in-call choice wins; otherwise we fall back to the contact's
    /// native language. Returns nil when neither is known, which callers treat
    /// as "translation cannot run yet" rather than guessing a language.
    public func resolvedCallTranslationTargetLanguage(accountId: Int64, peerId: Int64) -> String? {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        if let override = self.callTranslationTargetLanguage[key], !override.isEmpty {
            return override
        }
        return self.contactNativeLanguageCode(accountId: accountId, peerId: peerId)
    }

    /// Records an explicit target-language choice. Passing nil clears the
    /// override so the contact's native language takes over again.
    public func setCallTranslationTargetLanguage(_ language: String?, accountId: Int64, peerId: Int64) {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        if let language = language, !language.isEmpty {
            self.callTranslationTargetLanguage[key] = language
        } else {
            self.callTranslationTargetLanguage[key] = nil
        }
    }

    /// Whether live translation is enabled for calls with this contact.
    /// Defaults to false: translation streams audio to a third party, so it
    /// never turns itself on.
    public func isCallTranslationEnabled(accountId: Int64, peerId: Int64) -> Bool {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        return self.callTranslationEnabled[key] ?? false
    }

    public func setCallTranslationEnabled(_ enabled: Bool, accountId: Int64, peerId: Int64) {
        let key = SGSimpleSettings.makeContactLanguageKey(accountId: accountId, peerId: peerId)
        self.callTranslationEnabled[key] = enabled
    }
}

extension SGSimpleSettings {
    public var translationBackendEnum: SGSimpleSettings.TranslationBackend {
        return TranslationBackend(rawValue: translationBackend) ?? .default
    }

    // MARK: Swiftgram
    // Backends that translate text on the client instead of going through
    // Telegram's own translation API. Callers use this to decide whether the
    // "via text" path is required regardless of Premium status.
    public var translationBackendUsesLocalText: Bool {
        switch self.translationBackendEnum {
        case .gtranslate, .azure, .openai, .openaiRealtime, .openaiCasual, .openaiLuna:
            return true
        case .default, .system:
            return false
        }
    }
    
    public var transcriptionBackendEnum: SGSimpleSettings.TranscriptionBackend {
        return TranscriptionBackend(rawValue: transcriptionBackend) ?? .default
    }
}

extension SGSimpleSettings {
    public var isNYEnabled: Bool {
        return canUseNY && NYStyle(rawValue: nyStyle) != .default
    }
}

public func getSGDownloadPartSize(_ default: Int64, fileSize: Int64?) -> Int64 {
    let currentDownloadSetting = SGSimpleSettings.shared.downloadSpeedBoost
    // Increasing chunk size for small files make it worse in terms of overall download performance
    let smallFileSizeThreshold = 1 * 1024 * 1024 // 1 MB
    switch (currentDownloadSetting) {
        case SGSimpleSettings.DownloadSpeedBoostValues.medium.rawValue:
            if let fileSize, fileSize <= smallFileSizeThreshold {
                return `default`
            }
            return 512 * 1024
        case SGSimpleSettings.DownloadSpeedBoostValues.maximum.rawValue:
            if let fileSize, fileSize <= smallFileSizeThreshold {
                return `default`
            }
            return 1024 * 1024
        default:
            return `default`
    }
}

public func getSGMaxPendingParts(_ default: Int) -> Int {
    let currentDownloadSetting = SGSimpleSettings.shared.downloadSpeedBoost
    switch (currentDownloadSetting) {
        case SGSimpleSettings.DownloadSpeedBoostValues.medium.rawValue:
            return 8
        case SGSimpleSettings.DownloadSpeedBoostValues.maximum.rawValue:
            return 12
        default:
            return `default`
    }
}

public func sgUseShortAllChatsTitle(_ default: Bool) -> Bool {
    let currentOverride = SGSimpleSettings.shared.allChatsTitleLengthOverride
    switch (currentOverride) {
        case SGSimpleSettings.AllChatsTitleLengthOverride.short.rawValue:
            return true
        case SGSimpleSettings.AllChatsTitleLengthOverride.long.rawValue:
            return false
        default:
            return `default`
    }
}
