import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramAudio
import AccountContext
import TelegramPresentationData
import SwiftSignalKit
import CallScreen
import ComponentDisplayAdapters
import ComponentFlow
import CallsEmoji
import AvatarNode
import TinyThumbnail
import ImageBlur
import TelegramVoip
import MetalEngine
import DeviceAccess
import LibYuvBinding
// MARK: Swiftgram
import SGSimpleSettings
import SGCallTranslation
import SGCallThermal
import SGLogging

final class CallControllerNodeV2: ViewControllerTracingNode, CallControllerNodeProtocol {
    private struct PanGestureState {
        var offsetFraction: CGFloat
        
        init(offsetFraction: CGFloat) {
            self.offsetFraction = offsetFraction
        }
    }
    
    private let sharedContext: SharedAccountContext
    private let presentationData: PresentationData
    private let statusBar: StatusBar
    private let call: PresentationCall
    
    private let containerView: UIView
    private let callScreen: PrivateCallScreen
    private var callScreenState: PrivateCallScreen.State?
    // MARK: Swiftgram
    fileprivate var sgTranslationSession: SGCallTranslationSession?
    fileprivate var sgTranslationIsEnabled: Bool = false
    fileprivate var sgDidAutoStartTranslation: Bool = false
    fileprivate var sgActionSheet: ActionSheetController?
    fileprivate var sgThermalDisposable: Disposable?
    fileprivate var sgThermalReading: SGThermalReading?
    fileprivate var sgAppObservers: [NSObjectProtocol] = []
    /// Brightness before this screen dimmed it; non-nil while dimmed.
    fileprivate var sgSavedBrightness: CGFloat?
    /// Between animateIn and animateOut. Dimming only applies while the call
    /// screen is actually showing, not while it is minimised.
    fileprivate var sgIsOnScreen: Bool = false
    
    let isReady = Promise<Bool>()
    private var didInitializeIsReady: Bool = false
    
    private var callStartTimestamp: Double?
    private var smoothSignalQuality: Double?
    private var smoothSignalQualityTarget: Double?
    
    private var callState: PresentationCallState?
    var isMuted: Bool = false
    
    var toggleMute: (() -> Void)?
    var setCurrentAudioOutput: ((AudioSessionOutput) -> Void)?
    var beginAudioOuputSelection: ((Bool, UIView?) -> Void)?
    var acceptCall: (() -> Void)?
    var endCall: (() -> Void)?
    var back: (() -> Void)?
    var presentCallRating: ((CallId, Bool) -> Void)?
    var present: ((ViewController) -> Void)?
    var callEnded: ((Bool) -> Void)?
    var willBeDismissedInteractively: (() -> Void)?
    var dismissedInteractively: (() -> Void)?
    var dismissAllTooltips: (() -> Void)?
    var restoreUIForPictureInPicture: ((@escaping (Bool) -> Void) -> Void)?
    var conferenceAddParticipant: (() -> Void)?
    
    private var emojiKey: (data: Data, resolvedKey: [String])?
    private var validLayout: (layout: ContainerViewLayout, navigationBarHeight: CGFloat)?
    
    /// The physical orientation of the device, tracked here because `CallController` is
    /// portrait-locked and the interface never rotates on iPhone. Only the four orientations that
    /// say which way the screen faces the user are stored; face up, face down and unknown keep the
    /// previous value, as the interface itself would. `nil` until the device has reported one,
    /// which on a device lying flat can take until the user picks it up; the layout then assumes
    /// the orientation the interface reports, which is what a surface that follows the device
    /// would have said and yields no correction.
    private var deviceOrientation: UIDeviceOrientation?
    private var deviceOrientationObserver: NSObjectProtocol?
    
    private var currentPeer: EnginePeer?
    private var peerAvatarDisposable: Disposable?
    
    private var availableAudioOutputs: [AudioSessionOutput]?
    private var currentAudioOutput: AudioSessionOutput?
    private var isMicrophoneMutedDisposable: Disposable?
    private var audioLevelDisposable: Disposable?
    private var audioOutputCheckTimer: Foundation.Timer?
    
    private var applicationInForegroundDisposable: Disposable?
    
    private var localVideo: AdaptedCallVideoSource?
    private var remoteVideo: AdaptedCallVideoSource?
    
    private var panGestureState: PanGestureState?
    private var notifyDismissedInteractivelyOnPanGestureApply: Bool = false
    
    private var signalQualityTimer: Foundation.Timer?
    
    init(
        sharedContext: SharedAccountContext,
        presentationData: PresentationData,
        statusBar: StatusBar,
        debugInfo: Signal<(String, String), NoError>,
        easyDebugAccess: Bool,
        call: PresentationCall
    ) {
        self.sharedContext = sharedContext
        self.presentationData = presentationData
        self.statusBar = statusBar
        self.call = call
        
        self.containerView = UIView()
        self.containerView.clipsToBounds = true
        self.callScreen = PrivateCallScreen()
        
        super.init()
        
        self.view.addSubview(self.containerView)
        self.containerView.addSubview(self.callScreen)
        
        // UIKit posts orientation changes only while someone generates them; the camera capturer
        // does so only while the local camera is on, and the remote video must follow the phone
        // even with our camera off.
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        self.deviceOrientation = CallControllerNodeV2.trackedDeviceOrientation(UIDevice.current.orientation)
        self.deviceOrientationObserver = NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main, using: { [weak self] _ in
            guard let self else {
                return
            }
            guard let deviceOrientation = CallControllerNodeV2.trackedDeviceOrientation(UIDevice.current.orientation) else {
                return
            }
            if self.deviceOrientation != deviceOrientation {
                self.deviceOrientation = deviceOrientation
                if let layout = self.validLayout?.layout, case .tablet = layout.deviceMetrics.type {
                    // The interface follows the device here and its own layout pass carries the
                    // new value. Relayouting now would correct the remote video against the
                    // outgoing interface orientation until that pass arrives.
                } else {
                    self.update(transition: .animated(duration: 0.3, curve: .easeInOut))
                }
            }
        })
        
        self.callScreen.speakerAction = { [weak self] in
            guard let self else {
                return
            }
            self.beginAudioOuputSelection?(false, self.callScreen.speakerButtonView)
        }
        self.callScreen.videoAction = { [weak self] in
            guard let self else {
                return
            }
            self.toggleVideo()
        }
        
        // MARK: Swiftgram
        self.callScreen.translationAction = { [weak self] in
            guard let self else {
                return
            }
            self.sgSetTranslationEnabled(!self.sgTranslationIsEnabled)
        }
        self.callScreen.translationMenuAction = { [weak self] in
            guard let self else {
                return
            }
            self.sgPresentTranslationMenu()
        }
        self.callScreen.flipCameraAction = { [weak self] in
            guard let self else {
                return
            }
            self.call.switchVideoCamera()
        }
        self.callScreen.microhoneMuteAction = { [weak self] in
            guard let self else {
                return
            }
            
            self.call.toggleIsMuted()
        }
        self.callScreen.endCallAction = { [weak self] in
            guard let self else {
                return
            }
            self.endCall?()
        }
        self.callScreen.backAction = { [weak self] in
            guard let self else {
                return
            }
            self.back?()
            self.callScreen.beginPictureInPictureIfPossible()
        }
        self.callScreen.closeAction = { [weak self] in
            guard let self else {
                return
            }
            self.dismissedInteractively?()
        }
        self.callScreen.restoreUIForPictureInPicture = { [weak self] completion in
            guard let self else {
                completion(false)
                return
            }
            self.restoreUIForPictureInPicture?(completion)
        }
        self.callScreen.conferenceAddParticipant = { [weak self] in
            guard let self else {
                return
            }
            self.conferenceAddParticipant?()
        }

