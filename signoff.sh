#!/bin/sh
set -eu
cd "$(dirname "$0")"

target="${1:-all}"
case "$target" in
    all|mac|windows) ;;
    *)
        echo "Usage: sh signoff.sh [all|mac|windows]" >&2
        exit 64
        ;;
esac

dry_run="${SIGNOFF_DRY_RUN:-0}"
expected_login="kevin-courbet"

fail() {
    printf 'signoff failed: %s\n' "$1" >&2
    exit 1
}

[ -z "$(git status --porcelain)" ] || fail "working tree has uncommitted changes"
branch=$(git symbolic-ref --quiet --short HEAD) || fail "HEAD is detached"
sha=$(git rev-parse HEAD)

if [ "$dry_run" != "1" ]; then
    upstream=$(git rev-parse --abbrev-ref '@{push}' 2>/dev/null) || fail "branch $branch has no push upstream"
    [ "$upstream" = "origin/$branch" ] || fail "push upstream is $upstream, expected origin/$branch"
    git fetch origin "+refs/heads/$branch:refs/remotes/origin/$branch"
    remote_sha=$(git rev-parse "refs/remotes/origin/$branch")
    [ "$sha" = "$remote_sha" ] || fail "HEAD ($sha) is not pushed to origin/$branch ($remote_sha)"
    login=$(gh api user --jq .login) || fail "gh authentication check failed"
    [ "$login" = "$expected_login" ] || fail "gh active account is $login, expected $expected_login"
fi

post_signoff() {
    context="$1"
    [ "$(git rev-parse HEAD)" = "$sha" ] || fail "HEAD changed during validation"
    [ -z "$(git status --porcelain)" ] || fail "working tree became dirty during validation"
    if [ "$dry_run" = "1" ]; then
        printf 'SIGNOFF_DRY_RUN=1: validated %s for signoff/%s (status not posted).\n' "$sha" "$context"
        return 0
    fi
    gh signoff create "$context"
}

run_mac() {
    if [ "$(uname -s)" = "Darwin" ]; then
        stage=$(mktemp -d)
        trap 'rm -rf "$stage"' EXIT
        git archive "$sha" | tar -x -C "$stage"
        (cd "$stage" && sh package.sh)
        rm -rf "$stage"
        trap - EXIT
    else
        git archive "$sha" | ssh -o BatchMode=yes -o ConnectTimeout=10 mac \
            "/bin/sh -c 'stage=\$(mktemp -d); trap \"rm -rf \$stage\" EXIT; tar -x -C \"\$stage\" && cd \"\$stage\" && PATH=\"\$HOME/.blood/bin:\$PATH\" sh package.sh'"
    fi
    post_signoff mac
}

run_windows() {
    if command -v pwsh.exe >/dev/null 2>&1; then
        ps=pwsh.exe
    elif command -v powershell.exe >/dev/null 2>&1; then
        ps=powershell.exe
    else
        fail "Windows PowerShell is unavailable on this host"
    fi
    win_temp=$(cd /mnt/c && "$ps" -NoProfile -Command '[System.IO.Path]::GetTempPath()' </dev/null | tr -d '\r\n')
    [ -n "$win_temp" ] || fail "could not resolve Windows temp directory"
    wsl_temp=$(wslpath -u "$win_temp")
    stage=$(mktemp -d "$wsl_temp/keyremap-signoff.XXXXXX")
    win_stage=$(wslpath -w "$stage")
    git archive "$sha" | tar -x -C "$stage"
    rc=0
    (cd /mnt/c && "$ps" -NoProfile -ExecutionPolicy Bypass -File "$win_stage\\package-windows.ps1" </dev/null) || rc=$?
    rm -rf "$stage"
    [ "$rc" -eq 0 ] || fail "Windows packaging failed ($rc)"
    post_signoff windows
}

case "$target" in
    mac) run_mac ;;
    windows) run_windows ;;
    all)
        run_mac
        run_windows
        ;;
esac
