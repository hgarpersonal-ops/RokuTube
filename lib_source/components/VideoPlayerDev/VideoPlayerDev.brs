'import "pkg:/components/ContentNode/ProfileContentAuthTokenUtils.types.bs"
'import "pkg:/components/Dialog/DialogUtils.bs"
'import "pkg:/components/JobSystem/Jobs.bs"
'import "pkg:/components/JobSystem/JobSystem.bs"
'import "pkg:/components/Services/Innertube/Constants.bs"
'import "pkg:/components/VideoPlayer/Lounge.bs"
'import "pkg:/components/VideoPlayerDev/ErrorDialogController.bs"
'import "pkg:/components/VideoPlayerDev/PlaybackTelemetry.bs"
'import "pkg:/components/VideoPlayerDev/PlayerCoordinatorLogic.bs"
'import "pkg:/components/VideoPlayerDev/SponsorBlockController.bs"
'import "pkg:/components/VideoPlayerDev/TransportController.bs"
'import "pkg:/components/VideoPlayerDev/VideoNode.bs"
'import "pkg:/components/VideoQueue/VideoQueueUtils.bs"
'import "pkg:/source/utils/Locale.bs"
'import "pkg:/source/utils/Logging.bs"
'import "pkg:/source/utils/RemoteKeys.bs"
'import "pkg:/source/utils/StringUtils.bs"
'import "pkg:/source/utils/Types.bs"
' Coordinator for the custom video player. extends Video, enableUI=false.
'
' Owns the focused Video node + key router, the Chrome-group fade, PiP resize, and lifecycle plumbing. All
' transport decisions live in m.transport (TransportController — a plain .bs module, not a node). Per device
' signal: route -> apply the module's outputs to m.top -> push its scalar outputs onto the renderer components'
' fields. Renderers self-derive visibility from transportMode (commit sets mode=idle and the bif vanishes by
' its own rule — no hide call needed).
' ChromeMode (the Chrome group fade state, owned here as one unit) lives in PlayerCoordinatorLogic.bs —
' the Back ladder decides over it.
' Int values the coordinator pushes onto LoadBufferSpinner.mode. Kept local to avoid importing the component's
' .bs (which would collide on Init).


' Init() lives in the tiny VideoPlayerDevInit.bs because the @oninit/AutoBind injection requires Init in exactly
' one component scope; this file is shared with the test mock (tests/VideoPlayerDevMock).
function Initialize()
    m.top.notificationInterval = 1
    m.top.seekMode = "accurate"
    m.transport = TransportController_Controller()
    m.playbackTelemetry = PlaybackTelemetry_Recorder({
        playerTimer: CreateObject("roTimespan")
        transport: m.transport
        top: m.top
    })
    m.videoContentJob = invalid
    m.sponsorBlockSegmentsJob = invalid
    m.markVideoWatchedJob = invalid
    m.watchTimeMarker = -1
    m.reportWatchTime = false
    m.onCloseCalled = false
    
    m.loadingSetSeekMs = -1
    m.errorDialogNode = invalid
    m.ignoreNextFinished = false 
    m.videoPlayedSuccessfully = false 
    m.chromeMode = 0
    m.liveBadgeHoldActive = false 
    m.firstFrameSeen = false
    m.showFullScreenHint = false
    m.focusTarget = 0
    m.focusedButton = 0
    m.armedTimerId = 0 
    m.lastCommitSeq = 0
    m.lastFinishSeq = 0
    m.activeSettingsMenu = invalid
    m.isSettingsSubmenu = false
    
    m.repauseAfterSeek = false
    
    m.liveAstSeconds = -1
    m.liveFallbackEdgeMs = -1
    m.liveFallbackAtSeconds = 0
    m.nowDateTime = CreateObject("roDateTime")
    
    m.chrome = m.top.findNode("Chrome")
    m.titleLabel = m.top.findNode("titleLabel")
    m.secondaryTitleLabel = m.top.findNode("secondaryTitleLabel")
    m.clock = m.top.findNode("clock")
    m.bifDisplay = m.top.findNode("bifDisplay")
    m.trickPlayBar = m.top.findNode("trickPlayBar")
    m.spinner = m.top.findNode("spinner")
    m.largePause = m.top.findNode("largePause")
    m.buttonRow = m.top.findNode("buttonRow")
    m.fullScreenHint = m.top.findNode("fullScreenHint")
    m.autoHide = m.top.findNode("autoHide")
    m.transportTimer = m.top.findNode("transportTimer")
    m.liveBadgeHold = m.top.findNode("liveBadgeHold")
    m.liveEdgeClock = m.top.findNode("liveEdgeClock")
    m.fullScreenHintTimer = m.top.findNode("fullScreenHintTimer")
    m.chromeFadeIn = m.top.findNode("chromeFadeIn")
    m.chromeFadeOut = m.top.findNode("chromeFadeOut")
    m.minimize = m.top.findNode("minimize")
    m.autoHide.ObserveField("fire", FuncName(OnAutoHideFire))
    m.transportTimer.ObserveField("fire", FuncName(OnTransportTimerFire))
    m.liveBadgeHold.ObserveField("fire", FuncName(OnLiveBadgeHoldFire))
    m.liveEdgeClock.ObserveField("fire", FuncName(OnLiveEdgeClockFire))
    m.fullScreenHintTimer.ObserveField("fire", FuncName(OnFullScreenHintTimer))
    m.chromeFadeIn.ObserveField("state", FuncName(OnChromeFadeInState))
    m.chromeFadeOut.ObserveField("state", FuncName(OnChromeFadeOutState))
    
    if m.top.hasField("asyncStopSemantics")
        m.top.asyncStopSemantics = true
    end if
    
    if m.top.hasField("enableLiveAvailabilityWindow")
        m.top.enableLiveAvailabilityWindow = true
    end if
    httpAgent = m.top.getHttpAgent()
    httpAgent.AddHeader("User-Agent", "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:150.0) Gecko/20100101 Firefox/150.0")
end function

' Called by AutoBind once the bound interface fields (container, jobQueue, services, ...) resolve.
function OnNodeReady()
    
    m.sponsorblock = SponsorBlockController_Controller({
        jobQueue: m.jobQueue
        preferences: m.top.preferences
        notifications: m.top.notifications
        top: m.top
    })
    m.preferences = m.top.preferences
    m.appController = m.top.appController
    
    m.top.enableUI = false
    minRect = m.top.minRect
    if m.container.fullscreen
        rect = m.top.maxRect
    else
        rect = minRect
    end if
    m.top.width = rect.width
    m.top.height = rect.height
    m.top.translation = [
        rect.x
        rect.y
    ]
    
    hintLabel = m.top.findNode("fullScreenHintLabel")
    m.fullScreenHint.width = minRect.width
    hintLabel.width = minRect.width
    m.fullScreenHint.translation = [
        0
        minRect.height - m.fullScreenHint.height
    ]
    
    m.container.observeFieldScoped("fullscreen", FuncName(OnFullScreenChange))
    m.top.ObserveField("state", FuncName(OnVideoState))
    m.top.ObserveField("position", FuncName(OnPosition))
    m.top.ObserveField("duration", FuncName(OnDuration))
    m.top.ObserveField("close", FuncName(OnClose))
    
    m.top.ObserveField("thumbnailTiles", FuncName(OnThumbnailTiles))
    
    m.top.ObserveField("control", FuncName(OnControlChange))
    m.top.ObserveField("setSeek", FuncName(OnSetSeek))
    m.top.ObserveField("bufferingStatus", FuncName(OnBufferingStatus))
    m.top.ObserveField("playStartInfo", FuncName(OnPlayStartInfo))
    m.top.ObserveField("streamingSegment", FuncName(OnStreamingSegment))
    
    m.showFullScreenHint = not m.container.fullscreen
    RefreshFullScreenHint()
    
    if m.container.fullscreen
        m.spinner.mode = 1
    end if
end function

