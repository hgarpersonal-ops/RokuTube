'import "pkg:/components/JobSystem/Jobs.bs"
'import "pkg:/components/JobSystem/JobSystem.bs"
'import "pkg:/components/Services/SponsorBlock/Notifications/SponsorBlockNotificationUtils.bs"
'import "pkg:/components/Services/SponsorBlock/SponsorBlockTimeline.bs"
'import "pkg:/components/VideoPlayer/SponsorBlockSegmentAction.bs"
'import "pkg:/source/utils/Logging.bs"
'import "pkg:/source/utils/Types.bs"
' SponsorBlock brain for the video player: gate the fetch, store segments, drive auto/manual skips + the
' chapter label, and report skipped segments to the SponsorBlock service. The fetched segments stay in this
' instance (never copied onto a node field). The coordinator owns the segments-job callback and applies the
' seeks this returns.
' Bar fill tint (semi-transparent black over the red fill) pushed onto the trickplay bar when segments arrive.

' OnPosition/TrySkip return a seek target (ms), or one of these.

' the segment runs to the video end: finish playback instead of seeking.

' Video.seek and Video.position are single-precision: on a long video the tick echoing a seek target can read
' a few ms past it.

function __SponsorBlockController_Controller_method_new(deps as object)
    m.jobQueue = invalid
    m.preferences = invalid
    m.notifications = invalid
    m.top = invalid
    m.segments = invalid
    m.timeline = invalid
    m.enabled = false
    m.manualSkipIndex = -1
    m.dismissedIndex = -1
    m.quietUntilMs = -1
    m.reportedSegmentIds = {}
    m.jobQueue = deps.jobQueue
    m.preferences = deps.preferences
    m.notifications = deps.notifications
    m.top = deps.top
end function
function __SponsorBlockController_Controller_method_OnContentReady(metadata as object, isLive as boolean) as object
    m.enabled = false
    if isLive
        return invalid
    end if
    if m.preferences = invalid or m.preferences["sponsorblock.enabled"] <> true
        return invalid
    end if
    if not IsAssociativeArray(metadata)
        return invalid
    end if
    m.enabled = true
    return {
        videoId: metadata.videoId
        lengthSeconds: metadata.lengthSeconds
        showNotifications: m.preferences["sponsorblock.show_notifications"]
        categories: m.preferences["sponsorblock.categories"]
    }
end function
function __SponsorBlockController_Controller_method_OnSegmentsJobDone(event as object) as void
    info = event.getInfo()
    if not info.success
        return
    end if
    segments = info.data.skipSegments
    if segments = invalid or segments.Count() = 0
        return
    end if
    m.segments = segments
    m.timeline = info.data.timeline
    
end function
function __SponsorBlockController_Controller_method_OnPosition(positionMs as integer) as integer
    if not m.enabled or m.segments = invalid
        return (-1)
    end if
    if m.quietUntilMs >= 0
        
        if positionMs <= m.quietUntilMs + 100
            return (-1)
        end if
        m.quietUntilMs = -1
    end if
    positionS = positionMs / 1000.0
    if m.dismissedIndex <> -1
        dismissed = m.segments[m.dismissedIndex]
        if positionS < dismissed.start or positionS > dismissed.end
            m.dismissedIndex = -1
        end if
    end if
    index = SponsorBlock_FindTimelineSegmentIndex(m.timeline, positionS)
    segment = invalid
    targetMs = (-1)
    if index <> -1 and index <> m.dismissedIndex
        segment = m.segments[index]
        if SponsorBlock_IsSkippable(segment)
            targetMs = SponsorBlockController_SkipTargetMs(segment, positionS, m.Duration())
        end if
    end if
    if m.manualSkipIndex <> -1 and (targetMs = (-1) or m.manualSkipIndex <> index)
        m.WithdrawManual()
    end if
    if targetMs = (-1)
        return targetMs
    end if
    if segment.showNotification
        SponsorBlock_ShowNotifcation(m.notifications, segment)
    end if
    if segment.option = "manual_skip"
        m.manualSkipIndex = index
        return (-1)
    end if
    m.OnSkipped(segment, targetMs)
    return targetMs
