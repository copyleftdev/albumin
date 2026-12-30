#!/usr/bin/env bash
# Runs the real binary against real Git repositories in a temporary folder. Uses no network.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
export ALBUMIN_GIT_BASE="file://$work/hub" BLOOD_PKG_ALLOW_LOCAL=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_GLOBAL=/dev/null
T=0.0.28
(cd "$here" && blood build -o "$work/albumin" >/dev/null)
a="$work/albumin"
n=0; ok() { n=$((n+1)); echo "ok   $1"; }; die() { echo "FAIL $1"; exit 1; }
has() { grep -qF -- "$2" <<<"$1" || { echo "$1"; die "$3"; }; ok "$3"; }

# A stand-in for GitHub's API: `gh api repos/OWNER/REPO --jq .id` prints the file ids/OWNER/REPO.
mkdir -p "$work/bin" "$work/ids/demo"
# A repository search prints the file ids/topic.
printf '#!/bin/sh\ncase "$*" in *search/repositories*) exec cat "%s/ids/topic";; esac\n[ "$1" = api ] && exec cat "%s/ids/${2#repos/}"\nexit 1\n' "$work" "$work" > "$work/bin/gh"; chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"
echo 101 > "$work/ids/demo/clean"; echo 102 > "$work/ids/demo/net"