        var enableVideoSharpening = false
        if let data = call.context.currentAppConfiguration.with({ $0 }).data, let value = data["ios_call_video_sharpening"] as? Double {
            enableVideoSharpening = value != 0.0
        }
        // MARK: Swiftgram
        if SGSimpleSettings.shared.callReduceVideoEffects {
            enableVideoSharpening = false
        }
        
        self.callScreenState = PrivateCallScreen.State(
            strings: presentationData.strings,
            lifecycleState: .connecting,
            name: " ",
            shortName: " ",
            avatarImage: nil,
            audioOutput: .internalSpeaker,
            canSwitchAudioOutput: true,
            isLocalAudioMuted: false,
            isRemoteAudioMuted: false,
            localVideo: nil,
            remoteVideo: nil,
            isRemoteBatteryLow: false,
            isEnergySavingEnabled: !self.sharedContext.energyUsageSettings.fullTranslucency,
            isConferencePossible: false,
            enableVideoSharpening: enableVideoSharpening,
            // MARK: Swiftgram
            // nil hides the button entirely. It only appears once both services
            // are configured and this contact has a language to translate into,
            // rather than offering a control that cannot work.
            translationEnabled: SGCallTranslationSession.isAvailable(
                accountPeerId: call.context.account.peerId,
                peerId: call.peerId
            ) ? SGSimpleSettings.shared.isCallTranslationEnabled(
                accountId: call.context.account.peerId.id._internalGetInt64Value(),
                peerId: call.peerId.id._internalGetInt64Value()
            ) : nil,
            sgReduceVideoEffects: SGSimpleSettings.shared.callReduceVideoEffects
        )
        
        self.isMicrophoneMutedDisposable = (call.isMuted
        |> deliverOnMainQueue).startStrict(next: { [weak self] isMuted in
            guard let self, var callScreenState = self.callScreenState else {
                return
            }
            self.isMuted = isMuted
            if callScreenState.isLocalAudioMuted != isMuted {
                callScreenState.isLocalAudioMuted = isMuted
                self.callScreenState = callScreenState
                self.update(transition: .animated(duration: 0.3, curve: .spring))
            }
        })
        
        self.audioLevelDisposable = (call.audioLevel
        |> deliverOnMainQueue).start(next: { [weak self] audioLevel in
            guard let self else {
                return
            }
            self.callScreen.addIncomingAudioLevel(value: audioLevel)
        })
        
