'import "pkg:/source/utils/Types.bs"
' Renders purely from `mode`:
'   none      -> hidden, spinner stopped.
'   loading   -> title/secondary-title overlay + spinner (first load).
'   buffering -> spinner alone (mid-stream rebuffer).


function Init()
    m.loadingGroup = m.top.findNode("loadingTitleArea")
    m.spinner = m.top.findNode("spinner")
    
    if m.spinner <> invalid and m.spinner.poster <> invalid
        m.spinner.poster.blendColor = "#E50914FF"
        m.spinner.poster.width = 80
        m.spinner.poster.height = 80
    end if
    m.top.ObserveField("mode", FuncName(OnMode))
    OnMode()
end function

function OnMode() as void
    mode = m.top.mode
    if mode = 1
        m.loadingGroup.visible = true
        ShowSpinner(true)
    else if mode = 2
        m.loadingGroup.visible = false
        ShowSpinner(true)
    else
        m.loadingGroup.visible = false
        ShowSpinner(false)
    end if
end function

function ShowSpinner(on as boolean) as void
    m.spinner.visible = on
    if on
        m.spinner.control = "start"
    else
        m.spinner.control = "stop"
    end if
end function