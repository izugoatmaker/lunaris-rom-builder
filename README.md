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
| `extra_repos` | empty | Optional extra repos; the workflow also reads `requirements.txt` from repo root |
| `lunch_target` | `lineage_miatoll-bp4a-user` | Lunch target |
| `build_target` | `bacon` | Target passed to `m` |
| `cache_key` | empty | Optional cache name. Empty means auto from source/device/vendor/lunch |

### Extra repos file

Edit `requirements.txt` in the repo root and put extra repo links there, one per line:

```text
kernel/xiaomi/sm6250|https://github.com/Nihal-live/Erabous_Kernel/tree/a16_base
device/xiaomi/miuicamera-miatoll|https://github.com/izunamaker/android_device_xiaomi_miuicamera-miatoll/tree/17
vendor/dolby|https://github.com/izunamaker/vendor_dolby/tree/v1.3
```

The workflow reads this file automatically before syncing. Standard links like `https://github.com/owner/android_device_xiaomi_miatoll/tree/branch` can be pasted alone on a line without the `path|` part. For custom repo names, use `path|link|branch` so the workflow knows where to put them.

You can also add repos in the `extra_repos` input box separated by `;`, or leave it empty and use only `requirements.txt`.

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
- `requirements.txt` — extra repo links read automatically during the build
- `scripts/rom-common.sh` — local manifest and cache helpers
- `scripts/hf_cache.py` — Hugging Face cache helper
- `scripts/gofile_upload.py` — Gofile uploader