        self.view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(self.panGesture(_:))))
        
        self.signalQualityTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true, block: { [weak self] _ in
            guard let self else {
                return
            }
            if let smoothSignalQuality = self.smoothSignalQuality, let smoothSignalQualityTarget = self.smoothSignalQualityTarget {
                let updatedSmoothSignalQuality = (smoothSignalQuality + smoothSignalQualityTarget) * 0.5
                if abs(updatedSmoothSignalQuality - smoothSignalQuality) > 0.001 {
                    self.smoothSignalQuality = updatedSmoothSignalQuality
                    
                    if let callState = self.callState {
                        self.updateCallState(callState)
                    }
                }
            }
        })
        
        self.applicationInForegroundDisposable = (self.sharedContext.applicationBindings.applicationInForeground
        |> filter { $0 }
        |> deliverOnMainQueue).startStrict(next: { [weak self] _ in
            guard let self else {
                return
            }
            if self.callScreen.isPictureInPictureRequested {
                Queue.mainQueue().after(0.5, { [weak self] in
                    guard let self else {
                        return
                    }
                    if self.callScreen.isPictureInPictureRequested && !self.callScreen.restoreFromPictureInPictureIfPossible() {
                        Queue.mainQueue().after(0.2, { [weak self] in
                            guard let self else {
                                return
                            }
                            if self.callScreen.isPictureInPictureRequested && !self.callScreen.restoreFromPictureInPictureIfPossible() {
                                Queue.mainQueue().after(0.3, { [weak self] in
                                    guard let self else {
                                        return
                                    }
                                    if self.callScreen.isPictureInPictureRequested && !self.callScreen.restoreFromPictureInPictureIfPossible() {
                                    }
                                })
                            }
                        })
                    }
                })
            }
        })

        // MARK: Swiftgram
        self.sgSetupThermal()
    }
    
    deinit {
        if let deviceOrientationObserver = self.deviceOrientationObserver {
            NotificationCenter.default.removeObserver(deviceOrientationObserver)
        }
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
        self.peerAvatarDisposable?.dispose()
        self.isMicrophoneMutedDisposable?.dispose()
        self.audioLevelDisposable?.dispose()
        self.audioOutputCheckTimer?.invalidate()
        self.signalQualityTimer?.invalidate()
        self.applicationInForegroundDisposable?.dispose()
        // MARK: Swiftgram
        // The subtitle renderer is a process-wide singleton, so failing to clear
        // it here would leak the last call's subtitles into the next one.
        self.sgTearDownTranslation()
        self.sgTearDownThermal()
    }
    
    func updateAudioOutputs(availableOutputs: [AudioSessionOutput], currentOutput: AudioSessionOutput?) {
        self.availableAudioOutputs = availableOutputs
        self.currentAudioOutput = currentOutput
        
        if var callScreenState = self.callScreenState {
            var canSwitchAudioOutput = false
            if availableOutputs.count > 1 {
                canSwitchAudioOutput = true
            }
            
            let mappedOutput: PrivateCallScreen.State.AudioOutput
            if let currentOutput {
                switch currentOutput {
                case .builtin:
                    mappedOutput = .internalSpeaker
                case .speaker:
                    mappedOutput = .speaker
                case .headphones:
                    mappedOutput = .headphones
                case let .port(port):
                    switch port.type {
                    case .wired:
                        mappedOutput = .headphones
                    default:
                        let portName = port.name.lowercased()
                        if portName.contains("airpods pro") {
                            mappedOutput = .airpodsPro
                        } else if portName.contains("airpods max") {
                            mappedOutput = .airpodsMax
                        } else if portName.contains("airpods") {
                            mappedOutput = .airpods
                        } else {
                            mappedOutput = .bluetooth
                        }
                    }
                }
            } else {
                mappedOutput = .internalSpeaker
            }
            
            if callScreenState.audioOutput != mappedOutput || callScreenState.canSwitchAudioOutput != canSwitchAudioOutput {
                callScreenState.audioOutput = mappedOutput
                callScreenState.canSwitchAudioOutput = canSwitchAudioOutput
                self.callScreenState = callScreenState
                self.update(transition: .animated(duration: 0.3, curve: .spring))
                
                self.setupAudioOutputForVideoIfNeeded()
            }
        }
    }
    
    private func toggleVideo() {
        guard let callState = self.callState else {
            return
        }
        switch callState.state {
        case .active:
            switch callState.videoState {
            case .active(let isScreencast, _), .paused(let isScreencast, _):
                let _ = isScreencast
                self.call.disableVideo()
            default:
                DeviceAccess.authorizeAccess(to: .camera(.videoCall), onlyCheck: true, presentationData: self.presentationData, present: { [weak self] c, a in
                    if let strongSelf = self {
                        strongSelf.present?(c)
                    }
                }, openSettings: { [weak self] in
                    self?.sharedContext.applicationBindings.openSettings()
                }, _: { [weak self] ready in
                    guard let self, ready else {
                        return
                    }
                    let proceed = { [weak self] in
                        guard let self else {
                            return
                        }
                        /*switch callState.videoState {
                        case .inactive:
                            self.isRequestingVideo = true
                            self.updateButtonsMode()
                        default:
                            break
                        }*/
                        self.call.requestVideo()
                    }
                    
                    self.call.makeOutgoingVideoView(completion: { [weak self] outgoingVideoView in
                        guard let self else {
                            return
                        }
                        
                        if let outgoingVideoView = outgoingVideoView {
                            outgoingVideoView.view.backgroundColor = .black
                            outgoingVideoView.view.clipsToBounds = true
                            
                            var updateLayoutImpl: ((ContainerViewLayout, CGFloat) -> Void)?
                            
                            let outgoingVideoNode = CallVideoNode(videoView: outgoingVideoView, displayPlaceholderUntilReady: true, disabledText: nil, assumeReadyAfterTimeout: true, isReadyUpdated: { [weak self] in
                                guard let self, let (layout, navigationBarHeight) = self.validLayout else {
                                    return
                                }
                                updateLayoutImpl?(layout, navigationBarHeight)
                            }, orientationUpdated: { [weak self] in
                                guard let self, let (layout, navigationBarHeight) = self.validLayout else {
                                    return
                                }
                                updateLayoutImpl?(layout, navigationBarHeight)
                            }, isFlippedUpdated: { [weak self] _ in
                                guard let self, let (layout, navigationBarHeight) = self.validLayout else {
                                    return
                                }
                                updateLayoutImpl?(layout, navigationBarHeight)
                            })
                            
                            let controller = VoiceChatCameraPreviewController(sharedContext: self.sharedContext, cameraNode: outgoingVideoNode, shareCamera: { _, _ in
                                proceed()
                            }, switchCamera: { [weak self] in
                                Queue.mainQueue().after(0.1) {
                                    self?.call.switchVideoCamera()
                                }
                            })
                            self.present?(controller)
                            
                            updateLayoutImpl = { [weak controller] layout, navigationBarHeight in
                                controller?.containerLayoutUpdated(layout, transition: .immediate)
                            }
                        }
                    })
                })
            }
        default:
            break
        }
    }
    
    private func resolvedEmojiKey(data: Data) -> [String] {
        if let emojiKey = self.emojiKey, emojiKey.data == data {
            return emojiKey.resolvedKey
        }
        let resolvedKey = stringForEmojiHashOfData(data, 4) ?? []
        self.emojiKey = (data, resolvedKey)
        return resolvedKey
    }
    
    func updateCallState(_ callState: PresentationCallState) {
        self.callState = callState
        
        let mappedLifecycleState: PrivateCallScreen.State.LifecycleState
        switch callState.state {
        case .waiting:
            mappedLifecycleState = .requesting
        case .ringing:
            mappedLifecycleState = .ringing
        case let .requesting(isRinging):
            if isRinging {
                mappedLifecycleState = .ringing
            } else {
                mappedLifecycleState = .requesting
            }
        case .connecting:
            mappedLifecycleState = .connecting
        case let .active(startTime, signalQuality, keyData):
            var signalQuality = signalQuality.flatMap(Int.init)
            self.smoothSignalQualityTarget = Double(signalQuality ?? 4)
            
            if let smoothSignalQuality = self.smoothSignalQuality {
                signalQuality = Int(round(smoothSignalQuality))
            } else {
                signalQuality = 4
            }
            
            self.callStartTimestamp = startTime
            
            let _ = keyData
            mappedLifecycleState = .active(PrivateCallScreen.State.ActiveState(
                startTime: startTime + kCFAbsoluteTimeIntervalSince1970,
                signalInfo: PrivateCallScreen.State.SignalInfo(quality: Double(signalQuality ?? 0) / 4.0),
                emojiKey: self.resolvedEmojiKey(data: keyData)
            ))
        case let .reconnecting(startTime, _, keyData):
            self.smoothSignalQuality = nil
            self.smoothSignalQualityTarget = nil
            
            if self.callStartTimestamp != nil {
                mappedLifecycleState = .active(PrivateCallScreen.State.ActiveState(
                    startTime: startTime + kCFAbsoluteTimeIntervalSince1970,
                    signalInfo: PrivateCallScreen.State.SignalInfo(quality: 0.0),
                    emojiKey: self.resolvedEmojiKey(data: keyData)
                ))
            } else {
                mappedLifecycleState = .connecting
            }
        case .terminating(let reason), .terminated(_, let reason, _):
            let duration: Double
            if let callStartTimestamp = self.callStartTimestamp {
                duration = CFAbsoluteTimeGetCurrent() - callStartTimestamp
            } else {
                duration = 0.0
            }
            
            let mappedReason: PrivateCallScreen.State.TerminatedState.Reason
            if let reason {
                switch reason {
                case let .ended(type):
                    switch type {
                    case .missed:
                        if self.call.isOutgoing {
                            mappedReason = .hangUp
                        } else {
                            mappedReason = .missed
                        }
                    case .busy:
                        mappedReason = .busy
                    case .hungUp, .switchedToConference:
                        if self.callStartTimestamp != nil {
                            mappedReason = .hangUp
                        } else {
                            mappedReason = .declined
                        }
                    }
                case .error:
                    mappedReason = .failed
                }
            } else {
                mappedReason = .hangUp
            }
            
            mappedLifecycleState = .terminated(PrivateCallScreen.State.TerminatedState(duration: duration, reason: mappedReason))
        }
        
        switch callState.state {
        case .terminating, .terminated:
            self.localVideo = nil
            self.remoteVideo = nil
        default:
            switch callState.videoState {
            case .active(let isScreencast, _), .paused(let isScreencast, _):
                if isScreencast {
                    self.localVideo = nil
                } else {
                    if self.localVideo == nil {
                        if let call = self.call as? PresentationCallImpl, let videoStreamSignal = call.video(isIncoming: false) {
                            self.localVideo = AdaptedCallVideoSource(videoStreamSignal: videoStreamSignal)
                        }
                    }
                }
            case .inactive, .notAvailable:
                self.localVideo = nil
            }
            
            switch callState.remoteVideoState {
            case .active, .paused:
                if self.remoteVideo == nil {
                    if let call = self.call as? PresentationCallImpl, let videoStreamSignal = call.video(isIncoming: true) {
                        self.remoteVideo = AdaptedCallVideoSource(videoStreamSignal: videoStreamSignal)
                    }
                }
            case .inactive:
                self.remoteVideo = nil
            }
        }
        
        if var callScreenState = self.callScreenState {
            if callScreenState.remoteVideo == nil && self.remoteVideo != nil {
                if let call = self.call as? PresentationCallImpl, let sharedAudioContext = call.sharedAudioContext, case .builtin = sharedAudioContext.currentAudioOutputValue {
                    call.playRemoteCameraTone()
                }
            }
            
            callScreenState.lifecycleState = mappedLifecycleState
            callScreenState.remoteVideo = self.remoteVideo
            callScreenState.localVideo = self.localVideo
            
            switch callState.remoteBatteryLevel {
            case .low:
                callScreenState.isRemoteBatteryLow = true
            case .normal:
                callScreenState.isRemoteBatteryLow = false
            }
            
            switch callState.remoteAudioState {
            case .muted:
                callScreenState.isRemoteAudioMuted = true
            case .active:
                callScreenState.isRemoteAudioMuted = false
            }

            callScreenState.isConferencePossible = callState.supportsConferenceCalls
            
            if self.callScreenState != callScreenState {
                self.callScreenState = callScreenState
                self.update(transition: .animated(duration: 0.35, curve: .spring))
            }
            
            self.setupAudioOutputForVideoIfNeeded()
            
            // MARK: Swiftgram
            if case .active = callState.state {
                self.sgAutoStartTranslationIfNeeded()
            }
        }
        
        if case let .terminated(_, _, reportRating) = callState.state {
            self.callEnded?(reportRating)
        }
        
        if !self.didInitializeIsReady {
            self.didInitializeIsReady = true
            
            if let localVideo = self.localVideo {
                self.isReady.set(Signal { subscriber in
                    return localVideo.addOnUpdated {
                        subscriber.putNext(true)
                        subscriber.putCompletion()
                    }
                })
            } else {
                self.isReady.set(.single(true))
            }
        }
    }
    
    private func setupAudioOutputForVideoIfNeeded() {
        guard let callScreenState = self.callScreenState, let currentAudioOutput = self.currentAudioOutput else {
            return
        }
        if callScreenState.localVideo != nil || callScreenState.remoteVideo != nil {
            switch currentAudioOutput {
            case .headphones, .speaker:
                break
            case let .port(port) where port.type == .bluetooth || port.type == .wired:
                break
            default:
                self.setCurrentAudioOutput?(.speaker)
            }
            
            if self.audioOutputCheckTimer == nil {
                self.audioOutputCheckTimer = Foundation.Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true, block: { [weak self] _ in
                    guard let self else {
                        return
                    }
                    self.setupAudioOutputForVideoIfNeeded()
                })
            }
        } else {
            if let audioOutputCheckTimer = self.audioOutputCheckTimer {
                self.audioOutputCheckTimer = nil
                audioOutputCheckTimer.invalidate()
            }
        }
    }
    
    func updatePeer(accountPeer: EnginePeer, peer: EnginePeer, hasOther: Bool) {
        self.updatePeer(peer: peer)
    }
    
    private func updatePeer(peer: EnginePeer) {
        guard var callScreenState = self.callScreenState else {
            return
        }
        callScreenState.name = peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
        callScreenState.shortName = peer.compactDisplayTitle
        
        if (self.currentPeer?.smallProfileImage != peer.smallProfileImage) || self.callScreenState?.avatarImage == nil {
            self.peerAvatarDisposable?.dispose()
            
            let size = CGSize(width: 128.0, height: 128.0)
            if let representation = peer.largeProfileImage, let signal = peerAvatarImage(account: self.call.context.account, peerReference: PeerReference(peer), authorOfMessage: nil, representation: representation, displayDimensions: size, synchronousLoad: self.callScreenState?.avatarImage == nil) {
                self.peerAvatarDisposable = (signal
                |> deliverOnMainQueue).startStrict(next: { [weak self] imageVersions in
                    guard let self else {
                        return
                    }
                    let image = imageVersions?.0
                    if let image {
                        callScreenState.avatarImage = image
                        self.callScreenState = callScreenState
                        self.update(transition: .immediate)
                    }
                })
            } else {
                let image = generateImage(size, rotatedContext: { size, context in
                    context.clear(CGRect(origin: CGPoint(), size: size))
                    drawPeerAvatarLetters(context: context, size: size, font: avatarPlaceholderFont(size: 50.0), letters: peer.displayLetters, peerId: peer.id, nameColor: peer.nameColor)
                })!
                callScreenState.avatarImage = image
                self.callScreenState = callScreenState
                self.update(transition: .immediate)
            }
        }
        self.currentPeer = peer
        
        if callScreenState != self.callScreenState {
            self.callScreenState = callScreenState
            self.update(transition: .immediate)
        }
    }

    func animateIn() {
        // MARK: Swiftgram
        self.sgIsOnScreen = true
        self.sgUpdateDimming()
        self.panGestureState = nil
        self.update(transition: .immediate)
        
        if !self.containerView.alpha.isZero {
            var bounds = self.bounds
            bounds.origin = CGPoint()
            self.bounds = bounds
            self.layer.removeAnimation(forKey: "bounds")
            self.statusBar.layer.removeAnimation(forKey: "opacity")
            self.containerView.layer.removeAnimation(forKey: "opacity")
            self.containerView.layer.removeAnimation(forKey: "scale")
            self.statusBar.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.3)
            
            self.containerView.layer.animateScale(from: 1.04, to: 1.0, duration: 0.3)
            self.containerView.layer.allowsGroupOpacity = true
            self.containerView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2, completion: { [weak self] _ in
                guard let self else {
                    return
                }
                self.containerView.layer.allowsGroupOpacity = false
            })
        }
        
        let _ = self.callScreen.restoreFromPictureInPictureIfPossible()
    }
    
    func animateOut(completion: @escaping () -> Void) {
        // MARK: Swiftgram
        self.sgIsOnScreen = false
        self.sgRestoreBrightness()
        self.statusBar.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.3, removeOnCompletion: false)
        if self.containerView.alpha > 0.0 {
            self.containerView.layer.allowsGroupOpacity = true
            self.containerView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.3, removeOnCompletion: false, completion: { [weak self] _ in
                self?.containerView.layer.allowsGroupOpacity = false
            })
            self.containerView.layer.animateScale(from: 1.0, to: 1.04, duration: 0.3, removeOnCompletion: false, completion: { _ in
                completion()
            })
        } else {
            completion()
        }
    }
    
    func animateOutToGroupChat(completion: @escaping () -> Void) -> CallController.AnimateOutToGroupChat {
        self.callScreen.animateOutToGroupChat(completion: completion)
        
        let takeSource = self.callScreen.takeIncomingVideoLayer()
        return CallController.AnimateOutToGroupChat(
            containerView: self.containerView,
            incomingPeerId: (takeSource?.1 ?? true) ? self.call.peerId : self.call.context.account.peerId,
            incomingVideoLayer: takeSource?.0.0,
            incomingVideoPlaceholder: takeSource?.0.1
        )
    }
    
    func expandFromPipIfPossible() {
    }
    
    @objc private func panGesture(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            if !self.bounds.height.isZero && !self.notifyDismissedInteractivelyOnPanGestureApply {
                let translation = recognizer.translation(in: self.view)
                self.panGestureState = PanGestureState(offsetFraction: translation.y / self.bounds.height)
                self.update(transition: .immediate)
            }
        case .cancelled, .ended:
            if !self.bounds.height.isZero {
                let translation = recognizer.translation(in: self.view)
                let panGestureState = PanGestureState(offsetFraction: translation.y / self.bounds.height)
                
                let velocity = recognizer.velocity(in: self.view)
                
                self.panGestureState = nil
                if abs(panGestureState.offsetFraction) > 0.6 || abs(velocity.y) >= 100.0 {
                    self.panGestureState = PanGestureState(offsetFraction: panGestureState.offsetFraction < 0.0 ? -1.0 : 1.0)
                    self.notifyDismissedInteractivelyOnPanGestureApply = true
                    self.willBeDismissedInteractively?()
                    self.callScreen.beginPictureInPictureIfPossible()
                }
                
                self.update(transition: .animated(duration: 0.4, curve: .spring))
            }
        default:
            break
        }
    }
    
    private static func trackedDeviceOrientation(_ orientation: UIDeviceOrientation) -> UIDeviceOrientation? {
        switch orientation {
        case .portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight:
            return orientation
        default:
            return nil
        }
    }
    
    private func update(transition: ContainedViewLayoutTransition) {
        guard let (layout, navigationBarHeight) = self.validLayout else {
            return
        }
        self.containerLayoutUpdated(layout, navigationBarHeight: navigationBarHeight, transition: transition)
    }
    
    func containerLayoutUpdated(_ layout: ContainerViewLayout, navigationBarHeight: CGFloat, transition: ContainedViewLayoutTransition) {
        self.validLayout = (layout, navigationBarHeight)
        
        var containerOffset: CGFloat = 0.0
        if let panGestureState = self.panGestureState {
            containerOffset = panGestureState.offsetFraction * layout.size.height
            self.containerView.layer.cornerRadius = layout.deviceMetrics.screenCornerRadius
        }
        
        transition.updateFrame(view: self.containerView, frame: CGRect(origin: CGPoint(x: 0.0, y: containerOffset), size: layout.size), completion: { [weak self] completed in
            guard let self, completed else {
                return
            }
            if self.panGestureState == nil {
                self.containerView.layer.cornerRadius = 0.0
            }
            if self.notifyDismissedInteractivelyOnPanGestureApply {
                self.notifyDismissedInteractivelyOnPanGestureApply = false
                self.dismissedInteractively?()
            }
        })
        transition.updateFrame(view: self.callScreen, frame: CGRect(origin: CGPoint(), size: layout.size))
        
        if var callScreenState = self.callScreenState {
            if case .terminated = callScreenState.lifecycleState {
                callScreenState.isLocalAudioMuted = false
                callScreenState.isRemoteAudioMuted = false
                callScreenState.isRemoteBatteryLow = false
                callScreenState.localVideo = nil
                callScreenState.remoteVideo = nil
                // MARK: Swiftgram
                // Stop at termination rather than waiting for deinit: the node
                // can outlive the call while the end-of-call UI is shown, and
                // until then the microphone sink would still be streaming.
                if self.sgTranslationSession != nil {
                    self.sgTearDownTranslation()
                    callScreenState.translationSubtitles = []
                    callScreenState.translationEnabled = callScreenState.translationEnabled.flatMap { _ in false }
                }
                callScreenState.sgThermalBadge = nil
                self.sgRestoreBrightness()
            }
            // Against the device body, which `deviceOrientation` is measured from too (iPhone Duo's inner screen is a
            // quarter turn from it).
            let interfaceOrientation = callInterfaceOrientationInDeviceFrame(layout.metrics.orientation ?? .portrait, screenPortrait: layout.deviceMetrics.screenPortraitDeviceOrientation(size: layout.size))
            var callScreenInsets = layout.insets(options: [.statusBar])
            if layout.safeInsets.left != layout.safeInsets.right {
                // iPhone Duo: the side strip is a safe inset, which `insets(options:)` leaves out. The screen keeps its
                // content and top-right button clear of it; equal side insets keep the old insets.
                callScreenInsets.left = max(callScreenInsets.left, layout.safeInsets.left)
                callScreenInsets.right = max(callScreenInsets.right, layout.safeInsets.right)
            }
            // iPhone Duo's inner screen half open, with the fold running across the screen (its portrait): the
            // call splits at the fold. A fold running top to bottom keeps the whole-screen layout.
            var fold: CGRect?
            if let division = layout.division, division.width >= layout.size.width - 1.0, division.height < layout.size.height * 0.5 {
                fold = division
            }
            self.callScreen.sideColumnBackButtonFrame = layout.sideColumnNavigationButtonFrame
            self.callScreen.update(
                size: layout.size,
                insets: callScreenInsets,
                interfaceOrientation: interfaceOrientation,
                deviceOrientation: self.deviceOrientation ?? deviceOrientationMatching(interfaceOrientation),
                screenCornerRadius: layout.deviceMetrics.screenCornerRadius,
                fold: fold,
                state: callScreenState,
                transition: ComponentTransition(transition)
            )
        }
    }
}

