#!/usr/bin/env bash
# Shared helpers for the universal LunarisOS A16 ROM builder.
# Sourced by workflow steps. Functions return non-zero on failure instead of exiting.

set -o pipefail

ROM_ROOT="${ROM_ROOT:-/home/runner/work/lunaris}"
ROM_DIR="${ROM_DIR:-$ROM_ROOT/lunaris}"
STAGE_DIR="${STAGE_DIR:-$ROM_ROOT/stage}"
CCACHE_DIR="${CCACHE_DIR:-/home/runner/.ccache}"
GHCR_IMAGE="${GHCR_IMAGE:-ghcr.io/izugoatmaker/lunaris-rom-cache}"
CACHE_KEY="${CACHE_KEY:-default}"
RELEASE_TAG="${RELEASE_TAG:-rom-cache-$CACHE_KEY}"
HF_REPO="${HF_REPO:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HF_PY="$SCRIPT_DIR/hf_cache.py"

LUNARIS_MANIFEST="${LUNARIS_MANIFEST:-https://github.com/Lunaris-AOSP/android}"
LUNARIS_BRANCH="${LUNARIS_BRANCH:-16.2}"

log() { echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*"; }

# --- Local manifest generation -------------------------------------------------
# A repo spec is "path|repo|branch". "repo" can be:
#   owner/repo                         (GitHub shorthand)
#   https://host/owner/repo[.git]      (any HTTPS git host)
#   git@host:owner/repo[.git]          (SSH-style URL converted to HTTPS)
#   https://host/owner/repo/tree/ref   (branch/tag taken from URL)
# A bare repo/link is also accepted when its name follows standard Android
# naming (android_device_*, android_vendor_*, android_hardware_*, android_kernel_*).
_MANIFEST_REMOTE_FETCHES=()
_MANIFEST_REMOTE_NAMES=()
_MANIFEST_REMOTE_XML=""
_MANIFEST_PROJECT_XML=""
_MANIFEST_PROJECT_ORDER=()
declare -A _MANIFEST_PROJECT_LINES=()

_manifest_trim() {
  printf '%s' "$1" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'
}

_manifest_add_project() {
  local path="$1" spec="$2" branch="${3:-}"
  [ -n "$path" ] && [ -n "$spec" ] || return 0

  # Strip URL query/fragment and trailing slashes.
  spec="${spec%%\?*}"
  spec="${spec%%#*}"
  spec="${spec%/}"

  local fetch name url_branch=""
  if [[ "$spec" =~ ^https?:// ]]; then
    local rest="${spec#*://}"
    local host="${rest%%/*}"
    local repo_path="${rest#*/}"
    repo_path="${repo_path%.git}"
    # Accept browser URLs like https://github.com/owner/repo/tree/branch
    # and GitLab URLs like https://gitlab.com/owner/repo/-/tree/branch.
    if [[ "$repo_path" =~ ^([^/]+/[^/]+)/-/tree/(.+)$ ]]; then
      repo_path="${BASH_REMATCH[1]}"
      url_branch="${BASH_REMATCH[2]}"
    elif [[ "$repo_path" =~ ^([^/]+/[^/]+)/(tree|blob)/(.+)$ ]]; then
      repo_path="${BASH_REMATCH[1]}"
      url_branch="${BASH_REMATCH[3]}"
    fi
    url_branch="${url_branch%/}"
    fetch="https://${host}/"
    name="$repo_path"
  elif [[ "$spec" =~ ^git@([^:]+):(.+)$ ]]; then
    fetch="https://${BASH_REMATCH[1]}/"
    name="${BASH_REMATCH[2]%.git}"
  else
    fetch="https://github.com/"
    name="${spec#https://github.com/}"
    name="${name%.git}"
  fi
  name="${name#/}"
  if [ -n "$url_branch" ]; then
    branch="$url_branch"
  fi
  [ -n "$branch" ] || branch="main"

  local i rname="" idx=-1
  for ((i = 0; i < ${#_MANIFEST_REMOTE_FETCHES[@]}; i++)); do
    if [ "${_MANIFEST_REMOTE_FETCHES[$i]}" = "$fetch" ]; then
      idx=$i
      break
    fi
  done
  if [ "$idx" -ge 0 ]; then
    rname="${_MANIFEST_REMOTE_NAMES[$idx]}"
  else
    rname="user_r${#_MANIFEST_REMOTE_NAMES[@]}"
    _MANIFEST_REMOTE_FETCHES+=("$fetch")
    _MANIFEST_REMOTE_NAMES+=("$rname")
    _MANIFEST_REMOTE_XML+="  <remote name=\"${rname}\" fetch=\"${fetch}\" sync-c=\"true\" />"$'\n'
  fi

  log "Manifest: ${path} <- ${name}@${branch} (${fetch})"
  if [ -z "${_MANIFEST_PROJECT_LINES[$path]+x}" ]; then
    _MANIFEST_PROJECT_ORDER+=("$path")
  fi
  _MANIFEST_PROJECT_LINES["$path"]="  <project path=\"${path}\" name=\"${name}\" revision=\"${branch}\" remote=\"${rname}\" />"
}

_manifest_repo_name() {
  local spec="$1"
  spec="${spec%%\?*}"
  spec="${spec%%#*}"
  spec="${spec%/}"
  local name=""
  if [[ "$spec" =~ ^https?:// ]]; then
    local rest="${spec#*://}"
    local repo_path="${rest#*/}"
    repo_path="${repo_path%.git}"
    if [[ "$repo_path" =~ ^([^/]+/[^/]+)/-/tree/(.+)$ ]]; then
      repo_path="${BASH_REMATCH[1]}"
    elif [[ "$repo_path" =~ ^([^/]+/[^/]+)/(tree|blob)/(.+)$ ]]; then
      repo_path="${BASH_REMATCH[1]}"
    fi
    name="${repo_path##*/}"
  elif [[ "$spec" =~ ^git@[^:]+:(.+)$ ]]; then
    name="${BASH_REMATCH[1]%.git}"
    name="${name##*/}"
  else
    name="${spec%.git}"
    name="${name##*/}"
  fi
  printf '%s' "$name"
}

_manifest_infer_path() {
  local repo_name
  repo_name="$(_manifest_repo_name "$1")"
  if [[ "$repo_name" =~ ^(android_)?device_([^_]+)_(.+)$ ]]; then
    printf 'device/%s/%s' "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"
  elif [[ "$repo_name" =~ ^(android_)?vendor_([^_]+)_(.+)$ ]]; then
    printf 'vendor/%s/%s' "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"
  elif [[ "$repo_name" =~ ^(android_)?vendor_([^_]+)$ ]]; then
    printf 'vendor/%s' "${BASH_REMATCH[2]}"
  elif [[ "$repo_name" =~ ^(android_)?hardware_([^_]+)_(.+)$ ]]; then
    local vendor="${BASH_REMATCH[2]}"
    local rest="${BASH_REMATCH[3]//_//}"
    printf 'hardware/%s/%s' "$vendor" "$rest"
  elif [[ "$repo_name" =~ ^(android_)?hardware_([^_]+)$ ]]; then
    printf 'hardware/%s' "${BASH_REMATCH[2]}"
  elif [[ "$repo_name" =~ ^(android_)?kernel_([^_]+)_(.+)$ ]]; then
    printf 'kernel/%s/%s' "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"
  elif [ "$repo_name" = "Erabous_Kernel" ]; then
    printf 'kernel/xiaomi/sm6250'
  else
    return 1
  fi
}

_manifest_add_spec() {
  local spec branch_override="${2:-}"
  spec="$(_manifest_trim "$1")"
  branch_override="$(_manifest_trim "$branch_override")"
  [ -n "$spec" ] || return 0
  local path repo branch
  if [[ "$spec" != *'|'* ]]; then
    if ! path="$(_manifest_infer_path "$spec")"; then
      log "Cannot infer path for '$spec'; use path|repo|branch"
      return 0
    fi
    repo="$spec"
    branch=""
  else
    IFS='|' read -r path repo branch <<< "$spec"
    path="$(_manifest_trim "${path:-}")"
    repo="$(_manifest_trim "${repo:-}")"
    branch="$(_manifest_trim "${branch:-}")"
  fi
  if [ -z "$path" ] || [ -z "$repo" ]; then
    log "Ignoring malformed repo spec (expected path|repo|branch): $spec"
    return 0
  fi
  if [ -n "$branch_override" ]; then
    branch="$branch_override"
  fi
  _manifest_add_project "$path" "$repo" "$branch"
}

write_local_manifest() {
  mkdir -p "$ROM_DIR/.repo/local_manifests" || return 1
  _MANIFEST_REMOTE_FETCHES=()
  _MANIFEST_REMOTE_NAMES=()
  _MANIFEST_REMOTE_XML=""
  _MANIFEST_PROJECT_XML=""
  _MANIFEST_PROJECT_ORDER=()
  _MANIFEST_PROJECT_LINES=()

  local list_file="${EXTRA_REPOS_FILE:-requirements.txt}"
  if [ -f "$list_file" ]; then
    log "Reading extra repos from $list_file"
    local line
    while IFS= read -r line || [ -n "$line" ]; do
      line="$(_manifest_trim "$line")"
      [ -n "$line" ] || continue
      [[ "$line" == \#* ]] && continue
      _manifest_add_spec "$line"
    done < <(tr ';' '\n' < "$list_file")
  fi

  _manifest_add_spec "${DEVICE_TREE:-}" "${DEVICE_BRANCH:-}"
  _manifest_add_spec "${VENDOR_TREE:-}" "${VENDOR_BRANCH:-}"
  _manifest_add_spec "${KERNEL_TREE:-}" "${KERNEL_BRANCH:-}"

  local project_path
  for project_path in "${_MANIFEST_PROJECT_ORDER[@]}"; do
    _MANIFEST_PROJECT_XML+="${_MANIFEST_PROJECT_LINES[$project_path]}"$'\n'
  done

  if [ -z "$_MANIFEST_PROJECT_XML" ]; then
    log "No repositories configured for local manifest"
    return 1
  fi

  cat > "$ROM_DIR/.repo/local_manifests/custom.xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
${_MANIFEST_REMOTE_XML}${_MANIFEST_PROJECT_XML}</manifest>
XML
}

# --- Repo sync -----------------------------------------------------------------
repo_sync_with_retry() {
  # Extra repo sync args may be passed (e.g. --force-sync).
  # android.googlesource.com rate-limits anonymous IPs (HTTP 429) during big syncs,
  # so retry with backoff and fewer parallel jobs each time.
  local jobs attempt delay
  jobs="$(nproc --all)"
  for attempt in 1 2 3 4 5 6; do
    if ( cd "$ROM_DIR" && repo sync -c -j"$jobs" --no-clone-bundle --no-tags "$@" ); then
      return 0
    fi
    if [ "$attempt" -ge 6 ]; then
      log "repo sync failed after $attempt attempts"
      return 1
    fi
    delay=$(( attempt * 30 ))
    log "repo sync failed (attempt $attempt); retrying in ${delay}s with -j$jobs"
    sleep "$delay"
    if [ "$jobs" -gt 4 ]; then
      jobs=$(( jobs / 2 ))
      [ "$jobs" -ge 4 ] || jobs=4
    fi
  done
}

init_repo_fresh() {
  mkdir -p "$ROM_ROOT" || return 1
  rm -rf "$ROM_DIR" || return 1
  mkdir -p "$ROM_DIR" || return 1
  ( cd "$ROM_DIR" && repo init -u "$LUNARIS_MANIFEST" -b "$LUNARIS_BRANCH" --git-lfs --depth=1 ) || return 1
  write_local_manifest || return 1
  repo_sync_with_retry --force-sync || return 1
}

sync_repo_incremental() {
  [ -d "$ROM_DIR/.repo" ] || return 1
  ( cd "$ROM_DIR" && repo init -u "$LUNARIS_MANIFEST" -b "$LUNARIS_BRANCH" --git-lfs --depth=1 ) || return 1
  write_local_manifest || return 1
  # Restored source snapshots can carry stale .repo/projects hooks/worktree metadata
  # (e.g. "hooks is different ... Cannot fetch --force-sync not enabled").
  # The restored tree is a disposable cache, so allow repo to overwrite work trees.
  repo_sync_with_retry --force-sync || return 1
}

# --- Cache archive helpers -----------------------------------------------------
manifest_parts() {
  awk 'NF==2 && length($1)==64 && $1 ~ /^[0-9a-f]+$/ {print $2}' "$1"
}

manifest_gen() {
  local kind="$1" mf="$2" first
  first="$(manifest_parts "$mf" | head -1)"
  [ -n "$first" ] || return 1
  echo "$first" | sed -E "s/^${kind}-(.+)-part-[0-9]+$/\1/"
}

extract_parts() {
  local kind="$1" dir="$2"
  shift 2
  local files=("$@")
  [ "${#files[@]}" -gt 0 ] || return 1
  if [ "$kind" = "ccache" ]; then
    mkdir -p "$CCACHE_DIR" || return 1
    ( cd "$dir" && cat "${files[@]}" | zstd -dc -T0 | tar -C "$CCACHE_DIR" -xf - ) || return 1
  elif [ "$kind" = "source" ]; then
    mkdir -p "$ROM_DIR" || return 1
    ( cd "$dir" && cat "${files[@]}" | zstd -dc -T0 | tar -C "$ROM_DIR" -xf - ) || return 1
  else
    return 1
  fi
}

restore_kind_from_ghcr() {
  local kind="$1" tmp mf gen p num tag ok=0
  local parts=()
  mkdir -p "$ROM_ROOT" || return 1
  tmp="$(mktemp -d "$ROM_ROOT/restore-${kind}-ghcr.XXXXXX")" || return 1
  log "Trying GHCR for $kind"
  if ! oras pull "$GHCR_IMAGE:${kind}-${CACHE_KEY}-latest" -o "$tmp" >/dev/null 2>&1; then
    rm -rf "$tmp"; return 1
  fi
  mf="$tmp/${kind}-manifest.txt"
  if [ ! -f "$mf" ]; then rm -rf "$tmp"; return 1; fi
  mapfile -t parts < <(manifest_parts "$mf")
  if [ "${#parts[@]}" -eq 0 ]; then rm -rf "$tmp"; return 1; fi
  gen="$(manifest_gen "$kind" "$mf")" || { rm -rf "$tmp"; return 1; }
  log "GHCR $kind gen=$gen parts=${#parts[@]}"
  for p in "${parts[@]}"; do
    num="${p##*-part-}"
    tag="${kind}-${CACHE_KEY}-${gen}-p${num}"
    if ! oras pull "$GHCR_IMAGE:$tag" -o "$tmp" >/dev/null 2>&1 || [ ! -f "$tmp/$p" ]; then
      rm -rf "$tmp"; return 1
    fi
  done
  if ( cd "$tmp" && sha256sum -c "${kind}-manifest.txt" >/dev/null 2>&1 ) && extract_parts "$kind" "$tmp" "${parts[@]}"; then
    ok=1
  fi
  rm -rf "$tmp"
  [ "$ok" = 1 ]
}

restore_kind_from_hf() {
  local kind="$1" tmp mf gen p ok=0
  local parts=()
  [ -n "$HF_REPO" ] || return 1
  mkdir -p "$ROM_ROOT" || return 1
  tmp="$(mktemp -d "$ROM_ROOT/restore-${kind}-hf.XXXXXX")" || return 1
  log "Trying Hugging Face for $kind"
  gen="$(python3 "$HF_PY" latest "$kind" 2>/dev/null)" || { rm -rf "$tmp"; return 1; }
  if [ -z "$gen" ]; then rm -rf "$tmp"; return 1; fi
  mf="$tmp/${kind}-manifest.txt"
  if ! python3 "$HF_PY" download "${CACHE_PREFIX:-rom}/${kind}/${gen}/${kind}-manifest.txt" "$mf" >/dev/null 2>&1; then
    rm -rf "$tmp"; return 1
  fi
  mapfile -t parts < <(manifest_parts "$mf")
  if [ "${#parts[@]}" -eq 0 ]; then rm -rf "$tmp"; return 1; fi
  log "HF $kind gen=$gen parts=${#parts[@]}"
  for p in "${parts[@]}"; do
    if ! python3 "$HF_PY" download "${CACHE_PREFIX:-rom}/${kind}/${gen}/$p" "$tmp/$p" >/dev/null 2>&1; then
      rm -rf "$tmp"; return 1
    fi
  done
  if ( cd "$tmp" && sha256sum -c "${kind}-manifest.txt" >/dev/null 2>&1 ) && extract_parts "$kind" "$tmp" "${parts[@]}"; then
    ok=1
  fi
  rm -rf "$tmp"
  [ "$ok" = 1 ]
}

restore_kind_from_release() {
  local kind="$1" tmp assets gen mf mfdir p ok dlok=1
  local parts=() candidates=()
  mkdir -p "$ROM_ROOT" || return 1
  tmp="$(mktemp -d "$ROM_ROOT/restore-${kind}-rel.XXXXXX")" || return 1
  log "Trying Release vault for $kind"
  if ! gh release view "$RELEASE_TAG" --json assets --jq '.assets[].name' > "$tmp/assets.txt" 2>/dev/null; then
    rm -rf "$tmp"; return 1
  fi
  mapfile -t candidates < <(grep -E "^${kind}-[a-z0-9]+-manifest\\.txt$" "$tmp/assets.txt" | sed -E "s/^${kind}-(.*)-manifest\\.txt$/\\1/" | sort -ru)
  for gen in "${candidates[@]}"; do
    mfdir="$tmp/$gen"
    mkdir -p "$mfdir" || continue
    if ! gh release download "$RELEASE_TAG" -p "${kind}-${gen}-manifest.txt" -D "$mfdir" >/dev/null 2>&1; then
      rm -rf "$mfdir"; continue
    fi
    mf="$mfdir/${kind}-${gen}-manifest.txt"
    mapfile -t parts < <(manifest_parts "$mf")
    if [ "${#parts[@]}" -eq 0 ]; then rm -rf "$mfdir"; continue; fi
    ok=1
    for p in "${parts[@]}"; do
      if ! grep -qxF "$p" "$tmp/assets.txt"; then ok=0; break; fi
    done
    if [ "$ok" != 1 ]; then rm -rf "$mfdir"; continue; fi
    log "Release $kind gen=$gen parts=${#parts[@]}"
    dlok=1
    for p in "${parts[@]}"; do
      if ! gh release download "$RELEASE_TAG" -p "$p" -D "$mfdir" >/dev/null 2>&1; then
        dlok=0; break
      fi
    done
    if [ "$dlok" = 1 ] && ( cd "$mfdir" && sha256sum -c "${kind}-${gen}-manifest.txt" >/dev/null 2>&1 ) && extract_parts "$kind" "$mfdir" "${parts[@]}"; then
      rm -rf "$tmp"; return 0
    fi
    rm -rf "$mfdir"
  done
  rm -rf "$tmp"
  return 1
}

restore_kind() {
  local kind="$1" method
  local order="${RESTORE_ORDER:-hf,ghcr,release}"
  for method in ${order//,/ }; do
    case "$method" in
      ghcr)
        if restore_kind_from_ghcr "$kind"; then log "Restored $kind from GHCR"; return 0; fi ;;
      hf)
        if restore_kind_from_hf "$kind"; then log "Restored $kind from Hugging Face"; return 0; fi ;;
      release)
        if restore_kind_from_release "$kind"; then log "Restored $kind from Release vault"; return 0; fi ;;
    esac
    log "Restore $kind from $method failed"
  done
  return 1
}

save_kind() {
  local kind="$1"
  local gen="${GEN:-}"
  local dir
  [ -n "$gen" ] || { log "GEN is not set"; return 1; }
  dir="$STAGE_DIR/${kind}-${gen}"
  rm -rf "$dir" || return 1
  mkdir -p "$dir" || return 1

  if [ "$kind" = "ccache" ]; then
    if [ ! -d "$CCACHE_DIR" ] || [ -z "$(find "$CCACHE_DIR" -type f -print -quit 2>/dev/null)" ]; then
      log "ccache dir is empty; nothing to save"
      rm -rf "$dir"; return 1
    fi
    if ! ( cd "$CCACHE_DIR" && tar --exclude=./tmp -I 'zstd -T0 -1' -cf - . ) | split -b 1500M -d -a 3 - "$dir/${kind}-${gen}-part-"; then
      log "Failed to archive ccache"
      rm -rf "$dir"; return 1
    fi
  elif [ "$kind" = "source" ]; then
    if [ ! -f "$ROM_DIR/build/envsetup.sh" ]; then
      log "ROM source tree missing; nothing to save"
      rm -rf "$dir"; return 1
    fi
    if ! ( cd "$ROM_DIR" && tar --exclude=./out -I 'zstd -T0 -1' -cf - . ) | split -b 1500M -d -a 3 - "$dir/${kind}-${gen}-part-"; then
      log "Failed to archive source"
      rm -rf "$dir"; return 1
    fi
  else
    log "Unknown kind: $kind"
    rm -rf "$dir"; return 1
  fi

  if ! ( cd "$dir" && sha256sum "${kind}-${gen}-part-"* > "${kind}-manifest.txt" ); then
    log "Failed to checksum $kind parts"
    rm -rf "$dir"; return 1
  fi
  log "Archived $kind: $(du -sh "$dir" | cut -f1) in $(ls "$dir/${kind}-${gen}-part-"* | wc -l) parts"

  if ! python3 "$HF_PY" upload-gen "$kind" "$gen" "$dir"; then
    log "Hugging Face upload failed for $kind"
    rm -rf "$dir"; return 1
  fi
  if ! python3 "$HF_PY" set-latest "$kind" "$gen"; then
    log "Failed to update latest.txt for $kind"
    rm -rf "$dir"; return 1
  fi
  python3 "$HF_PY" prune "$kind" 2 || log "HF prune warning for $kind"
  rm -rf "$dir"
  return 0
}
