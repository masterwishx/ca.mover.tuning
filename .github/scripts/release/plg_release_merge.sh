#!/usr/bin/env bash
# Sourced, not executed. Merges another ref into HEAD between the channel branches; its files go in the caller's $SCRATCH.

# $1 = ref to merge, $2 = HEAD's channel, $3 = optional commit whose resolutions are reused (plg_take_resolution).
# The .plg merges 3 ways (HEAD keeps version, md5, pluginURL), CHANGES renders for $2, the changelog gains $1's releases.
plg_merge() {
  local from=$1 channel=$2 resolved=${3:-} base="${SCRATCH:?}/base.plg" ours="$SCRATCH/ours.plg" theirs="$SCRATCH/theirs.plg"
  local theirs_cl="$SCRATCH/theirs-changelog.md" conflicted f
  git show "$(git merge-base HEAD "$from"):$PLG" > "$base"
  git show "HEAD:$PLG" > "$ours"
  git show "$from:$PLG" > "$theirs"
  git show "$from:$CHANGELOG" > "$theirs_cl"
  if ! git merge --no-ff --no-commit "$from" >/dev/null; then
    # a refused merge (an untracked file in the way) leaves no MERGE_HEAD and nothing unmerged to resolve
    git rev-parse -q --verify MERGE_HEAD >/dev/null || { echo "::error::could not merge $from"; return 1; }
    mapfile -d '' -t conflicted < <(git diff -z --name-only --diff-filter=U)
    for f in "${conflicted[@]}"; do
      case "$f" in
        "$PLG"|"$CHANGELOG") ;;
        *) [ -n "$resolved" ] && plg_take_resolution "$f" "$from" "$resolved" && continue
           echo "::error::merge conflict in $f — merge $from into $(git rev-parse --abbrev-ref HEAD) by hand (RELEASING.md)"
           return 1 ;;
      esac
    done
  fi
  $PLGR merge-manifest --base "$base" --ours "$ours" --theirs "$theirs" --out "$PLG"
  git show "HEAD:$CHANGELOG" > "$CHANGELOG"
  $PLGR merge-changelog --ours "$CHANGELOG" --theirs "$theirs_cl" --out "$CHANGELOG"
  $PLGR render --plg "$PLG" --changelog "$CHANGELOG" --channel "$channel"
  git add "$PLG" "$CHANGELOG"
}

# Takes conflicted $1 from $3 when $3 already merged the versions of $1 that HEAD and $2 hold now.
# Called in a && list, so set -e is off here: each step's failure is returned.
plg_take_resolution() {
  local f=$1 tip=$3 side mb
  for side in HEAD "$2"; do
    mb=$(git merge-base "$tip" "$side") || return 1
    [ "$(git rev-parse -q --verify "$mb:$f")" = "$(git rev-parse -q --verify "$side:$f")" ] || return 1
  done
  if git cat-file -e "$tip:$f" 2>/dev/null; then git checkout -q "$tip" -- "$f"; else git rm -q -- "$f"; fi || return 1
  echo "::notice::$f: conflict resolved as on $tip"
}