private func copyI420BufferToNV12Buffer(buffer: OngoingGroupCallContext.VideoFrameData.I420Buffer, pixelBuffer: CVPixelBuffer) -> Bool {
    guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange else {
        return false
    }
    guard CVPixelBufferGetWidthOfPlane(pixelBuffer, 0) == buffer.width else {
        return false
    }
    guard CVPixelBufferGetHeightOfPlane(pixelBuffer, 0) == buffer.height else {
        return false
    }

    let cvRet = CVPixelBufferLockBaseAddress(pixelBuffer, [])
    if cvRet != kCVReturnSuccess {
        return false
    }
    defer {
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
    }

    guard let dstY = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else {
        return false
    }
    let dstStrideY = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)

    guard let dstUV = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1) else {
        return false
    }
    let dstStrideUV = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)

    buffer.y.withUnsafeBytes { srcYBuffer in
        guard let srcY = srcYBuffer.baseAddress else {
            return
        }
        buffer.u.withUnsafeBytes { srcUBuffer in
            guard let srcU = srcUBuffer.baseAddress else {
                return
            }
            buffer.v.withUnsafeBytes { srcVBuffer in
                guard let srcV = srcVBuffer.baseAddress else {
                    return
                }
                libyuv_I420ToNV12(
                    srcY.assumingMemoryBound(to: UInt8.self),
                    Int32(buffer.strideY),
                    srcU.assumingMemoryBound(to: UInt8.self),
                    Int32(buffer.strideU),
                    srcV.assumingMemoryBound(to: UInt8.self),
                    Int32(buffer.strideV),
                    dstY.assumingMemoryBound(to: UInt8.self),
                    Int32(dstStrideY),
                    dstUV.assumingMemoryBound(to: UInt8.self),
                    Int32(dstStrideUV),
                    Int32(buffer.width),
                    Int32(buffer.height)
                )
            }
        }
    }

    return true
}

