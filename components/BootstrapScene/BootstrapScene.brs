'import "LoadingMessages.bs"
'import "pkg:/source/Dialog.bs"
'import "pkg:/source/Logger.bs"
'import "pkg:/source/Manifest.bs"
'import "pkg:/source/Registry.bs"

function Init() as void
    m.scene = m.top.getScene()
    m.top.backgroundColor = "#060708FF"
    m.top.backgroundURI = ""
    m.loadingIndicator = m.top.findNode("LoadingIndicator")
    m.global.addFields({
        loadingIndicator: m.loadingIndicator
    })
    m.splashBg = m.top.findNode("SplashBackground")
    m.introVideo = m.top.findNode("IntroVideo")
    m.libReady = false
    m.introFinished = false

    m.playletLibUrls = GetPlayletLibUrls()
    m.playletLibUrlIndex = 0
    LoadPlayletLib()

    StartIntroVideo()
end function

function StartIntroVideo() as void
    if m.introVideo = invalid
        m.introFinished = true
        return
    end if

    videoContent = CreateObject("roSGNode", "ContentNode")
    videoContent.url = "pkg:/videos/intro.mp4"
    videoContent.streamFormat = "mp4"

    m.introVideo.content = videoContent
    m.introVideo.observeField("state", "OnIntroVideoStateChanged")
    m.introVideo.visible = true
    m.introVideo.control = "play"
    m.introVideo.setFocus(true)
end function

function OnIntroVideoStateChanged(event as object) as void
    state = event.getData()
    if state = "finished" or state = "error"
        FinishIntro()
    end if
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if press
        if not m.introFinished
            FinishIntro()
            return true
        end if
    end if
    return false
end function

function FinishIntro() as void
    if m.introFinished
        return
    end if
    m.introFinished = true

    if m.introVideo <> invalid
        m.introVideo.control = "stop"
        m.introVideo.visible = false
        m.introVideo.unobserveField("state")
    end if

    if m.libReady
        TransitionToMainScene()
    else
        if m.loadingIndicator <> invalid
            m.loadingIndicator.visible = true
            m.loadingIndicator.message = GetLoadingMessage()
        end if
    end if
end function

function GetPlayletLibUrls() as object
    urls = []
    savedUrls = Registry_GetPlayletLibUrlsFromRegistry()
    if savedUrls <> invalid and savedUrls.Count() > 0
        m.shouldClearRegistryOnLoadFail = true
        urls.Append(savedUrls)
    end if

    otaRepo = Manifest_ReadValue("rokutube_ota_repo")
    if otaRepo <> invalid
        otaRepo = otaRepo.Trim()
        if otaRepo <> "" and otaRepo.InStr("/") > 0 and otaRepo <> "USUARIO/REPOSITORIO"
            urls.Push({
                type: "ota-github"
                link: "https://github.com/" + otaRepo + "/releases/latest/download/playlet-lib.zip"
            })
        end if
    end if

    embeddedUrl = Manifest_ReadValue("playlet_lib_zip_embedded_url")
    if embeddedUrl = invalid or embeddedUrl = ""
        embeddedUrl = "pkg:/lib/playlet-lib.zip"
    end if
    urls.Push({
        type: "embedded-zip"
        link: embeddedUrl
    })
    return urls
end function

function LoadPlayletLib() as void
    RemoveComponentLibrary()
    if m.playletLibUrlIndex >= m.playletLibUrls.Count()
        m.loadingIndicator.visible = false
        if m.shouldClearRegistryOnLoadFail = true
            Registry_DeleteKey("playlet_lib_urls", "Playlet")
        end if
        ShowPlayletLibLoadErrorDialog()
        return
    end if
    uri = m.playletLibUrls[m.playletLibUrlIndex].link
    LoadComponentLibrary(uri)
end function

function OnLoadStatusChanged() as void
    libUrl = m.playletLibUrls[m.playletLibUrlIndex]
    if m.lib.loadStatus = "ready"
        RemoveComponentLibrary()
        Logger_Log(("Playlet lib loaded from " + bslib_toString(libUrl.link) + " in " + bslib_toString(m.timer.TotalMilliseconds()) + " ms"))
        m.timer = invalid
        m.scene.playletLibLoadedUrl = libUrl
        m.libReady = true

        if m.introFinished
            TransitionToMainScene()
        end if
        return
    end if
    if m.lib.loadStatus = "failed"
        Logger_Log(("Playlet lib failed to load from " + bslib_toString(libUrl.link) + " in " + bslib_toString(m.timer.TotalMilliseconds()) + " ms"))
        m.playletLibUrlIndex += 1
        LoadPlayletLib()
    end if
end function

function TransitionToMainScene() as void
    if m.splashBg <> invalid
        m.splashBg.visible = false
    end if
    if m.loadingIndicator <> invalid
        m.loadingIndicator.visible = false
    end if

    container = m.scene.findNode("MainSceneContainer")
    container.createChild("PlayletLib:MainScene")
    m.scene.libSceneCreated = true
end function

function CreateInputTransportEventsHandler(_unused as dynamic) as object
    return CreateObject("roSGNode", "PlayletLib:InputTransportEventsHandler")
end function

function RemoveComponentLibrary() as void
    if m.lib = invalid
        return
    end if
    m.lib.unobserveField("loadStatus")
    m.scene.removeChild(m.lib)
    m.lib = invalid
end function

function LoadComponentLibrary(uri as string)
    m.timer = CreateObject("roTimespan")
    m.timer.mark()
    m.lib = m.scene.createChild("ComponentLibrary")
    ' bs:disable-next-line NO_OBSERVE_STRING_CALLBACK
    m.lib.observeField("loadStatus", "OnLoadStatusChanged")
    Logger_Log(("Loading Playlet lib from " + bslib_toString(uri)))
    m.lib.uri = uri
end function

function ShowPlayletLibLoadErrorDialog()
    message = [
        "Could not load RokuTube component library from any of the following urls:"
    ]
    bulletText = []
    for each url in m.playletLibUrls
        bulletText.push("[" + url.type + "] " + url.link)
    end for
    bottomText = [
        "Por favor reinicie RokuTube."
        "Si el problema persiste, intente de nuevo."
    ]
    DialogShowError(message, bulletText, bottomText)
end function