# release REPO NAME VERSION CAPS: commits a package and tags it
release() {
  local d="$work/hub/$1"; mkdir -p "$d"; [ -d "$d/.git" ] || git init -q -b main "$d"
  printf 'Package {\n    name: "%s"\n    version: "%s"\n    caps: [%s]\n}\n' "$2" "$3" "$4" > "$d/package.blood"
  printf 'namespace %s\npub fn one() -> u64 { 1 }\ntest "one" { assert one() == 1 }\n' "$2" > "$d/$2.blood"
  printf '{"name": "%s", "category": "demo"}\n' "$2" > "$d/.albumin"
  git -C "$d" add -A; git -C "$d" commit -qm "$3"; git -C "$d" tag "v$3"
}
# results VERDICT: turns the current plan into GitHub-style job records
results() {
  "$a" plan $T | jq -c --arg v "$1" '.include[] | {name: .job, html_url: "log", steps: [{name: "Crossmatch", conclusion: $v}]}' > "$work/jobs"
}
backdate() { sed -i 's/"pinned_at": [0-9]*/"pinned_at": 1/' index/*/*.json; git commit -qam "test: end the wait"; git push -q; }

release demo/clean clean 1.0.0 ""
release demo/net net 1.0.0 ".Net"
git init -q --bare -b main "$work/registry.git"
git clone -q "$work/registry.git" "$work/one" 2>/dev/null; cd "$work/one"
printf '.cache/\n' > .gitignore; "$a" add demo/clean >/dev/null; "$a" add demo/net >/dev/null
git add -A; git commit -qm init; git push -q -u origin main
git clone -q "$work/registry.git" "$work/two"

out=$("$a" pin --push); has "$out" "pinned demo/net 1.0.0" "pins new tags and pushes"
has "$(jq -c '.releases[0].permissions' index/demo/net.json)" '["Net"]' "reads permissions with Blood's own report"
results success; "$a" settle $T "$work/jobs" --push >/dev/null
has "$("$a" status demo/clean)" "can be listed in 72 h" "a tested release waits"
backdate; : > "$work/none"
out=$("$a" settle $T "$work/none" --push); has "$out" "listed demo/clean 1.0.0" "lists after the wait"
grep -q net <<<"$out" && die "listed an unapproved permission"
has "$("$a" status demo/net)" "needs review: adds Net" "a permission waits for a person"

# The author moves the tag after the pin.
old=$(git -C "$work/hub/demo/net" rev-parse v1.0.0)
echo "// changed" >> "$work/hub/demo/net/net.blood"; git -C "$work/hub/demo/net" commit -qam moved; git -C "$work/hub/demo/net" tag -f v1.0.0 >/dev/null
new=$(git -C "$work/hub/demo/net" rev-parse v1.0.0)
has "$("$a" pin)" "nothing to do" "a moved tag changes nothing"
has "$("$a" approve demo/net 1.0.0 "$new" 2>&1 || true)" "is pinned to $old" "approving the moved tag is refused"
"$a" approve demo/net 1.0.0 "$old"; git commit -qam approve; git push -q
has "$("$a" settle $T "$work/none" --push)" "listed demo/net 1.0.0" "lists the approved commit"
has "$(cat PACKAGES.md)" "github:demo/net@$old" "the install line is fixed to the tested commit"

# Race: someone yanks demo/clean just before this job's push that would list 1.1.0.
release demo/clean clean 1.1.0 ""; release demo/net net 1.1.0 ".Net"
"$a" pin --push >/dev/null; results success; backdate
cat > .git/hooks/pre-push <<HOOK
#!/bin/sh
rm -f "$work/one/.git/hooks/pre-push"
unset GIT_DIR; cd "$work/two" && git pull -q && "$a" yank demo/clean 1.1.0 && git commit -qam yank && git push -q
HOOK
chmod +x .git/hooks/pre-push
out=$("$a" settle $T "$work/jobs" --push 2>&1)
has "$out" "push rejected, starting again" "a job that loses a race starts again"
grep -q "listed demo/clean 1.1.0" <<<"$out" && die "listed a release yanked during the race"
has "$out" "listed demo/net 1.1.0" "and decides from the new index"
has "$(jq -c '.releases[1] | [.yanked, .listing]' index/demo/clean.json)" '[true,null]' "the yank survives"
[ "$(git rev-parse HEAD)" = "$(git -C "$work/registry.git" rev-parse main)" ] || die "not pushed"

# demo/net is deleted and a stranger registers the same name.
rm -rf "$work/hub/demo/net"; echo 999 > "$work/ids/demo/net"; release demo/net net 2.0.0 ".Net"
out=$("$a" pin --push 2>&1); has "$out" "now belongs to another repository" "a stranger with the same name gets nothing pinned"
grep -q "pinned demo/net 2.0.0" <<<"$out" && die "pinned a stranger's release"
rm "$work/ids/demo/clean"; release demo/clean clean 1.2.0 ""
out=$("$a" pin --push 2>&1); grep -q "pinned demo/clean" <<<"$out" && die "pinned without an ID check"
has "$out" "skipped demo/clean" "nothing is pinned when the ID cannot be checked"

release demo/clean clean 1.3.0 ".Net, .Fs"
has "$("$a" preview demo/clean "$(git -C "$work/hub/demo/clean" rev-parse HEAD)")" "- Adds Fs (files), Net (the network) since 1.2.0." "preview tells the author what a release adds"

# Found by topic: a package, a repository without .albumin, and demo/clean again under a new name.
release demo/found found 1.0.0 ""; release demo/quiet quiet 1.0.0 ""; cp -r "$work/hub/demo/clean" "$work/hub/demo/renamed"
git -C "$work/hub/demo/quiet" rm -q .albumin; git -C "$work/hub/demo/quiet" commit -qm "no consent"
echo 101 > "$work/ids/demo/clean"; echo 101 > "$work/ids/demo/renamed"; echo 103 > "$work/ids/demo/found"; echo 104 > "$work/ids/demo/quiet"
printf 'demo/%s\n' clean found quiet renamed > "$work/ids/topic"
out=$("$a" discover --push 2>&1); has "$out" "added demo/found" "discover adds a package with the topic"
[ -e index/demo/quiet.json ] && die "added without consent"; has "$out" "skipped demo/quiet" "the topic alone is not consent"
has "$out" "already in the index as demo/clean" "a renamed repository is not added twice"

has "$("$a" verify HEAD~2)" "ok: 3 packages" "verify accepts the history"
sed -i 's/"yanked": true/"yanked": false/' index/demo/clean.json
has "$("$a" verify HEAD 2>&1 || true)" "yank undone" "verify rejects a hand edit"
echo "// local" >> .gitignore
has "$("$a" pin --push 2>&1 || true)" "without local changes" "--push refuses a dirty checkout"
echo "$n checks passed"
