'import "pkg:/components/Services/ApplicationInfo/LibManifestUtils.bs"



function Init()
    m.top.text = GetAppVersion()
end function

' TODO:P2: refactor and move to appropriate place, reuse with web app
function GetAppVersion() as string
    version = "v" + LibManifestUtils_GetLibVersion()
    roAppInfo = CreateObject("roAppInfo")
    appId = roAppInfo.GetID()
    if appId = "dev"
        version += "-dev"
    end if
    scene = m.top.getScene()
    if scene.playletLibLoadedUrl <> invalid
        libUrlType = scene.playletLibLoadedUrl.type
        if libUrlType = "ota-github"
            version += "-ota"
        end if
    end if
    return version
end function