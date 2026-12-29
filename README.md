# LunarisOS A16 ROM Builder

GitHub Actions workflow to build a LunarisOS Android 16 ROM for any device and upload it to Gofile.

You choose:

- Lunaris manifest repo and branch
- Device tree
- Vendor tree
- Any extra repos (kernel, MIUI camera, hardware/xiaomi, Sony timekeep, Dolby, etc.)

No secrets or tokens are included. The default inputs are for miatoll as an example. Replace them with your own repos for another device.

## How to use

1. Fork this repo or use it as a template.
2. Open Actions → **Build LunarisOS ROM (universal)** → **Run workflow**.
3. Fill the inputs and start the run.
4. After a successful build, the ROM zip is uploaded as an artifact and a second job uploads it to Gofile. The Gofile link is printed in the job log and in the run summary.

To re-upload an old run to Gofile without building again, run **Upload ROM artifact to Gofile (manual)** and enter the workflow run ID.

## Repo fields

Repo fields use this format:

```text
path|repo|branch
```

- `path` is the folder in the ROM tree, for example `device/xiaomi/miatoll`
- `repo` can be `owner/repo` for GitHub, a full HTTPS URL like `https://github.com/owner/repo.git`, or a browser URL with the branch like `https://github.com/owner/repo/tree/16.2-lunaris-octa`
- `branch` is the branch, tag or commit. If you paste a `/tree/<branch>` URL, the branch can be left empty. Otherwise `main` is used if empty.

Example using a browser URL (branch comes from the URL):

```text
device/xiaomi/miatoll|https://github.com/izunamaker/android_device_xiaomi_miatoll/tree/16.2-lunaris-octa
```

### Inputs

| Input | Default | Description |
|---|---|---|
| `runner_label` | `blacksmith-16vcpu-ubuntu-2404` | Runner to build on |
| `use_cache` | `false` | Turn ccache/source cache on or off |
| `fresh_source` | `false` | Force a fresh repo sync |
| `lunaris_manifest` | `https://github.com/Lunaris-AOSP/android` | Lunaris manifest URL |
| `lunaris_branch` | `16.2` | Lunaris branch |
| `device_tree` | `device/xiaomi/miatoll\|izunamaker/android_device_xiaomi_miatoll\|16.2-lunaris` | Device tree |
| `vendor_tree` | `vendor/xiaomi/miatoll\|izunamaker/android_vendor_xiaomi_miatoll\|16.2` | Vendor tree |
| `extra_repos` | kernel + miui camera + hardware/xiaomi + sony timekeep + dolby | Extra repos separated by `;` |
| `lunch_target` | `lineage_miatoll-bp4a-user` | Lunch target |
| `build_target` | `bacon` | Target passed to `m` |
| `cache_key` | empty | Optional cache name. Empty means auto from source/device/vendor/lunch |

`extra_repos` example (one line, separate each repo with `;`):

```text
kernel/xiaomi/sm6250|owner/kernel_repo|branch;device/xiaomi/miuicamera-miatoll|owner/miuicamera_device|branch;vendor/xiaomi/miuicamera-miatoll|owner/miuicamera_vendor|branch;hardware/sony/timekeep|owner/timekeep|branch
```

Leave `extra_repos` empty or remove entries you do not need. Kernel and other optional repos go in this same box.

## Cache

`use_cache` is off by default. With it off, no cache is restored or saved and no Hugging Face credentials are needed.

To use cache in your own repo, add your own secrets under Settings → Secrets and variables → Actions:

- `HF_TOKEN`: Hugging Face token with write access to your dataset
- `HF_REPO`: Hugging Face dataset name, for example `yourname/lunaris-cache`

Then run with `use_cache: true`.

- First cached run: set `fresh_source: true` so the source snapshot and ccache are saved.
- Later cached runs: `fresh_source: false` restores the source snapshot, syncs updates and reuses ccache.

If `use_cache` is on but `HF_TOKEN` or `HF_REPO` is missing, the workflow skips the cache and still runs the build. It does not fail because of missing cache credentials.

Cache storage when enabled:

1. Hugging Face dataset (`rom/<cache_key>/<kind>/...`)
2. GHCR package `ghcr.io/<owner>/lunaris-rom-cache`
3. GitHub Release `rom-cache-<cache_key>`

Cache is saved even if the build fails. Old generations are pruned automatically.

No secrets from any other repo are used or copied here.

## Gofile

The Gofile upload runs on a free GitHub-hosted runner after the build job succeeds. It creates a public folder and uploads the ROM zip. Free Gofile links can expire after a while.

## Runners

The default runner needs about 750 GB disk for a full Android 16 build. Other labels you can try:

- `nscloud-ubuntu-24.04-amd64-16x64`
- `warp-ubuntu-latest-x64-16x-xfast`
- `self-hosted`

A normal `ubuntu-latest` runner does not have enough disk for the ROM build. It is only used for the Gofile upload and cache copy jobs.

## Files

- `.github/workflows/build-rom.yml` — main workflow and inputs
- `.github/workflows/rom-build.yml` — build, cache and Gofile jobs
- `.github/workflows/replicate-cache.yml` — copies cache from Hugging Face to GHCR and Release
- `.github/workflows/upload-gofile.yml` — manual Gofile re-upload
- `scripts/rom-common.sh` — local manifest and cache helpers
- `scripts/hf_cache.py` — Hugging Face cache helper
- `scripts/gofile_upload.py` — Gofile uploader
