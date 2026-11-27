'import "pkg:/source/utils/Types.bs"

function Init()
    InitializeBindings() ' auto-generated!
    
    m.displayNames = [
        {
            key: "app_version"
            displayText: "RokuTube App Version"
        }
        {
            key: "lib_version"
            displayText: "RokuTube Library Version"
        }
        {
            key: "lib_version_latest"
            displayText: "RokuTube Library Latest Version"
        }
        {
            key: "lib_url"
            displayText: "RokuTube Library URL"
        }
        {
            key: "lib_url_type"
            displayText: "RokuTube Library URL Type"
        }
        {
            key: "app_git_commit_hash"
            displayText: "RokuTube App Git Commit Hash"
        }
        {
            key: "lib_git_commit_hash"
            displayText: "RokuTube Library Git Commit Hash"
        }
        {
            key: "id"
            displayText: "App ID"
        }
    ]
    m.keyValueList = m.top.findNode("KeyValueListContent")
end function

function OnNodeReady()
    m.appInfo = m.applicationInfo.callfunc("GetAppInfo", invalid)
    UpdateKeyValueList()
    if m.appInfo.lib_version_latest = "N/A"
        m.applicationInfo.ObserveFieldScoped("lib_version_latest", FuncName(OnAppInfoChanged))
    end if
end function

function OnAppInfoChanged()
    m.appInfo["lib_version_latest"] = m.applicationInfo.lib_version_latest
    UpdateKeyValueList()
end function

function UpdateKeyValueList()
    while m.keyValueList.getChildCount() > 0
        m.keyValueList.removeChildIndex(0)
    end while
    creditLines = [
        "RokuTube by wastrike (Sin Anuncios)"
        "Basado en Playlet - Copyright (C) 2025 Brahim Hadriche"
        "Proyecto original: https://github.com/iBicha/playlet"
        "Licencia: GNU Affero General Public License v3.0 (AGPL-3.0)"
        "OTA Repo: https://github.com/hgarpersonal-ops/RokuTube"
    ]
    for each line in creditLines
        node = m.keyValueList.createChild("ContentNode")
        node.title = line
    end for
    for each item in m.displayNames
        value = (bslib_toString(item.displayText) + ": " + bslib_toString(m.appInfo[item.key]))
        contentNode = m.keyValueList.createChild("ContentNode")
        contentNode.title = value
    end for
end function