final class AdaptedCallVideoSource: VideoSource {
    final class I420DataBuffer: Output.DataBuffer {
        private let buffer: OngoingGroupCallContext.VideoFrameData.I420Buffer
        
        override var pixelBuffer: CVPixelBuffer? {
            let ioSurfaceProperties = NSMutableDictionary()
            let options = NSMutableDictionary()
            options.setObject(ioSurfaceProperties, forKey: kCVPixelBufferIOSurfacePropertiesKey as NSString)
            
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferCreate(
                kCFAllocatorDefault,
                self.buffer.width,
                self.buffer.height,
                kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                options,
                &pixelBuffer
            )
            if let pixelBuffer, copyI420BufferToNV12Buffer(buffer: buffer, pixelBuffer: pixelBuffer) {
                return pixelBuffer
            } else {
                return nil
            }
        }
        
        init(buffer: OngoingGroupCallContext.VideoFrameData.I420Buffer) {
            self.buffer = buffer
            
            super.init()
        }
    }
    
    final class PixelBufferPool {
        let width: Int
        let height: Int
        let pool: CVPixelBufferPool
        
        init?(width: Int, height: Int) {
            self.width = width
            self.height = height
            
            let bufferOptions: [String: Any] = [
                kCVPixelBufferPoolMinimumBufferCountKey as String: 4 as NSNumber
            ]
            let pixelBufferOptions: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange as NSNumber,
                kCVPixelBufferWidthKey as String: width as NSNumber,
                kCVPixelBufferHeightKey as String: height as NSNumber,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as NSDictionary
            ]
            