end function
function __SponsorBlockController_Controller_method_OnSeek(seekMs as integer) as void
    if seekMs <> m.quietUntilMs
        m.quietUntilMs = -1
    end if
end function
function __SponsorBlockController_Controller_method_TrySkip(positionMs as integer) as integer
    index = m.manualSkipIndex
    m.manualSkipIndex = -1
    if not m.IsManualPromptShowing(index)
        return (-1)
    end if
    segment = m.segments[index]
    positionS = positionMs / 1000.0
    if positionS < segment.start or segment.end < positionS
        return (-1)
    end if
    targetMs = SponsorBlockController_SkipTargetMs(segment, positionS, m.Duration())
    SponsorBlock_RemoveNotifcation(m.notifications)
    if targetMs <> (-1)
        m.OnSkipped(segment, targetMs)
    end if
    return targetMs
end function
function __SponsorBlockController_Controller_method_DismissManual() as boolean
    index = m.manualSkipIndex
    if not m.IsManualPromptShowing(index)
        return false
    end if
    m.manualSkipIndex = -1
    m.dismissedIndex = index
    SponsorBlock_RemoveNotifcation(m.notifications)
    return true
end function
function __SponsorBlockController_Controller_method_OnSkipped(segment as object, targetMs as integer) as void
    if targetMs <> (-2)
        m.quietUntilMs = targetMs
    end if
    m.SendSegmentViewed(segment.UUID)
end function
function __SponsorBlockController_Controller_method_WithdrawManual() as void
    if m.IsManualPromptShowing(m.manualSkipIndex)
        SponsorBlock_RemoveNotifcation(m.notifications)
    end if
    m.manualSkipIndex = -1
end function
function __SponsorBlockController_Controller_method_IsManualPromptShowing(index as integer) as boolean
    if index = -1
        return false
    end if
    notification = SponsorBlock_GetCurrentNotification(m.notifications)
    return notification <> invalid and notification.segmentId = m.segments[index].UUID
end function
function __SponsorBlockController_Controller_method_ChapterTextForCursor(cursorMs as integer) as string
    if not m.enabled or m.segments = invalid
        return ""
    end if
    index = SponsorBlock_FindTimelineSegmentIndex(m.timeline, cursorMs / 1000.0)
    if index = -1
        return ""
    end if
    return ValidString(m.segments[index].title)
end function
function __SponsorBlockController_Controller_method_HasSegments() as boolean
    return m.enabled and m.segments <> invalid and m.segments.Count() > 0
end function
function __SponsorBlockController_Controller_method_SetVisible(visible as boolean) as void
    if m.notifications <> invalid
        SponsorBlock_SetVisible(m.notifications, visible)
    end if
end function
function __SponsorBlockController_Controller_method_Dispose() as void
    if m.notifications <> invalid
        SponsorBlock_RemoveNotifcation(m.notifications)
    end if
    m.top = invalid
    m.jobQueue = invalid
    m.preferences = invalid
    m.notifications = invalid
end function
function __SponsorBlockController_Controller_method_SendSegmentViewed(segmentId as string) as void
    if m.jobQueue = invalid or m.reportedSegmentIds.DoesExist(segmentId)
        return
    end if
    m.reportedSegmentIds[segmentId] = true
    JobSystem_QueueJob(m.jobQueue, "SponsorBlockSegmentViewedJob", {
        segmentId: segmentId
    })
end function
function __SponsorBlockController_Controller_method_Duration() as float
    if m.top <> invalid
        return m.top.duration
    end if
    return 0.0