'===============================================================================
' Drain the transport module after every interaction: apply its video intent (-> m.top.control / m.top.seek)
' and timer command (-> the single transportTimer), then push its scalar outputs onto the renderers.
'===============================================================================
function ApplyTransport() as void
    
    autoplayAfterSeek = (m.transport.transportMode = 0) or m.transport.seekSettling
    if m.top.autoplayAfterSeek <> autoplayAfterSeek
        m.top.autoplayAfterSeek = autoplayAfterSeek
    end if
    intent = m.transport.TakeVideoIntent()
    if intent <> invalid
        if intent.control = 1
            m.repauseAfterSeek = false
            m.top.control = "pause"
        else if intent.control = 2
            m.repauseAfterSeek = false
            m.top.control = "resume"
        end if
        if intent.hasSeek
            
            if intent.control = 0 and m.top.state = "paused"
                m.repauseAfterSeek = true
            end if
            ApplySeek(intent.seekMs)
        end if
    end if
    tc = m.transport.TakeTimerCmd()
    if tc <> invalid
        if tc.action = 1
            
            m.armedTimerId = tc.id
            m.transportTimer.control = "stop"
            if tc.delayMs >= 0
                m.transportTimer.duration = tc.delayMs / 1000.0
            end if
            m.transportTimer.repeat = tc.repeat
            m.transportTimer.control = "start"
        else if tc.action = 2
            m.transportTimer.control = "stop"
            m.armedTimerId = 0
        end if
    end if
    
    mode = m.transport.transportMode
    
    if mode <> 0
        CancelLiveBadgeHold()
    end if
    chromeVisible = (m.chromeMode = 2 or m.chromeMode = 1)
    if mode <> 0 or chromeVisible
        PushTransportToRenderers()
    end if
    
    if mode <> 0 or m.transport.commitSeq <> m.lastCommitSeq
        
    end if
    
    if m.transport.commitSeq <> m.lastCommitSeq
        m.lastCommitSeq = m.transport.commitSeq
        if m.spinner.mode = 2
            m.spinner.mode = 0
        end if
        HideChrome()
    end if
    
    if m.transport.finishSeq <> m.lastFinishSeq
        m.lastFinishSeq = m.transport.finishSeq
        LogInfo2("[VideoPlayerDev.bs:274]", "commit at end of content -> finish")
        OnPlaybackFinished()
    end if
end function