            var pool: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, bufferOptions as CFDictionary, pixelBufferOptions as CFDictionary, &pool)
            guard let pool else {
                return nil
            }
            self.pool = pool
        }
    }
    
    final class PixelBufferPoolState {
        var pool: PixelBufferPool?
    }
    
    private static let queue = Queue(name: "AdaptedCallVideoSource")
    private var onUpdatedListeners = Bag<() -> Void>()
    private(set) var currentOutput: Output?
    
    private var textureCache: CVMetalTextureCache?
    private var pixelBufferPoolState: QueueLocalObject<PixelBufferPoolState>
    
    private var videoFrameDisposable: Disposable?
    
    init(videoStreamSignal: Signal<OngoingGroupCallContext.VideoFrameData, NoError>) {
        let pixelBufferPoolState = QueueLocalObject(queue: AdaptedCallVideoSource.queue, generate: {
            return PixelBufferPoolState()
        })
        self.pixelBufferPoolState = pixelBufferPoolState
        
        CVMetalTextureCacheCreate(nil, nil, MetalEngine.shared.device, nil, &self.textureCache)
        
        self.videoFrameDisposable = (videoStreamSignal
        |> deliverOnMainQueue).start(next: { [weak self] videoFrameData in
            guard let self, let textureCache = self.textureCache else {
                return
            }
            
            let rotationAngle: Float
            switch videoFrameData.deviceRelativeOrientation ?? videoFrameData.orientation {
            case .rotation0:
                rotationAngle = 0.0
            case .rotation90:
                rotationAngle = Float.pi * 0.5
            case .rotation180:
                rotationAngle = Float.pi
            case .rotation270:
                rotationAngle = Float.pi * 3.0 / 2.0
            }
            
            let followsDeviceOrientation = videoFrameData.deviceRelativeOrientation != nil
            
            var mirrorDirection: Output.MirrorDirection = []
            
            var sourceId: Int = 0
            if videoFrameData.mirrorHorizontally || videoFrameData.mirrorVertically {
                sourceId = 1
            }
            
            if let deviceRelativeOrientation = videoFrameData.deviceRelativeOrientation, deviceRelativeOrientation != videoFrameData.orientation {
                let shouldMirror = videoFrameData.mirrorHorizontally || videoFrameData.mirrorVertically
                
                var mirrorHorizontally = false
                var mirrorVertically = false
                
                if shouldMirror {
                    switch deviceRelativeOrientation {
                    case .rotation0:
                        mirrorHorizontally = true
                    case .rotation90:
                        mirrorVertically = true
                    case .rotation180:
                        mirrorHorizontally = true
                    case .rotation270:
                        mirrorVertically = true
                    }
                }
                
                if mirrorHorizontally {
                    mirrorDirection.insert(.horizontal)
                }
                if mirrorVertically {
                    mirrorDirection.insert(.vertical)
                }
            } else {
                if videoFrameData.mirrorHorizontally {
                    mirrorDirection.insert(.horizontal)
                }
                if videoFrameData.mirrorVertically {
                    mirrorDirection.insert(.vertical)
                }
            }
            
            AdaptedCallVideoSource.queue.async { [weak self] in
                let output: Output
                switch videoFrameData.buffer {
                case let .native(nativeBuffer):
                    let width = CVPixelBufferGetWidth(nativeBuffer.pixelBuffer)
                    let height = CVPixelBufferGetHeight(nativeBuffer.pixelBuffer)
                    
                    var cvMetalTextureY: CVMetalTexture?
                    var status = CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, nativeBuffer.pixelBuffer, nil, .r8Unorm, width, height, 0, &cvMetalTextureY)
                    guard status == kCVReturnSuccess, let yTexture = CVMetalTextureGetTexture(cvMetalTextureY!) else {
                        return
                    }
                    var cvMetalTextureUV: CVMetalTexture?
                    status = CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, nativeBuffer.pixelBuffer, nil, .rg8Unorm, width / 2, height / 2, 1, &cvMetalTextureUV)
                    guard status == kCVReturnSuccess, let uvTexture = CVMetalTextureGetTexture(cvMetalTextureUV!) else {
                        return
                    }
                    
                    output = Output(
                        resolution: CGSize(width: CGFloat(yTexture.width), height: CGFloat(yTexture.height)),
                        textureLayout: .biPlanar(Output.BiPlanarTextureLayout(
                            y: yTexture,
                            uv: uvTexture
                        )),
                        dataBuffer: Output.NativeDataBuffer(pixelBuffer: nativeBuffer.pixelBuffer),
                        rotationAngle: rotationAngle,
                        followsDeviceOrientation: followsDeviceOrientation,
                        mirrorDirection: mirrorDirection,
                        sourceId: sourceId
                    )
                case let .i420(i420Buffer):
                    guard let pixelBufferPoolState = pixelBufferPoolState.unsafeGet() else {
                        return
                    }
                    
                    let width = i420Buffer.width
                    let height = i420Buffer.height
                    
                    let pool: PixelBufferPool?
                    if let current = pixelBufferPoolState.pool, current.width == width, current.height == height {
                        pool = current
                    } else {
                        pool = PixelBufferPool(width: width, height: height)
                        pixelBufferPoolState.pool = pool
                    }
                    guard let pool else {
                        return
                    }
                    
                    let auxAttributes: [String: Any] = [kCVPixelBufferPoolAllocationThresholdKey as String: 5 as NSNumber]
                    var pixelBuffer: CVPixelBuffer?
                    let result = CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(kCFAllocatorDefault, pool.pool, auxAttributes as CFDictionary, &pixelBuffer)
                    if result == kCVReturnWouldExceedAllocationThreshold {
                        print("kCVReturnWouldExceedAllocationThreshold, dropping frame")
                        return
                    }
                    guard let pixelBuffer else {
                        return
                    }
                    
                    if !copyI420BufferToNV12Buffer(buffer: i420Buffer, pixelBuffer: pixelBuffer) {
                        return
                    }
                    
                    var cvMetalTextureY: CVMetalTexture?
                    var status = CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, nil, .r8Unorm, width, height, 0, &cvMetalTextureY)
                    guard status == kCVReturnSuccess, let yTexture = CVMetalTextureGetTexture(cvMetalTextureY!) else {
                        return
                    }
                    var cvMetalTextureUV: CVMetalTexture?
                    status = CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, nil, .rg8Unorm, width / 2, height / 2, 1, &cvMetalTextureUV)
                    guard status == kCVReturnSuccess, let uvTexture = CVMetalTextureGetTexture(cvMetalTextureUV!) else {
                        return
                    }
                    
                    output = Output(
                        resolution: CGSize(width: CGFloat(yTexture.width), height: CGFloat(yTexture.height)),
                        textureLayout: .biPlanar(Output.BiPlanarTextureLayout(
                            y: yTexture,
                            uv: uvTexture
                        )),
                        dataBuffer: Output.NativeDataBuffer(pixelBuffer: pixelBuffer),
                        rotationAngle: rotationAngle,
                        followsDeviceOrientation: followsDeviceOrientation,
                        mirrorDirection: mirrorDirection,
                        sourceId: sourceId
                    )
                default:
                    return
                }
                
                DispatchQueue.main.async {
                    guard let self else {
                        return
                    }
                    self.currentOutput = output
                    for onUpdated in self.onUpdatedListeners.copyItems() {
                        onUpdated()
                    }
                }
            }
        })
    }
    
    func addOnUpdated(_ f: @escaping () -> Void) -> Disposable {
        let index = self.onUpdatedListeners.add(f)
        
        return ActionDisposable { [weak self] in
            DispatchQueue.main.async {
                guard let self else {
                    return
                }
                self.onUpdatedListeners.remove(index)
            }
        }
    }
    
    deinit {
        self.videoFrameDisposable?.dispose()
    }
}