end function
function __SponsorBlockController_Controller_builder()
    instance = {}
    ' deps the coordinator owns; top = the Video node (duration).
    ' segment state — stays here, never copied onto a field.
    ' the manual segment whose prompt is armed for the next OK (index into segments, -1 = none).
    ' the manual segment dismissed with Back (index into segments, -1 = none): its prompt stays down until the
    ' position leaves the segment's range.
    ' after a skip, no segment acts until the position passes this ms or the user seeks (-1 = none). Without
    ' accurate seek the player lands on the sync frame BEFORE the target — inside the skipped segment,
    ' before a short one's start, or in an earlier one — and re-arming there loops the skip.
    ' UUIDs already reported to the service: one report per segment per viewing.
    instance.new = __SponsorBlockController_Controller_method_new
    ' Content-job success: enable + return the SponsorBlockSegmentsJob input, or invalid. Gated on the
    ' pref + not-live + valid metadata.
    instance.OnContentReady = __SponsorBlockController_Controller_method_OnContentReady
    ' Store the segments.
    instance.OnSegmentsJobDone = __SponsorBlockController_Controller_method_OnSegmentsJobDone
    ' The real position (ms) while idle. Returns the auto-skip target (ms), FINISH_SENTINEL (segment at the
    ' video end), or NO_SKIP. A manual segment only shows the notification + arms it for the next OK
    ' (TrySkip), and withdraws it once OK can no longer skip. Reports the skip to the service on an actual
    ' auto-skip.
    instance.OnPosition = __SponsorBlockController_Controller_method_OnPosition
    ' The coordinator applied a seek. Any seek but our own skip wakes the segments a skip quieted.
    instance.OnSeek = __SponsorBlockController_Controller_method_OnSeek
    ' The OK routing calls this first. Returns the seek target (ms) for the armed manual segment if the
    ' position is still inside it (FINISH_SENTINEL at the video end), else NO_SKIP. Reports the skip on success.
    instance.TrySkip = __SponsorBlockController_Controller_method_TrySkip
    ' Back while the manual-skip notice is up: dismiss the notice without skipping (and without it
    ' re-arming until the position leaves the segment). Returns true if a notice was dismissed — the caller
    ' then swallows the Back instead of acting on the player.
    instance.DismissManual = __SponsorBlockController_Controller_method_DismissManual
    instance.OnSkipped = __SponsorBlockController_Controller_method_OnSkipped
    instance.WithdrawManual = __SponsorBlockController_Controller_method_WithdrawManual
    instance.IsManualPromptShowing = __SponsorBlockController_Controller_method_IsManualPromptShowing
    ' The chapter label text for a cursor (ms): the segment title inside a segment, else "".
    instance.ChapterTextForCursor = __SponsorBlockController_Controller_method_ChapterTextForCursor
    instance.HasSegments = __SponsorBlockController_Controller_method_HasSegments
    ' Show/hide the SponsorBlock notification overlay (hidden while the player is minimized).
    instance.SetVisible = __SponsorBlockController_Controller_method_SetVisible
    ' Take the notice down and drop every held node ref on close so the controller — and the player node it
    ' points at — can free.
    instance.Dispose = __SponsorBlockController_Controller_method_Dispose
    instance.SendSegmentViewed = __SponsorBlockController_Controller_method_SendSegmentViewed
    instance.Duration = __SponsorBlockController_Controller_method_Duration
    return instance
end function
function SponsorBlockController_Controller(deps as object)
    instance = __SponsorBlockController_Controller_builder()
    instance.new(deps)
    return instance
end function

' The seek decision for a segment at `positionS` (seconds): the target (ms), FINISH_SENTINEL (segment at the
' video end), or NO_SKIP (too short — a skip would just rebuffer). `duration` clamps a segment end past the
' video end.
function SponsorBlockController_SkipTargetMs(segment as object, positionS as dynamic, duration as dynamic) as integer
    segmentEnd = segment.end
    if duration > 0 and segmentEnd > duration
        segmentEnd = duration
    end if
    if Abs(segmentEnd - positionS) < 2
        return (-1)
    end if
    if duration > 0 and Abs(segmentEnd - duration) < 2
        return (-2)
    end if
    return Int(segmentEnd * 1000)
end function