' Push the module's scalar outputs onto the renderer components. Split by mode so an idle VOD bar (which reads
' positionMs and ignores the cursor) doesn't get a cursorMs change that fires a Repaint painting nothing new.
' Cursor + live offset/edge go only when a transport is active OR on a live stream (the live bar's fill is
' proportional to the cursor even at rest). Called from ApplyTransport (when visible) and ShowChrome (reveal sync).
function PushTransportToRenderers() as void
    mode = m.transport.transportMode
    isLive = m.transport.isLive
    m.trickPlayBar.transportMode = mode
    m.trickPlayBar.glyph = m.transport.glyph
    m.trickPlayBar.isLive = isLive
    m.trickPlayBar.positionMs = m.transport.positionMs
    m.trickPlayBar.durationMs = m.transport.durationMs
    if mode <> 0 or isLive
        m.trickPlayBar.liveFloorMs = m.transport.LiveFloorMs()
        m.trickPlayBar.cursorMs = m.transport.cursorMs
        m.trickPlayBar.liveOffsetMs = m.transport.liveOffsetMs
        m.trickPlayBar.atLiveEdge = m.transport.atLiveEdge
        m.bifDisplay.cursorMs = m.transport.cursorMs
    end if
    
    m.bifDisplay.transportMode = mode
    m.buttonRow.transportMode = mode
    
    if m.sponsorblock.HasSegments()
        m.trickPlayBar.chapterText = m.sponsorblock.ChapterTextForCursor(m.transport.cursorMs)
    end if
end function

' Apply a seek (ms): the one writer of the device's `seek`. The live "jump to edge" sentinel maps to the
' live-end seek the OS understands.
function ApplySeek(seekMs as integer) as void
    m.sponsorblock.OnSeek(seekMs)
    if TransportController_IsLiveEdgeSentinelMs(seekMs)
        m.top.seek = 999999
        return
    end if
    m.top.seek = seekMs / 1000.0
end function

'===============================================================================
' Key router — route intent, hold no behavior.
'===============================================================================
function OnKeyEvent(key as string, press as boolean) as boolean
    
    if press and key = "OK" and TrySponsorBlockSkip()
        return true
    end if
    if press and key = "back" and m.sponsorblock.DismissManual()
        return true
    end if
    
    if press and CanFocusInteract()
        
        if key = "up" or key = "down"
            newTarget = PlayerCoordinatorLogic_NextFocusTarget(m.focusTarget, key)
            if newTarget <> m.focusTarget
                SetFocusTarget(newTarget)
            else if m.focusTarget = 1
                m.buttonRow.nudge = true
                ArmAutoHide()
            end if
            return true
        end if
        
        if m.focusTarget = 1 and HandleButtonsKey(key)
            return true
        end if
    end if
    
    if press and (key = "up" or key = "down") and m.transport.transportMode = 0
        if not (m.chromeMode = 2 or m.chromeMode = 1)
            ShowChrome()
            return true
        end if
    end if
    
    cmd = PlayerCoordinatorLogic_KeyToCommand(key)
    if cmd <> 0
        if press
            
            m.focusTarget = 0
        end if
        m.transport.HandleKey(cmd, press)
        ApplyTransport()
        
        if press and (m.transport.transportMode <> 0 or m.transport.glyph <> 0)
            ShowChrome(true)
        end if
        return true
    end if
    
    if key = "options"
        if press
            OpenInPlayerSettings()
        end if
        return true
    end if
    if not press
        return false
    end if
    if key = "OK"
        return OnOkPress()
    else if key = "play" or key = "playonly"
        return OnPlayPress()
    else if key = "back"
        return OnBackPress()
    end if
    return false
end function

' SponsorBlock manual-skip: if a manual segment is armed + we're still inside it, OK skips it (seek to its
' end, or finish if it's at the very end) and dismisses the notification. Called FIRST in OnKeyEvent — the
' on-screen "Press OK to skip" must win over the button/bar focus tiers.
function TrySponsorBlockSkip() as boolean
    skip = m.sponsorblock.TrySkip(Int(m.top.position * 1000))
    if skip = (-1)
        return false
    end if
    
    if skip = (-2)
        OnPlaybackFinished()
    else
        
        m.transport.ForceIdleSeek(skip, true)
        ApplyTransport()
    end if
    return true
end function

' OK/Select — the one shared key. Priority (after the SponsorBlock skip, handled in OnKeyEvent): commit (if a
' transport is active) -> chrome/pause toggle. OK is the VOD pause key. So
' while idle: VOD = play/pause toggle (reveals chrome + LargePause); live = chrome toggle only (no pause).
function OnOkPress() as boolean
    
    if m.transport.transportMode <> 0
        
        m.transport.HandleCommand(6)
        ApplyTransport()
        return true
    end if
    
    chromeShown = (m.chromeMode = 2 or m.chromeMode = 1)
    action = PlayerCoordinatorLogic_OkActionInIdle(m.top.state, chromeShown, m.transport.isLive)
    
    ApplyOkAction(action)
    return true
end function

' Apply an OK/Select action to the Video node, the chrome, and the large pause poster.
'   pause        -> pause, show the pause poster, keep the HUD up.
'   resume       -> resume, cancel the pause poster, hide the HUD.
'   reveal       -> show the HUD, leave playback as-is.
'   toggleChrome -> live: toggle the HUD, never pause.
function ApplyOkAction(action as integer) as void
    if action = 1
        m.repauseAfterSeek = false
        m.top.control = "pause"
        m.largePause.trigger = true
        ShowChrome()
    else if action = 2
        m.repauseAfterSeek = false
        m.top.control = "resume"
        m.largePause.cancel = true
        HideChrome()
    else if action = 3
        ToggleChromeOrPause()
    else
        ShowChrome() 
    end if
end function

' Play — commit if a transport is active, else toggle play/pause (LargePause on the pause edge).
function OnPlayPress() as boolean
    if m.transport.transportMode <> 0
        m.transport.HandleCommand(6)
        ApplyTransport()
        return true
    end if
    TogglePlayPause()
    return true
end function

' Back — a ladder: a transport active > the chrome visible in any form > nothing left to dismiss.
'   1. transport active        -> cancel it (keep watching, never exit; live also resumes)
'   2. idle, chrome shown      -> dismiss it (the same animated fade auto-hide uses)
'   3. idle, chrome fading out -> no-op: the dismissal is already underway (a visible chrome never closes)
'   4. idle, chrome hidden     -> close the player
function OnBackPress() as boolean
    action = PlayerCoordinatorLogic_BackActionFor(m.transport.transportMode, m.chromeMode)
    ApplyBackAction(action)
    return true
end function

' Apply the Back decision to the transport / chrome / player.
function ApplyBackAction(action as integer) as void
    if action = 0
        m.transport.CancelTransport() 
        ApplyTransport() 
        
        ArmAutoHide()
    else if action = 1
        HideChrome() 
    else if action = 3
        ClosePlayer()
    end if
    
end function

'===============================================================================
' FOCUS (two-tier virtual focus) — the real focus stays on the Video node. Two tiers: the BAR (default on
' reveal; Left/Right scrub, the cursor grows) and the BUTTONS. Up/Down move between them; both exist only while
' the chrome is up and idle.
'===============================================================================
function CanFocusInteract() as boolean
    chromeShown = (m.chromeMode = 2 or m.chromeMode = 1)
    return chromeShown and m.transport.transportMode = 0
end function

' Move focus to a tier (bar / buttons). Re-entering the buttons returns to the last-focused button — the
' highlight is only reset to play/pause on a fresh reveal (ShowChrome), i.e. whenever the row was hidden.
function SetFocusTarget(target as integer) as void
    m.focusTarget = target
    SyncFocus()
    ArmAutoHide()
end function

' Route a key while the BUTTON tier holds focus: Left/Right move the highlight, OK activates. Play is NOT
' an activator — it always means play/pause, whatever button is highlighted, so it falls through to
' OnPlayPress. (Up/Down are handled one level up by NextFocusTarget.) Returns false for keys the buttons
' don't own (Play/Rev/Fwd/Replay/Back) so those fall through to the transport / play-pause / close.
function HandleButtonsKey(key as string) as boolean
    if key = "left" or key = "right"
        newIndex = PlayerCoordinatorLogic_NextButtonIndex(m.focusedButton, key, m.buttonRow.buttonCount)
        if newIndex = m.focusedButton
            
            m.buttonRow.nudge = true
        end if
        m.focusedButton = newIndex
        SyncFocus()
        ArmAutoHide()
        return true
    else if key = "OK"
        ActivateButton(m.focusedButton)
        return true
    end if
    return false
end function

' Run the action for the focused button.
function ActivateButton(index as integer) as void
    if index = 0
        TogglePlayPause()
    else if index = 1
        OpenInPlayerSettings()
    else if index = 2
        MinimizeReset()
        VideoQueueUtils_ToggleVideoPictureInPicture(m.videoQueue)
    end if
    SyncFocus()
end function

' Push the focus state to the renderers. The button row highlights its focused button while the BUTTON tier
' holds focus; the trackbar's cursor grows while the BAR tier holds focus. Both are gated on the chrome being
' up, so nothing reads as focused while the chrome is hidden.
function SyncFocus() as void
    chromeShown = (m.chromeMode = 2 or m.chromeMode = 1)
    m.buttonRow.transportMode = m.transport.transportMode
    m.buttonRow.rowFocused = chromeShown and (m.focusTarget = 1)
    m.buttonRow.focusedIndex = m.focusedButton
    m.buttonRow.playing = (m.top.state = "playing")
    m.trickPlayBar.focused = chromeShown and (m.focusTarget = 0)
end function

'===============================================================================
' Chrome — the coordinator owns the Chrome group fade as a unit.
'===============================================================================
' OK/Select in idle. Live: toggle chrome only (no pause). VOD: also a chrome toggle (Play is the pause key);
' reveal -> auto-hide, shown -> hide.
function ToggleChromeOrPause() as void
    if m.chromeMode = 2 or m.chromeMode = 1
        HideChrome()
    else
        ShowChrome()
    end if
end function

' VOD OK/Play in idle. Pause-from-playing pulses the LargePause trigger (the only trigger path) + reveals
' chrome; resume cancels LargePause + hides chrome. The transport freeze-pause is a different code path and
' never touches the trigger, so LargePause can't fire on a scrub/scan/live freeze.
function TogglePlayPause() as void
    m.repauseAfterSeek = false 
    if m.top.state = "playing"
        m.top.control = "pause"
        m.largePause.trigger = true
        ShowChrome() 
    else
        m.top.control = "resume"
        m.largePause.cancel = true
        HideChrome()
    end if
end function

' Minimize: reset any active transport to idle (clears the bif/glyph, stops the transport timer) and hide the
' chrome, leaving the underlying play/pause state untouched.
function MinimizeReset() as void
    if m.transport.transportMode <> 0
        m.transport.ResetTransport()
        ApplyTransport() 
    end if
    HideChrome()
end function

' Reveal: unhide + fade-in 0.5s linear + (re)arm the 5s auto-hide. The fade-in fires once on a hidden->shown
' transition; while already shown or mid fade-in, a repeat reveal (e.g. a second Left while the chrome is
' coming up) must not restart the animation — it just refreshes the bar + re-arms auto-hide.
function ShowChrome(instant = false as boolean) as void
    
    if not m.container.fullscreen
        return
    end if
    
    if not m.firstFrameSeen
        return
    end if
    wasHidden = (m.chromeMode = 0 or m.chromeMode = 3)
    m.chromeFadeOut.control = "stop"
    m.chrome.visible = true
    if wasHidden
        if instant
            
            m.chromeFadeIn.control = "stop"
            m.chrome.opacity = 1.0
            m.chromeMode = 2
        else
            
            m.chromeMode = 1
            m.chromeFadeIn.control = "start"
        end if
        
        if m.transport.isLive and m.transport.transportMode = 0
            StartLiveBadgeHold()
        end if
    end if
    
    if wasHidden and not instant and m.transport.transportMode = 0
        m.focusTarget = 0
        m.focusedButton = 0
    end if
    PushTransportToRenderers()
    SyncFocus()
    ArmAutoHide()
end function

' Force the bar to show "● LIVE" briefly after a live reveal, then release so it swaps to the offset M:SS
' when behind the edge.
function StartLiveBadgeHold() as void
    m.liveBadgeHoldActive = true
    m.trickPlayBar.forceLiveBadge = true
    m.liveBadgeHold.control = "stop"
    m.liveBadgeHold.control = "start"
end function

function OnLiveBadgeHoldFire() as void
    m.liveBadgeHoldActive = false
    m.trickPlayBar.forceLiveBadge = false
end function

' Release the hold early (a transport started mid-hold). Guarded so the per-drain call from ApplyTransport
' is free when no hold is running.
function CancelLiveBadgeHold() as void
    if not m.liveBadgeHoldActive
        return
    end if
    m.liveBadgeHoldActive = false
    m.liveBadgeHold.control = "stop"
    m.trickPlayBar.forceLiveBadge = false
end function

' Fade-out 0.3s linear (no-op if already hidden).
function HideChrome() as void
    if m.chromeMode = 0 or m.chromeMode = 3
        return
    end if
    m.autoHide.control = "stop"
    m.chromeFadeIn.control = "stop"
    m.chromeMode = 3
    m.chromeFadeOut.control = "start"
    SyncFocus()
end function

' Hide the chrome immediately (no fade). Used on minimize so no UI lingers in the PiP window.
function HideChromeNow() as void
    m.chromeFadeIn.control = "stop"
    m.chromeFadeOut.control = "stop"
    m.autoHide.control = "stop"
    m.chrome.opacity = 0
    m.chrome.visible = false
    m.chromeMode = 0
    SyncFocus()
end function

' (re)arm the 5s auto-hide. Only matters while shown; OnAutoHideFire re-checks the idle gate.
function ArmAutoHide() as void
    m.autoHide.control = "stop"
    m.autoHide.control = "start"
end function

function OnAutoHideFire() as void
    
    if m.transport.transportMode = 0
        HideChrome()
    end if
end function

function OnChromeFadeInState() as void
    if m.chromeFadeIn.state = "stopped"
        m.chromeMode = 2
    end if
end function

function OnChromeFadeOutState() as void
    if m.chromeFadeOut.state = "stopped"
        m.chromeMode = 0
        m.chrome.visible = false
    end if
end function

'===============================================================================
' Device signal handlers (state / position / duration / timers / fullscreen).
'===============================================================================
' Device signal observers take the event and read the changed value from it — event.getData() hands over the
' value the notification carried, instead of a second read of the node field (which copies again).
function OnVideoState(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    state = event.getData()
    LogInfo3("[VideoPlayerDev.bs:743]", "videoState ->", state)
    m.playbackTelemetry.OnState(state)
    
    Lounge_SendOnStateChange()
    SyncFocus()
    if state = "playing"
        
        if not m.firstFrameSeen
            m.firstFrameSeen = true
            m.transport.OnReady()
            m.spinner.mode = 0
            LogInfo2("[VideoPlayerDev.bs:756]", "first frame: ready=true, loading overlay off")
        end if
        
        m.transport.MarkSeekSettled()
        EnforceTransportFreeze("OnVideoState")
        
        if m.repauseAfterSeek
            m.repauseAfterSeek = false
            m.top.control = "pause"
        end if
        
        m.videoPlayedSuccessfully = true
        
        DismissErrorDialog()
        
        if m.spinner.mode = 2
            m.spinner.mode = 0
        end if
    else if state = "buffering"
        
        if PlayerCoordinatorLogic_ShouldShowBuffering(m.firstFrameSeen, m.transport.transportMode, m.container.fullscreen)
            m.spinner.mode = 2
        end if
    else if state = "finished"
        
        if m.ignoreNextFinished
            m.ignoreNextFinished = false
            return
        end if
        OnPlaybackFinished()
    else if state = "error"
        OnVideoError()
    end if
end function

function OnBufferingStatus(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    m.playbackTelemetry.OnBufferingStatus(event.getData())
end function

function OnPlayStartInfo(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    m.playbackTelemetry.OnPlayStartInfo(event.getData())
end function

' Only the first video segment is wanted: no callback per segment for the rest of the play.
function OnStreamingSegment(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    if m.playbackTelemetry.OnStreamingSegment(event.getData())
        m.top.unobserveField("streamingSegment")
    end if
end function

' A transport freezes the video; if the device is playing under an active transport (Roku resumes a paused
' Video on a seek, or a freeze command was dropped), re-pause. The transport stays active so the bif stays
' visible over the now-paused video. Called from OnVideoState (the change edge) and OnPosition (the net —
' OnPosition fires only while playing, so a transport-under-playing always trips it even with no state-change
' event). Re-pausing yields state=paused -> OnPosition stops -> no loop.
function EnforceTransportFreeze(source as string) as void
    inTransport = (m.transport.transportMode <> 0)
    action = PlayerCoordinatorLogic_TransportSafetyAction(m.top.state, inTransport, m.transport.isLive, Int(m.top.position * 1000), m.transport.cursorMs, m.transport.durationMs, m.transport.SafetyFloorMs())
    if action = 1
        m.top.control = "pause"
        
        m.top.autoplayAfterSeek = false
        m.playbackTelemetry.RecordHeal(source)
    else if action = 3
        
        m.playbackTelemetry.RecordTailResolve(source)
        m.transport.ResolveLiveTail()
        ApplyTransport()
    else if action = 2
        
        LogInfo2("[VideoPlayerDev.bs:839]", "transport at end of content -> finish")
        m.transport.ResetTransport()
        ApplyTransport()
        OnPlaybackFinished()
    end if
end function

' The Video node reached state=error. ErrorDialogController decides retry-vs-dialog; the coordinator applies
' (replay the next URL, or show the scene-level TimedDialog).
function OnVideoError() as void
    
    if m.transport.transportMode <> 0
        m.transport.ResetTransport()
        ApplyTransport()
    end if
    content = m.top.content
    errorInfo = m.top.errorInfo
    errorData = GetPlayerErrorData(content.videoId, errorInfo)
    
    LogErrorNoTelemetry3("[VideoPlayerDev.bs:859]", errorData.title, errorData.body)
    
    failedUrl = content.url
    failedUrlIndex = content.playletStreamUrlIndex
    decision = ErrorDialogController_DecideVideoError(content, m.videoPlayedSuccessfully)
    if decision.action = 1
        LogInfo3("[VideoPlayerDev.bs:867]", "error retry -> next stream url=", decision.nextUrl)
        m.playbackTelemetry.ReportVideoError(errorData, errorInfo, failedUrl, failedUrlIndex, false)
        
        m.ignoreNextFinished = true
        m.repauseAfterSeek = false 
        SeekToInitialPosition(content)
        m.top.control = "play"
        return
    end if
    
    m.playbackTelemetry.ReportVideoError(errorData, errorInfo, failedUrl, failedUrlIndex, true)
    m.ignoreNextFinished = true
    ShowErrorDialog({
        title: errorData.title
        message: errorData.body
    })
end function

function OnPosition(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    posMs = Int(event.getData() * 1000)
    m.transport.OnPosition(posMs)
    ApplyTransport()
    EnforceTransportFreeze("OnPosition") 
    
    if m.onCloseCalled = true
        return
    end if
    
    skipMs = m.sponsorblock.OnPosition(posMs)
    if skipMs = (-2)
        OnPlaybackFinished()
    else if skipMs <> (-1)
        m.transport.ForceIdleSeek(skipMs, true) 
        ApplyTransport()
    end if
    
    if m.reportWatchTime and m.markVideoWatchedJob <> invalid
        marker = (posMs \ 20000) * 20
        if marker <> m.watchTimeMarker
            m.watchTimeMarker = marker
            m.markVideoWatchedJob.watchTime = marker
        end if
    end if
end function

function OnDuration(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    durMs = Int(event.getData() * 1000)
    m.transport.OnDuration(durMs) 
    
    if m.transport.isLive and m.liveAstSeconds <= 0 and durMs > 0 and not TransportController_IsLiveEdgeSentinelMs(durMs)
        m.liveFallbackEdgeMs = durMs
        m.liveFallbackAtSeconds = NowSeconds()
        PushLiveEdge()
    end if
    ApplyTransport()
end function

' Current wall-clock epoch seconds, off the cached roDateTime.
function NowSeconds() as integer
    m.nowDateTime.Mark()
    return m.nowDateTime.AsSeconds()
end function

' The live edge on the manifest timeline (ms): wall clock minus the availabilityStartTime anchor (or the
' duration-report fallback). 0 when no anchor is known yet.
function ComputeLiveEdgeMs() as integer
    epochSeconds = NowSeconds()
    if m.liveAstSeconds > 0
        return (epochSeconds - m.liveAstSeconds) * 1000
    end if
    if m.liveFallbackEdgeMs >= 0
        return m.liveFallbackEdgeMs + (epochSeconds - m.liveFallbackAtSeconds) * 1000
    end if
    return 0
end function

function PushLiveEdge() as void
    edgeMs = ComputeLiveEdgeMs()
    if edgeMs > 0
        m.transport.OnLiveEdge(edgeMs)
    end if
end function

' the 1s live heartbeat: keep the brain's edge current (and the on-screen offset counting) even while the
' device is paused/frozen and emits no events. ApplyTransport's render gating keeps the idle-hidden case free.
function OnLiveEdgeClockFire() as void
    if m.onCloseCalled = true
        return
    end if
    PushLiveEdge()
    ApplyTransport()
end function

' the single transport timer fired -> Tick the module with the currently-armed timer id, then drain it.
function OnTransportTimerFire() as void
    if m.armedTimerId = 0
        return
    end if
    
    firedId = m.armedTimerId
    if not m.transportTimer.repeat
        m.armedTimerId = 0
    end if
    m.transport.Tick(firedId)
    ApplyTransport()
end function

function OnFullScreenChange() as void
    
    if m.onCloseCalled = true
        return
    end if
    fullscreen = m.container.fullscreen
    
    
    m.sponsorblock.SetVisible(fullscreen)
    
    m.top.suppressCaptions = not fullscreen
    
    if not fullscreen
        if m.transport.transportMode <> 0
            m.transport.ResetTransport()
            ApplyTransport()
        end if
        HideChromeNow()
        m.spinner.mode = 0
        m.largePause.cancel = true
    end if
    
    for each id in [
        "widthInterpolator"
        "heightInterpolator"
        "translationInterpolator"
    ]
        interp = m.top.findNode(id)
        if interp <> invalid
            interp.reverse = fullscreen
        end if
    end for
    m.minimize.control = "start"
    
    m.showFullScreenHint = not fullscreen
    RefreshFullScreenHint()
end function

' (re)arm the hint timer for the current phase: while minimized, 1s before showing (let the shrink finish),
' then 5s before hiding. Fullscreen hides it immediately.
function RefreshFullScreenHint() as void
    m.fullScreenHintTimer.control = "stop"
    if m.container.fullscreen
        m.fullScreenHint.visible = false
        return
    end if
    if m.showFullScreenHint
        m.fullScreenHintTimer.duration = 1
    else
        m.fullScreenHintTimer.duration = 5
    end if
    m.fullScreenHintTimer.control = "start"
end function

' phase 1 (showFullScreenHint=true) reveals the strip then arms the 5s hide; phase 2 (false) hides it.
function OnFullScreenHintTimer() as void
    m.fullScreenHint.visible = m.showFullScreenHint
    if m.showFullScreenHint
        m.showFullScreenHint = false
        RefreshFullScreenHint()
    end if
end function

' A resume/play arriving while a transport is active is necessarily external: VPD only ever resumes/plays at
' idle, so this is the linked phone (Lounge) resuming. The phone action wins — cancel the scrub/scan (the bif +
' chrome clear) and let the video play.
function OnControlChange(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    control = event.getData()
    if (control = "resume" or control = "play") and m.transport.transportMode <> 0
        LogInfo2("[VideoPlayerDev.bs:1057]", "external resume under transport -> take over (cancel transport)")
        m.transport.ResetTransport()
        ApplyTransport()
        HideChromeNow()
        m.repauseAfterSeek = false 
        m.top.autoplayAfterSeek = true
        m.top.control = "resume"
    end if
end function

' Keeps the play state; a frozen transport resumes, as its commit would.
function OnSetSeek(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    seekMs = Int(event.getData() * 1000)
    
    if m.videoContentJob <> invalid
        m.loadingSetSeekMs = seekMs
        return
    end if
    wasTransport = (m.transport.transportMode <> 0)
    m.transport.ForceIdleSeek(seekMs, not wasTransport)
    ApplyTransport()
    if wasTransport
        HideChromeNow()
    end if
end function

'===============================================================================
' Content load, initial seek, previous-player handoff, close.
'===============================================================================
function PlayWithContent(contentNode as object)
    m.savedContentNode = contentNode
    LogInfo5("[VideoPlayerDev.bs:1090]", "PlayWithContent videoId=", contentNode.videoId, " title=", contentNode.title)
    videoContentNode = CreateObject("roSGNode", "ContentNode")
    if not StringUtils_IsNullOrEmpty(contentNode.videoId)
        videoContentNode.AddFields({
            videoId: contentNode.videoId
        })
    end if
    if ValidInt(contentNode.timestamp) <> -1
        videoContentNode.AddFields({
            timestamp: contentNode.timestamp
        })
    else if contentNode.percentDurationWatched > 0 and contentNode.percentDurationWatched < 100
        videoContentNode.AddFields({
            percentDurationWatched: contentNode.percentDurationWatched
        })
    end if
    if not StringUtils_IsNullOrEmpty(contentNode.title)
        videoContentNode.title = contentNode.title
    end if
    
    author = contentNode._author
    if StringUtils_IsNullOrEmpty(author)
        lines = contentNode.lines
        if IsArray(lines) and lines.Count() > 0
            author = lines[0]
        end if
    end if
    if not StringUtils_IsNullOrEmpty(author)
        videoContentNode.secondaryTitle = author
    end if
    metadata = contentNode.metadata
    if IsAssociativeArray(metadata)
        videoContentNode.AddFields({
            metadata: metadata
        })
    end if
    StartVideoContentJob(videoContentNode)
    
    playbackSpeed = ValidFloat(m.top.playbackSpeed)
    if playbackSpeed <= 0
        playbackSpeed = 1.0
    end if
    Lounge_SendNowPlayingLoading(contentNode.videoId, playbackSpeed)
end function

function StartVideoContentJob(videoContentNode as object)
    if m.videoContentJob <> invalid
        m.videoContentJob.cancel = true
    end if
    m.top.content = videoContentNode
    m.top.content.ObserveField("title", FuncName(OnContentMetaChange))
    m.top.content.ObserveField("secondaryTitle", FuncName(OnContentMetaChange))
    UpdateOverlayMeta()
    input = {
        content: videoContentNode
        invidious: m.top.invidious
        innertube: m.top.innertube
        preferences: m.top.preferences
        loungeService: m.top.loungeService
        playletServerPort: m.top.webServer.port
        profilesService: m.top.profilesService
    }
    m.videoContentJob = JobSystem_CreateCallback(OnVideoContentJobDone)
    JobSystem_QueueJob(m.jobQueue, "VideoContentJob", input, m.videoContentJob)
    
end function

function OnVideoContentJobDone(event as object) as void
    JobSystem_UnobserveCallback(event.getRoSGNode())
    m.videoContentJob = invalid
    info = event.getInfo()
    if info.cancel = true or m.onCloseCalled = true
        
        return
    end if
    m.playbackTelemetry.OnMetadataDone()
    content = m.top.content
    if not info.success
        m.playbackTelemetry.ReportContentJobFailure(info.error)
        decision = ErrorDialogController_DecideContentJobFailure(content, info.error)
        ShowErrorDialog(decision)
        Lounge_SendOnStateChange()
        return
    end if
    LogInfo3("[VideoPlayerDev.bs:1176]", "VideoContentJob success, url=", content.url)
    metadata = content.metadata
    
    isLive = content <> invalid and content.Live = true
    m.transport.SetContent(isLive, 2000, false)
    
    m.transport.SetLiveDvrWindow(ValidInt(metadata.liveSeekableWindowSec) * 1000)
    m.trickPlayBar.isLive = isLive
    m.bifDisplay.tileSet = invalid
    
    m.liveAstSeconds = -1
    m.liveFallbackEdgeMs = -1
    m.liveFallbackAtSeconds = 0
    if isLive
        ast = ValidString(metadata.liveAvailabilityStartUtc)
        if ast <> ""
            astDate = CreateObject("roDateTime")
            astDate.FromISO8601String(ast)
            if astDate.AsSeconds() > 0
                m.liveAstSeconds = astDate.AsSeconds()
            end if
        end if
        PushLiveEdge()
        m.liveEdgeClock.control = "start"
    else
        m.liveEdgeClock.control = "stop"
    end if
    
    sbInput = m.sponsorblock.OnContentReady(metadata, isLive)
    if sbInput <> invalid
        m.sponsorBlockSegmentsJob = JobSystem_CreateCallback(OnSponsorBlockSegmentsJobDone)
        JobSystem_QueueJob(m.jobQueue, "SponsorBlockSegmentsJob", sbInput, m.sponsorBlockSegmentsJob)
        
    end if
    UpdateOverlayMeta()
    SeekToInitialPosition(content)
    PlayAfterPreviousPlayerHasStopped()
    MarkVideoWatched(content.videoId, metadata.playbackTrackingUrls, metadata.cpn)
end function

' The coordinator-owned SB job callback (node scope). Hands the result to the controller (it stores segments),
' then pushes the bar tint fields when segments exist.
function OnSponsorBlockSegmentsJobDone(event as object) as void
    JobSystem_UnobserveCallback(event.getRoSGNode())
    m.sponsorBlockSegmentsJob = invalid
    info = event.getInfo()
    
    if info.cancel = true or m.onCloseCalled = true
        return
    end if
    m.sponsorblock.OnSegmentsJobDone(event)
    if m.sponsorblock.HasSegments() and IsAssociativeArray(info) and IsAssociativeArray(info.data)
        barPath = info.data.barPath
        m.trickPlayBar.sbBarUri = barPath
        m.trickPlayBar.sbFillBlend = &hFF000080
        
    end if
end function

' Report the video as watched to the account: a one-shot history ping plus, for YouTube profiles, a watch-time
' position loop (reported in 20-second steps from OnPosition). No-op without a signed-in account or a videoId.
function MarkVideoWatched(videoId as dynamic, playbackTrackingUrls as dynamic, cpn as dynamic) as void
    if StringUtils_IsNullOrEmpty(videoId)
        return
    end if
    profile = m.top.profilesService.currentProfile
    if profile = invalid
        return
    end if
    if profile.authState = "NeedsReauth"
        return
    end if
    if m.markVideoWatchedJob <> invalid
        m.markVideoWatchedJob.cancel = true
    end if
    input = {
        videoId: videoId
        invidious: m.top.invidious
        profile: profile
        playbackTrackingUrls: playbackTrackingUrls
        cpn: cpn
    }
    m.markVideoWatchedJob = JobSystem_CreateCallback()
    m.markVideoWatchedJob.addField("watchTime", "float", false)
    JobSystem_QueueJob(m.jobQueue, "MarkVideoWatchedJob", input, m.markVideoWatchedJob)
    
    m.watchTimeMarker = -1
    m.reportWatchTime = (profile.type = "youtube")
end function

function SeekToInitialPosition(content as object) as void
    if content = invalid
        return
    end if
    if m.loadingSetSeekMs <> -1
        
        ApplySeek(m.loadingSetSeekMs)
        m.loadingSetSeekMs = -1
        return
    end if
    if content.Live = true
        
        ApplySeek(999999000)
        return
    end if
    timestamp = ValidInt(content.timestamp)
    if timestamp > 0
        
        ApplySeek(timestamp * 1000)
        return
    end if
    percentDurationWatched = ValidFloat(content.percentDurationWatched)
    if percentDurationWatched <= 0
        return
    end if
    
    lengthSeconds = ValidInt(ValidAssociativeArray(content.metadata).lengthSeconds)
    if lengthSeconds <= 0
        LogWarn3("[VideoPlayerDev.bs:1308]", "no lengthSeconds to resume the percent watched from; starting from the beginning. videoId:", content.videoId)
        return
    end if
    if lengthSeconds < 30
        return
    end if
    seekMs = Int(percentDurationWatched / 100.0 * lengthSeconds * 1000)
    
    ApplySeek(seekMs)
end function

function PlayAfterPreviousPlayerHasStopped() as void
    previousPlayer = m.top.previousPlayer
    m.top.previousPlayer = invalid
    
    m.previousPlayer = invalid
    if previousPlayer = invalid
        
        m.top.control = "play"
        return
    end if
    previousPlayerState = previousPlayer.state
    
    if previousPlayerState = "stopping"
        previousPlayer.observeFieldScoped("state", FuncName(OnPreviousPlayerState))
        return
    end if
    m.top.control = "play"
end function

function OnPreviousPlayerState(event as object) as void
    previousPlayer = event.getRoSGNode()
    if m.onCloseCalled = true
        previousPlayer.unobserveFieldScoped("state")
        return
    end if
    previousPlayerState = previousPlayer.state
    
    if previousPlayerState = "stopped" or previousPlayerState = "error" or previousPlayerState = "finished" or previousPlayerState = "none"
        previousPlayer.unobserveFieldScoped("state")
        m.top.control = "play"
    end if
end function

'-------------------------------------------------------------------------------
' Title / secondary-title overlay (plumbing, fed from content). The wall clock is the sibling Clock component,
' which self-updates once a minute — no plumbing here.
'-------------------------------------------------------------------------------
function OnContentMetaChange()
    UpdateOverlayMeta()
end function

function UpdateOverlayMeta() as void
    content = m.top.content
    if content = invalid
        return
    end if
    title = ValidString(content.title)
    secondaryTitle = ValidString(content.secondaryTitle)
    m.titleLabel.text = title
    m.secondaryTitleLabel.text = secondaryTitle
    
    m.spinner.title = title
    m.spinner.secondaryTitle = secondaryTitle
end function

'-------------------------------------------------------------------------------
' Storyboards — sourced from the native Video.thumbnailTiles field (the OS populates it from the DASH image
' AdaptationSet; the DASH builder equalizes @bandwidth across levels and orders sharpest-first so the OS
' selects the sharpest — see GenerateImageAdaptationSets). Live has none.
'-------------------------------------------------------------------------------
' Reads the tiles from the event — thumbnailTiles is a large AA (every sheet url), and a m.top read would
' copy the whole thing a second time.
function OnThumbnailTiles(event as object) as void
    if m.onCloseCalled = true
        return
    end if
    if m.transport.isLive
        return
    end if
    tileSet = PlayerCoordinatorLogic_PickThumbnailTileSet(event.getData())
    if tileSet = invalid
        return
    end if
    m.bifDisplay.tileSet = tileSet
    intervalMs = PlayerCoordinatorLogic_TileSetIntervalMs(tileSet)
    m.transport.UpdateStoryboards(intervalMs, true)
    
end function

'-------------------------------------------------------------------------------
' EOF / close lifecycle.
'-------------------------------------------------------------------------------
function OnPlaybackFinished() as void
    
    m.playbackTelemetry.OnFinished()
    
    if not VideoQueueUtils_PlayNext(m.videoQueue, m.invidious, m.preferences)
        ClosePlayer()
    end if
end function

'-------------------------------------------------------------------------------
' Error dialog — the coordinator owns the scene-level TimedDialog node + the response observer (node-scoped;
' the retry-vs-dialog decision is ErrorDialogController). 10s countdown on "Play next video"(default) /
' "Cancel"; any key cancels the countdown; response -> PlayNext or close.
'-------------------------------------------------------------------------------
' Always returns a record — callers dereference .title/.body unconditionally, so a state=error with no errorInfo
' must still produce one.
function GetPlayerErrorData(videoId as string, errorInfo as object) as object
    title = Tr("Error playing video %1").Replace("%1", videoId)
    body = ("errorMsg: " + bslib_toString(m.top.errorMsg) + chr(10) + "errorCode: " + bslib_toString(m.top.errorCode) + chr(10) + "errorStr: " + bslib_toString(m.top.errorStr))
    if errorInfo <> invalid
        for each key in errorInfo
            body += (chr(10) + bslib_toString(key) + ": " + bslib_toString(errorInfo[key]))
        end for
    end if
    return {
        title: title
        body: body
    }
end function

function ShowErrorDialog(decision as object) as void
    
    m.playbackTelemetry.OnErrorDialog()
    buttons = [
        Tr("Play next video")
        Tr("Cancel")
    ]
    dialog = DialogUtils_ShowTimedDialogButtons(decision.message, decision.title, buttons, 0, 10, true)
    if dialog <> invalid
        m.errorDialogNode = dialog
        dialog.observeFieldScoped("wasClosed", FuncName(OnErrorDialogResponse))
    else
        
        OnErrorDialogResponse(invalid)
    end if
end function

' Close our error dialog if playback recovered while it was up.
function DismissErrorDialog() as void
    dialog = m.errorDialogNode
    if dialog <> invalid
        m.errorDialogNode = invalid
        dialog.unobserveFieldScoped("wasClosed")
        dialog.close = true
    end if
end function

' button 0 (Play next video) / 10s timeout -> PlayNext (-> close if none); button 1 (Cancel) -> close.
function OnErrorDialogResponse(event as object) as void
    shouldPlayNext = false
    if event <> invalid
        dialog = event.getRoSGNode()
        if m.errorDialogNode <> invalid and dialog.isSameNode(m.errorDialogNode)
            m.errorDialogNode = invalid
        end if
        dialog.unobserveFieldScoped("wasClosed")
        shouldPlayNext = (dialog.actualButtonSelected = 0)
    end if
    if not shouldPlayNext or not VideoQueueUtils_PlayNext(m.videoQueue, m.invidious, m.preferences)
        ClosePlayer()
    end if
end function

function ClosePlayer() as void
    if m.videoQueue <> invalid
        m.videoQueue.closePlayer = true
    end if
end function

function OnClose() as void
    
    if m.onCloseCalled = true
        return
    end if
    m.onCloseCalled = true
    m.top.previousPlayer = invalid
    m.playbackTelemetry.SendSummary()
    
    m.container.unobserveFieldScoped("fullscreen")
    m.top.unobserveField("state")
    m.top.unobserveField("position")
    m.top.unobserveField("duration")
    m.top.unobserveField("thumbnailTiles")
    m.top.unobserveField("control")
    m.top.unobserveField("setSeek")
    m.top.unobserveField("bufferingStatus")
    m.top.unobserveField("playStartInfo")
    m.top.unobserveField("streamingSegment")
    m.top.unobserveField("close")
    content = m.top.content
    if content <> invalid
        content.unobserveField("title")
        content.unobserveField("secondaryTitle")
    end if
    m.autoHide.unobserveField("fire")
    m.transportTimer.unobserveField("fire")
    m.liveBadgeHold.unobserveField("fire")
    m.liveEdgeClock.unobserveField("fire")
    m.fullScreenHintTimer.unobserveField("fire")
    m.chromeFadeIn.unobserveField("state")
    m.chromeFadeOut.unobserveField("state")
    
    m.autoHide.control = "stop"
    m.transportTimer.control = "stop"
    m.liveBadgeHold.control = "stop"
    m.liveEdgeClock.control = "stop"
    m.fullScreenHintTimer.control = "stop"
    m.clock.dispose = true
    if m.videoContentJob <> invalid
        m.videoContentJob.cancel = true
        m.videoContentJob = invalid
    end if
    if m.markVideoWatchedJob <> invalid
        m.markVideoWatchedJob.cancel = true
        m.markVideoWatchedJob = invalid
    end if
    if m.sponsorBlockSegmentsJob <> invalid
        m.sponsorBlockSegmentsJob.cancel = true
        m.sponsorBlockSegmentsJob = invalid
    end if
    if m.sponsorblock <> invalid
        m.sponsorblock.Dispose()
        m.sponsorblock = invalid
    end if
    DismissErrorDialog()
    if m.activeSettingsMenu <> invalid
        m.activeSettingsMenu.unobserveFieldScoped("closed")
        m.top.removeChild(m.activeSettingsMenu)
        m.activeSettingsMenu = invalid
    end if
    parent = m.top.getParent()
    if parent <> invalid
        parent.RemoveChild(m.top)
    end if
    try
        m.top.control = "stop"
    catch error
        m.playbackTelemetry.ReportStopFailure(error)
    end try
    m.top.content = invalid
end function

function CreateMenuOption(title as string, action as string, value as dynamic) as object
    option = CreateObject("roSGNode", "ContextMenuItemContentNode")
    option.title = title
    option.node = m.top
    option.func = "OnPlayerSettingsAction"
    option.args = [action, value]
    return option
end function

function CloseActiveSettingsMenu() as void
    if m.activeSettingsMenu <> invalid
        m.activeSettingsMenu.unobserveFieldScoped("closed")
        m.top.removeChild(m.activeSettingsMenu)
        m.activeSettingsMenu = invalid
    end if
end function

function PresentPlayerContextMenu(title as string, options as object, isSubmenu as boolean) as void
    CloseActiveSettingsMenu()
    HideChromeNow()

    contextMenu = CreateObject("roSGNode", "ContextMenu")
    if contextMenu = invalid
        return
    end if
    contextMenu.overlayMode = true
    contextMenu.title = title

    videoTitle = ""
    if m.top.content <> invalid and not StringUtils_IsNullOrEmpty(m.top.content.title)
        videoTitle = m.top.content.title
    end if
    contextMenu.subtitle = videoTitle
    if m.savedContentNode <> invalid and not StringUtils_IsNullOrEmpty(m.savedContentNode.thumbnail)
        contextMenu.thumbnail = m.savedContentNode.thumbnail
    end if

    m.activeSettingsMenu = contextMenu
    m.isSettingsSubmenu = isSubmenu
    contextMenu.observeFieldScoped("closed", FuncName(OnSettingsMenuClosed))
    m.top.appendChild(contextMenu)
    contextMenu.options = options
    NodeSetFocus(contextMenu, true)
    contextMenu.callfunc("Show", invalid)
end function

function OnSettingsMenuClosed(event as object) as void
    menu = event.getRoSGNode()
    if menu <> invalid
        menu.unobserveFieldScoped("closed")
    end if
    if m.activeSettingsMenu <> invalid and menu <> invalid and menu.isSameNode(m.activeSettingsMenu)
        m.activeSettingsMenu = invalid
    end if
    wasSubmenu = m.isSettingsSubmenu
    closedByBack = (menu <> invalid and menu.closedByBack = true)
    if wasSubmenu and closedByBack
        OpenInPlayerSettings()
        return
    end if
    m.isSettingsSubmenu = false
    if m.container <> invalid and m.container.fullscreen
        NodeSetFocus(m.top, true)
    end if
end function

function GetCurrentSubtitleLabel() as string
    captionMode = ""
    if m.top.hasField("globalCaptionMode")
        captionMode = ValidString(m.top.globalCaptionMode)
    end if
    if captionMode = "Off"
        return "Desactivados"
    end if
    subTrack = ""
    if m.top.hasField("subtitleTrack")
        subTrack = ValidString(m.top.subtitleTrack)
    end if
    if subTrack = "" or subTrack = "Off"
        if captionMode = "On"
            return "Activados"
        end if
        return "Desactivados"
    end if
    availableTracks = invalid
    if m.top.hasField("availableSubtitleTracks")
        availableTracks = m.top.availableSubtitleTracks
    end if
    if IsArray(availableTracks)
        for each track in availableTracks
            if ValidString(track.TrackName) = subTrack
                desc = ValidString(track.Description)
                if desc <> ""
                    return desc
                end if
                lang = ValidString(track.Language)
                if lang <> ""
                    return lang
                end if
            end if
        end for
    end if
    return subTrack
end function

function GetCurrentAudioLabel() as string
    if not m.top.hasField("currentAudioTrack")
        return ""
    end if
    ca = m.top.currentAudioTrack
    if IsAssociativeArray(ca)
        lbl = ValidString(ca.Name)
        if lbl = ""
            lbl = ValidString(ca.Description)
        end if
        if lbl = ""
            lbl = ValidString(ca.Language)
        end if
        if lbl = ""
            lbl = ValidString(ca.Track)
        end if
        return lbl
    end if
    return ValidString(ca)
end function

function OpenInPlayerSettings() as void
    prefs = m.top.preferences
    if prefs = invalid
        prefs = m.preferences
    end if

    options = []

    ' 1. Calidad de Video
    currentQ = ""
    if prefs <> invalid
        currentQ = ValidString(prefs["playback.preferred_quality"])
    end if
    if currentQ = "" or currentQ = "auto"
        qLabel = "Calidad: Automatica (HD/4K)"
    else
        qLabel = "Calidad: " + currentQ
    end if
    options.push(CreateMenuOption(qLabel, "menu_quality", ""))

    ' 2. Subtitulos
    options.push(CreateMenuOption("Subtitulos: " + GetCurrentSubtitleLabel(), "menu_subtitles", ""))

    ' 3. Pistas de Audio / Idioma
    currentAudio = GetCurrentAudioLabel()
    if currentAudio <> ""
        audioLabel = "Audio / Idioma: " + currentAudio
    else
        audioLabel = "Pistas de Audio / Idioma"
    end if
    options.push(CreateMenuOption(audioLabel, "menu_audio", ""))

    ' 4. Velocidad de Reproduccion
    speedVal = 1.0
    if m.top.hasField("playbackSpeed")
        speedVal = ValidFloat(m.top.playbackSpeed)
    end if
    if speedVal <= 0 or speedVal = 1.0
        speedLabel = "Velocidad: 1.0x (Normal)"
    else
        speedLabel = "Velocidad: " + Str(speedVal).Trim() + "x"
    end if
    options.push(CreateMenuOption(speedLabel, "menu_speed", ""))

    ' 5. Audio Auto-Doblado IA
    isDubbedDisabled = false
    if prefs <> invalid
        isDubbedDisabled = ValidBool(prefs["playback.disable_auto_dubbed"])
    end if
    if isDubbedDisabled
        dubLabel = "Auto-Doblado IA: Desactivado (Original)"
    else
        dubLabel = "Auto-Doblado IA: Activado"
    end if
    options.push(CreateMenuOption(dubLabel, "toggle_dubbed", ""))

    ' 6. SponsorBlock
    isSb = true
    if prefs <> invalid
        isSb = ValidBool(prefs["sponsorblock.enabled"])
    end if
    if isSb
        sbLabel = "SponsorBlock: Activado (Sin patrocinios)"
    else
        sbLabel = "SponsorBlock: Desactivado"
    end if
    options.push(CreateMenuOption(sbLabel, "toggle_sb", ""))

    PresentPlayerContextMenu("Ajustes de Reproduccion", options, false)
end function

function OnPlayerSettingsAction(action as string, value as dynamic) as void
    if action = "menu_quality"
        ShowQualitySubmenu()
    else if action = "menu_subtitles"
        ShowSubtitlesSubmenu()
    else if action = "menu_audio"
        ShowAudioSubmenu()
    else if action = "menu_speed"
        ShowSpeedSubmenu()
    else if action = "toggle_dubbed"
        ToggleAutoDubbed()
    else if action = "toggle_sb"
        ToggleSponsorBlock()
    else if action = "set_quality"
        ApplyPlayerQuality(value)
    else if action = "set_subtitle"
        ApplyPlayerSubtitle(value)
    else if action = "set_audio"
        ApplyPlayerAudio(value)
    else if action = "set_speed"
        ApplyPlayerSpeed(value)
    end if
end function

function ShowQualitySubmenu() as void
    prefs = m.top.preferences
    if prefs = invalid
        prefs = m.preferences
    end if
    currentQ = "auto"
    if prefs <> invalid
        qVal = ValidString(prefs["playback.preferred_quality"])
        if qVal <> ""
            currentQ = qVal
        end if
    end if

    qualities = [
        { label: "Automatica (Recomendada)", val: "auto" }
        { label: "1080p (Full HD)", val: "1080p" }
        { label: "720p (HD)", val: "720p" }
        { label: "480p (SD)", val: "480p" }
        { label: "360p", val: "360p" }
        { label: "240p", val: "240p" }
    ]
    options = []
    for each qItem in qualities
        prefix = ""
        if currentQ = qItem.val
            prefix = "* "
        end if
        options.push(CreateMenuOption(prefix + qItem.label, "set_quality", qItem.val))
    end for
    OpenPlayerSubmenu("Seleccionar Calidad", options)
end function

function ApplyPlayerQuality(quality as dynamic) as void
    qStr = ValidString(quality)
    if qStr = ""
        return
    end if
    prefs = m.top.preferences
    if prefs = invalid
        prefs = m.preferences
    end if
    if prefs <> invalid
        prefs["playback.preferred_quality"] = qStr
    end if
    if m.savedContentNode <> invalid
        currentPosition = Fix(m.top.position)
        m.savedContentNode.timestamp = currentPosition
        PlayWithContent(m.savedContentNode)
    end if
end function

function ShowSubtitlesSubmenu() as void
    options = [
        CreateMenuOption("Desactivar subtitulos", "set_subtitle", "Off")
    ]
    availableTracks = invalid
    if m.top.hasField("availableSubtitleTracks")
        availableTracks = m.top.availableSubtitleTracks
    end if
    if (not IsArray(availableTracks) or availableTracks.Count() = 0) and m.top.content <> invalid
        availableTracks = m.top.content.SubtitleTracks
    end if
    if IsArray(availableTracks) and availableTracks.Count() > 0
        for each track in availableTracks
            trackName = ValidString(track.TrackName)
            if trackName = ""
                trackName = ValidString(track.Language)
            end if
            desc = ValidString(track.Description)
            if desc = ""
                desc = ValidString(track.Language)
            end if
            if desc = ""
                desc = trackName
            end if
            if trackName <> ""
                options.push(CreateMenuOption(desc, "set_subtitle", trackName))
            end if
        end for
    else
        options.push(CreateMenuOption("Activar subtitulos (Automatico)", "set_subtitle", "auto"))
    end if
    OpenPlayerSubmenu("Subtitulos (CC)", options)
end function

function ApplyPlayerSubtitle(trackName as dynamic) as void
    tStr = ValidString(trackName)
    if tStr = "" or tStr = "Off"
        if m.top.hasField("globalCaptionMode")
            m.top.globalCaptionMode = "Off"
        end if
        if m.top.hasField("subtitleTrack")
            m.top.subtitleTrack = ""
        end if
    else if tStr = "auto"
        if m.top.hasField("globalCaptionMode")
            m.top.globalCaptionMode = "On"
        end if
        if m.top.hasField("availableSubtitleTracks") and IsArray(m.top.availableSubtitleTracks) and m.top.availableSubtitleTracks.Count() > 0
            firstTrack = ValidString(m.top.availableSubtitleTracks[0].TrackName)
            if firstTrack <> "" and m.top.hasField("subtitleTrack")
                m.top.subtitleTrack = firstTrack
            end if
        end if
    else
        if m.top.hasField("globalCaptionMode")
            m.top.globalCaptionMode = "On"
        end if
        if m.top.hasField("subtitleTrack")
            m.top.subtitleTrack = tStr
        end if
    end if
end function

function ShowAudioSubmenu() as void
    options = []
    availableTracks = invalid
    if m.top.hasField("availableAudioTracks")
        availableTracks = m.top.availableAudioTracks
    end if
    if IsArray(availableTracks) and availableTracks.Count() > 0
        for each track in availableTracks
            trackId = ValidString(track.Track)
            if trackId = ""
                trackId = ValidString(track.TrackName)
            end if
            desc = ValidString(track.Name)
            if desc = ""
                desc = ValidString(track.Description)
            end if
            if desc = ""
                desc = ValidString(track.Language)
            end if
            if desc = ""
                desc = "Pista " + trackId
            end if
            if trackId <> ""
                options.push(CreateMenuOption(desc, "set_audio", trackId))
            end if
        end for
    end if
    if options.Count() = 0
        options.push(CreateMenuOption("Audio Principal (Predeterminado)", "set_audio", "default"))
    end if
    OpenPlayerSubmenu("Pistas de Audio / Idioma", options)
end function

function ApplyPlayerAudio(trackName as dynamic) as void
    tStr = ValidString(trackName)
    if tStr <> "default" and tStr <> ""
        if m.top.hasField("audioTrack")
            m.top.audioTrack = tStr
        end if
    end if
end function

function ShowSpeedSubmenu() as void
    currentSpeed = 1.0
    if m.top.hasField("playbackSpeed")
        sv = ValidFloat(m.top.playbackSpeed)
        if sv > 0
            currentSpeed = sv
        end if
    end if
    speeds = [
        { label: "0.75x (Lento)", val: 0.75 }
        { label: "1.0x (Normal)", val: 1.0 }
        { label: "1.25x (Rapido)", val: 1.25 }
        { label: "1.5x (Muy Rapido)", val: 1.5 }
        { label: "2.0x (Doble velocidad)", val: 2.0 }
    ]
    options = []
    for each sItem in speeds
        prefix = ""
        if Abs(currentSpeed - sItem.val) < 0.01
            prefix = "* "
        end if
        options.push(CreateMenuOption(prefix + sItem.label, "set_speed", sItem.val))
    end for
    OpenPlayerSubmenu("Velocidad de Reproduccion", options)
end function

function ApplyPlayerSpeed(speed as dynamic) as void
    if not m.top.hasField("playbackSpeed")
        return
    end if
    sVal = ValidFloat(speed)
    if sVal <= 0
        return
    end if
    didPause = false
    if m.top.state = "playing"
        m.top.control = "pause"
        didPause = true
    end if
    m.top.playbackSpeed = sVal
    if didPause
        m.top.control = "resume"
    end if
end function

function ToggleAutoDubbed() as void
    prefs = m.top.preferences
    if prefs = invalid
        prefs = m.preferences
    end if
    if prefs <> invalid
        newVal = not ValidBool(prefs["playback.disable_auto_dubbed"])
        prefs["playback.disable_auto_dubbed"] = newVal
    end if
    if m.savedContentNode <> invalid
        currentPosition = Fix(m.top.position)
        m.savedContentNode.timestamp = currentPosition
        PlayWithContent(m.savedContentNode)
    end if
end function

function ToggleSponsorBlock() as void
    prefs = m.top.preferences
    if prefs = invalid
        prefs = m.preferences
    end if
    if prefs <> invalid
        newVal = not ValidBool(prefs["sponsorblock.enabled"])
        prefs["sponsorblock.enabled"] = newVal
    end if
end function

function OpenPlayerSubmenu(title as string, options as object) as void
    PresentPlayerContextMenu(title, options, true)
end function