// MARK: Swiftgram
extension CallControllerNodeV2 {
    private var sgAccountId: Int64 {
        return self.call.context.account.peerId.id._internalGetInt64Value()
    }
    
    private var sgPeerId: Int64 {
        return self.call.peerId.id._internalGetInt64Value()
    }
    
    /// Turn live translation on or off and remember the choice for this contact.
    ///
    /// With no target language set yet, turning it *on* opens the menu instead:
    /// there is nothing to translate into, and silently doing nothing would look
    /// like the button is broken.
    func sgSetTranslationEnabled(_ enabled: Bool) {
        if enabled, SGSimpleSettings.shared.resolvedCallTranslationTargetLanguage(accountId: self.sgAccountId, peerId: self.sgPeerId) == nil {
            self.sgPresentTranslationMenu()
            return
        }
        self.sgApplyTranslationEnabled(enabled)
    }

    private func sgApplyTranslationEnabled(_ enabled: Bool) {
        SGSimpleSettings.shared.setCallTranslationEnabled(enabled, accountId: self.sgAccountId, peerId: self.sgPeerId)
        self.sgTranslationIsEnabled = enabled
        
        if enabled {
            self.sgStartTranslation()
        } else {
            self.sgStopTranslation()
        }
        
        if var callScreenState = self.callScreenState, callScreenState.translationEnabled != nil {
            callScreenState.translationEnabled = enabled
            if !enabled {
                callScreenState.translationSubtitles = []
            }
            self.callScreenState = callScreenState
            self.update(transition: .animated(duration: 0.3, curve: .spring))
        }
    }
    
    /// Honour the saved per-contact toggle once the call is actually up.
    ///
    /// The button is drawn from that setting from the first frame, but until
    /// this existed nothing ever *started* the session for it: the button said
    /// ON, no socket was opened and no microphone sink was installed, and the
    /// only way to get going was to tap it off and on again. Starting is
    /// deferred to the first active state so that ringing and connecting are
    /// not transcribed, and so the audio device is certainly running.
    private func sgAutoStartTranslationIfNeeded() {
        if self.sgDidAutoStartTranslation {
            return
        }
        self.sgDidAutoStartTranslation = true
        
        guard var callScreenState = self.callScreenState, callScreenState.translationEnabled == true, !self.sgTranslationIsEnabled else {
            return
        }
        if SGSimpleSettings.shared.resolvedCallTranslationTargetLanguage(accountId: self.sgAccountId, peerId: self.sgPeerId) == nil {
            // Saved as on, but there is nothing to translate into any more.
            // Show it off rather than a lit button that does nothing.
            callScreenState.translationEnabled = false
            self.callScreenState = callScreenState
            self.update(transition: .immediate)
            return
        }
        self.sgTranslationIsEnabled = true
        self.sgStartTranslation()
    }
    
    private func sgStartTranslation() {
        guard let targetLanguage = SGSimpleSettings.shared.resolvedCallTranslationTargetLanguage(accountId: self.sgAccountId, peerId: self.sgPeerId) else {
            return
        }
        
        let session: SGCallTranslationSession
        if let existing = self.sgTranslationSession {
            session = existing
        } else {
            session = SGCallTranslationSession(account: self.call.context.account, peerId: self.call.peerId)
            session.onSubtitlesChanged = { [weak self] lines in
                // The renderer is what the remote party actually sees. The
                // screen state keeps a copy but nothing on this screen draws
                // it, and with partial results this fires several times a
                // second — so no layout pass is forced for it.
                OngoingCallContext.setTranslationSubtitles(lines)
                guard let self, var callScreenState = self.callScreenState else {
                    return
                }
                callScreenState.translationSubtitles = lines
                self.callScreenState = callScreenState
            }
            session.onError = { message in
                Logger.shared.log("SGCallTranslation", "error: \(message)")
            }
            session.onTransientError = { message in
                Logger.shared.log("SGCallTranslation", message)
            }
            self.sgTranslationSession = session
        }
        
        // The user's own reading language, used when the speaker turns out to
        // be speaking the target language already — see the session's
        // resolveTranslationTarget.
        let userLanguage = self.sharedContext.currentPresentationData.with({ $0 }).strings.baseLanguageCode
        session.setEnabled(true, targetLanguage: targetLanguage, userLanguage: userLanguage)
        
        // Feed the session from the call's own microphone stream. A separate
        // AVAudioSession cannot be opened alongside an active call — WebRTC owns
        // the input route — so this taps the audio device the call already has.
        if let call = self.call as? PresentationCallImpl, let audioDevice = call.sharedAudioContext?.audioDevice {
            audioDevice.setMicrophoneDataSink { [weak session] samples, sampleCount, channels, sampleRate in
                session?.appendAudio(samples: samples, sampleCount: sampleCount, channels: channels, sampleRate: sampleRate)
            }
        }
    }
    
    /// Detach from the call and clear global subtitle state. Safe to call twice.
    func sgTearDownTranslation() {
        if let call = self.call as? PresentationCallImpl, let audioDevice = call.sharedAudioContext?.audioDevice {
            audioDevice.setMicrophoneDataSink(nil)
        }
        self.sgTranslationSession?.setEnabled(false, targetLanguage: nil, userLanguage: nil)
        self.sgTranslationSession = nil
        self.sgTranslationIsEnabled = false
        OngoingCallContext.setTranslationSubtitles([])
    }
    
    private func sgStopTranslation() {
        if let call = self.call as? PresentationCallImpl, let audioDevice = call.sharedAudioContext?.audioDevice {
            audioDevice.setMicrophoneDataSink(nil)
        }
        self.sgTranslationSession?.setEnabled(false, targetLanguage: nil, userLanguage: nil)
        OngoingCallContext.setTranslationSubtitles([])
    }
    
