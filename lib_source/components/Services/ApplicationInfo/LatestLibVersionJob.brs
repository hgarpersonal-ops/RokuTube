'import "pkg:/source/services/HttpClient.bs"
'import "pkg:/source/utils/CancellationUtils.bs"

function ExecuteJob() as void
    cancellation = JobGetCancellation()
    latest = GetLatestPlayletLibVersionFromGithubReleases(cancellation)
    JobSuccessData({
        latest: latest
    })
end function

function GetLatestPlayletLibVersionFromGithubReleases(cancellation as dynamic) as string
    appInfo = CreateObject("roAppInfo")
    otaRepo = appInfo.GetValue("rokutube_ota_repo")
    if otaRepo = invalid or otaRepo.Trim() = "" or otaRepo.InStr("/") = -1
        return "N/A"
    end if
    url = "https://github.com/" + otaRepo.Trim() + "/releases/latest"
    response = HttpClient_Head(url).Cancellation(cancellation).Await()
    if response.StatusCode() = 200
        headers = response.Headers()
        if headers.location <> invalid
            regex = CreateObject("roRegex", "\/v?(\d+\.\d+\.\d+)", "")
            match = regex.match(headers.location)
            if match.Count() = 2
                return match[1]
            end if
        end if
    end if
    return "N/A"
end function