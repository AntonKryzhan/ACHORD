# Explicit, non-destructive first publication. Run from the extracted source tree.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$repo = 'AntonKryzhan/ACHORD'
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid version.' }
$tag = "v$version"
$git = (Get-Command git.exe -CommandType Application -ErrorAction Stop).Source
$gh = (Get-Command gh.exe -CommandType Application -ErrorAction Stop).Source
function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}
Push-Location $root
try {
    Invoke-Checked $gh @('auth','status','--hostname','github.com')
    $login = (& $gh api user --jq '.login' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $login -ine 'AntonKryzhan') { throw "Authenticate with the AntonKryzhan GitHub account first. Current: $login" }
    $userId = (& $gh api user --jq '.id' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $userId -notmatch '^\d+$') { throw 'Cannot determine GitHub noreply identity.' }
    $email = "$userId+$login@users.noreply.github.com"
    # Never commit the contents of an unrelated parent repository.
    if (-not (Test-Path -LiteralPath '.git')) { Invoke-Checked $git @('init','-b','main') }
    $top = (& $git rev-parse --show-toplevel | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or (Resolve-Path $top).Path -ne (Resolve-Path $root).Path) { throw 'Wrong Git working tree.' }
    $branch = (& $git branch --show-current | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $branch -ne 'main') { throw 'The first publication must be on main.' }
    # Check an existing remote before staging/committing anything.
    $remotes = @(& $git remote)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect git remotes.' }
    if ($remotes -contains 'origin') {
        $origin = (& $git remote get-url origin | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $origin -notin @("https://github.com/$repo.git","https://github.com/$repo","git@github.com:$repo.git")) { throw "Unexpected origin: $origin" }
    }
    Invoke-Checked $git @('add','--all')
    & $git diff --cached --quiet
    if ($LASTEXITCODE -eq 1) {
        Invoke-Checked $git @('-c','user.name=Anton Kryzhan','-c',"user.email=$email",'commit','-m',"ACHORD $tag - initial public source and Windows release workflow")
    } elseif ($LASTEXITCODE -ne 0) { throw 'Cannot inspect staged changes.' }
    $head = (& $git rev-parse HEAD | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40,64}$') { throw 'No source commit.' }
    Invoke-Checked $gh @('auth','setup-git')
    & $gh repo view $repo --json nameWithOwner -q '.nameWithOwner' | Out-Null
    $exists = $LASTEXITCODE -eq 0
    if (-not $exists) {
        if ($remotes -contains 'origin') { throw 'Origin exists but GitHub repository is not accessible; check credentials.' }
        Invoke-Checked $gh @('repo','create',$repo,'--public','--description','ACHORD — native DLM stereo DSP / VST3 audio processor','--source','.','--remote','origin','--push')
    } else {
        $refs = @(& $git ls-remote --heads --tags "https://github.com/$repo.git")
        if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect existing repository.' }
        if ($refs.Count -gt 0 -and -not ($refs -contains "$head`trefs/heads/main")) {
            throw 'The existing ACHORD repository has different history. No force-push will be performed.'
        }
        if ($remotes -notcontains 'origin') { Invoke-Checked $git @('remote','add','origin',"https://github.com/$repo.git") }
        Invoke-Checked $git @('push','-u','origin','main')
    }
    $localTags = @(& $git tag --list $tag)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect tags.' }
    if ($localTags -contains $tag) {
        $tagHead = (& $git rev-list -n 1 $tag | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $tagHead -ne $head) { throw 'Existing local tag points to a different commit.' }
    } else { Invoke-Checked $git @('tag',$tag) }
    Invoke-Checked $git @('push','origin',"refs/tags/$tag")
    Write-Host "Source published: https://github.com/$repo"
    Write-Host "Build/release workflow: https://github.com/$repo/actions"
    Write-Host "The release is created only after Windows compilation and the GUI/ABI tests pass."
} finally { Pop-Location }