    /// Long-pressing the translate button opens this.
    ///
    /// An action sheet rather than a context menu: the call screen's buttons are
    /// private to the CallScreen module, so a context menu would need an anchor
    /// view plumbed out of it, while an action sheet needs no anchor and is
    /// already the pattern used for the audio-route picker on this same screen.
    func sgPresentTranslationMenu() {
        let presentationData = self.sharedContext.currentPresentationData.with { $0 }
        let strings = presentationData.strings
        
        var items: [ActionSheetItem] = []
        
        let currentTarget = SGSimpleSettings.shared.resolvedCallTranslationTargetLanguage(accountId: self.sgAccountId, peerId: self.sgPeerId)
        
        items.append(ActionSheetTextItem(title: "Translate your speech into the language shown, and burn it into the video the other person sees."))
        
        if self.sgTranslationIsEnabled || currentTarget != nil {
            items.append(ActionSheetButtonItem(title: self.sgTranslationIsEnabled ? "Turn Translation Off" : "Turn Translation On", action: { [weak self] in
                self?.sgDismissActionSheet()
                guard let self else {
                    return
                }
                // Applies directly rather than going through the redirect, which
                // would reopen this same menu.
                self.sgApplyTranslationEnabled(!self.sgTranslationIsEnabled)
            }))
        }
        
        for language in SGCallTranslationSession.offeredLanguages(preferred: currentTarget) {
            let isSelected = SGCallTranslationSession.languagesMatch(currentTarget, language.code)
            items.append(ActionSheetButtonItem(title: isSelected ? "\(language.title) ✓" : language.title, action: { [weak self] in
                self?.sgDismissActionSheet()
                guard let self else {
                    return
                }
                SGSimpleSettings.shared.setCallTranslationTargetLanguage(language.code, accountId: self.sgAccountId, peerId: self.sgPeerId)
                if self.sgTranslationIsEnabled {
                    // Restart so the new target applies to the next utterance.
                    self.sgTranslationSession?.setEnabled(false, targetLanguage: nil, userLanguage: nil)
                    self.sgStartTranslation()
                } else {
                    // Picking a language is the intent to use it — otherwise the
                    // user picks a language, nothing happens, and they have to
                    // find the toggle separately.
                    self.sgApplyTranslationEnabled(true)
                }
            }))
        }
        
        let actionSheet = ActionSheetController(presentationData: presentationData.withUpdated(theme: defaultDarkPresentationTheme))
        self.sgActionSheet = actionSheet
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.Common_Cancel, color: .accent, font: .bold, action: { [weak self] in
                    self?.sgDismissActionSheet()
                })
            ])
        ])
        self.present?(actionSheet)
    }
    
    private func sgDismissActionSheet() {
        self.sgActionSheet?.dismissAnimated()
        self.sgActionSheet = nil
    }
}

// MARK: Swiftgram - cooler video calls
extension CallControllerNodeV2 {
    /// Follow the call's thermal readings: the status pill, the throttle
    /// indicator, and screen dimming. The limits themselves are owned by
    /// PresentationCallImpl, so they keep working while this screen is closed.
    fileprivate func sgSetupThermal() {
        self.sgThermalDisposable = (SGCallThermalMonitor.shared.readings
        |> deliverOnMainQueue).startStrict(next: { [weak self] reading in
            self?.sgApplyThermalReading(reading)
        })

        let center = NotificationCenter.default
        self.sgAppObservers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
                self?.sgRestoreBrightness()
            }),
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
                self?.sgUpdateDimming()
            })
        ]
    }

    fileprivate func sgTearDownThermal() {
        self.sgThermalDisposable?.dispose()
        self.sgThermalDisposable = nil
        for observer in self.sgAppObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        self.sgAppObservers = []
        self.sgRestoreBrightness()
    }

    private func sgApplyThermalReading(_ reading: SGThermalReading?) {
        self.sgThermalReading = reading

        if var callScreenState = self.callScreenState {
            if case .terminated = callScreenState.lifecycleState {
            } else {
                let badge = reading.flatMap(CallControllerNodeV2.sgMakeThermalBadge)
                let reduceVideoEffects = SGSimpleSettings.shared.callReduceVideoEffects
                if callScreenState.sgThermalBadge != badge || callScreenState.sgReduceVideoEffects != reduceVideoEffects {
                    callScreenState.sgThermalBadge = badge
                    callScreenState.sgReduceVideoEffects = reduceVideoEffects
                    self.callScreenState = callScreenState
                    self.update(transition: .animated(duration: 0.3, curve: .easeInOut))
                }
            }
        }

        self.sgUpdateDimming()
    }

    private static func sgMakeThermalBadge(_ reading: SGThermalReading) -> PrivateCallScreen.State.ThermalBadge? {
        let level: PrivateCallScreen.State.ThermalBadge.Level
        let levelTitle: String
        switch reading.level {
        case .nominal:
            level = .nominal
            levelTitle = "Nominal"
        case .fair:
            level = .fair
            levelTitle = "Fair"
        case .serious:
            level = .serious
            levelTitle = "Serious"
        case .critical:
            level = .critical
            levelTitle = "Critical"
        }

        var statusText: String?
        if SGSimpleSettings.shared.callShowThermalStatus {
            var parts: [String] = [levelTitle]
            if let celsius = reading.celsius {
                parts.append(String(format: "%.1f°C", celsius))
            }
            if let batteryLevel = reading.batteryLevel {
                parts.append("\(Int((batteryLevel * 100.0).rounded()))%" + (reading.isCharging ? " ⚡" : ""))
            } else if reading.isCharging {
                parts.append("⚡")
            }
            statusText = parts.joined(separator: " · ")
        }

        // Shown even with the status line off: it explains why the video
        // quality just dropped.
        let throttleText = reading.throttle.flatMap { "❄ Throttled " + $0.limits.shortText() }

        if statusText == nil && throttleText == nil {
            return nil
        }
        return PrivateCallScreen.State.ThermalBadge(level: level, statusText: statusText, throttleText: throttleText)
    }

    /// Whether the screen should be dimmed right now.
    private func sgShouldDim() -> Bool {
        guard self.sgIsOnScreen, UIApplication.shared.applicationState == .active, let callScreenState = self.callScreenState else {
            return false
        }
        if case .terminated = callScreenState.lifecycleState {
            return false
        }
        // Dimming is for video calls; an audio call's screen is usually off
        // against the ear anyway.
        if callScreenState.localVideo == nil && callScreenState.remoteVideo == nil {
            return false
        }
        switch SGSimpleSettings.shared.callDimScreenEnum {
        case .off:
            return false
        case .always:
            return true
        case .whenHot:
            guard let reading = self.sgThermalReading else {
                return false
            }
            return reading.level >= .serious
        }
    }

    fileprivate func sgUpdateDimming() {
        if self.sgShouldDim() {
            if self.sgSavedBrightness == nil {
                let current = UIScreen.main.brightness
                self.sgSavedBrightness = current
                let dimmed = max(0.15, current * 0.5)
                if dimmed < current {
                    UIScreen.main.brightness = dimmed
                }
                SGLogger.shared.log("SGThermal", String(format: "screen dimmed %.2f -> %.2f", current, min(dimmed, current)))
            }
        } else {
            self.sgRestoreBrightness()
        }
    }

    fileprivate func sgRestoreBrightness() {
        guard let saved = self.sgSavedBrightness else {
            return
        }
        self.sgSavedBrightness = nil
        UIScreen.main.brightness = saved
        SGLogger.shared.log("SGThermal", String(format: "screen brightness restored to %.2f", saved))
    }
}
