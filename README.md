# LunarisOS A16 ROM Builder

Builds a LunarisOS Android 16 ROM using GitHub Actions and uploads the zip to Gofile.

## Run it

1. Fork or use this repo as a template.
2. Go to Actions -> **Build LunarisOS ROM** -> **Run workflow**.
3. Fill the inputs and run.
4. When the build finishes, the Gofile job uploads the zip and prints the link in the run summary. The GitHub artifact is deleted after upload.

## Inputs

| Input | Default | What it is |
|---|---|---|
| `runner_label` | `blacksmith-16vcpu-ubuntu-2404` | Runner for the build |
| `use_cache` | `false` | Turn ccache/source cache on or off |
| `fresh_source` | `false` | Do a fresh repo sync |
| `lunaris_manifest` | `https://github.com/Lunaris-AOSP/android` | Lunaris source repo |
| `lunaris_branch` | `16.2` | Lunaris branch |
| `device_tree` | `https://github.com/izunamaker/android_device_xiaomi_miatoll` | Device tree link or `path\|repo` |
| `device_branch` | `16.2-lunaris` | Device tree branch |
| `vendor_tree` | `https://github.com/izunamaker/android_vendor_xiaomi_miatoll` | Vendor tree link or `path\|repo` |
| `vendor_branch` | `16.2` | Vendor tree branch |
| `kernel_tree` | `https://github.com/Nihal-live/Erabous_Kernel` | Kernel repo link or `path\|repo` |
| `kernel_branch` | `a16_base` | Kernel branch |
| `lunch_target` | `lineage_miatoll-bp4a-user` | Lunch target |
| `build_target` | `bacon` | Target for `m` |
| `cache_key` | empty | Cache name, empty means auto |

For device and vendor tree you can paste a link copied from the browser (including `/tree/branch`), or `path|repo`. If the link has a `/tree/branch`, that branch is used. Otherwise the branch input is used. If the repo name is not standard, use `path|repo` so the workflow knows where to put it.

## Extra repos

Put all other repo links in `requirements.txt` in the repo root, one link per line:

```text
https://github.com/izunamaker/android_device_xiaomi_miuicamera-miatoll/tree/17
https://github.com/izunamaker/android_vendor_xiaomi_miuicamera-miatoll/tree/17
https://github.com/izunamaker/vendor_dolby/tree/v1.3
```

The branch comes from the `/tree/branch` part of the link. It detects the path for names starting with `android_` or with `device_`, `vendor_`, `hardware_`, `kernel_`. For custom repo names use `path|link|branch`.

## Cache

Cache is off by default. To use it, add your own repo secrets:

- `HF_TOKEN`: Hugging Face token with write access
- `HF_REPO`: Hugging Face dataset, like `yourname/lunaris-cache`

Then turn `use_cache` on. On the first cached run also turn `fresh_source` on. If cache is on but the secrets are missing, the workflow skips cache and still builds.

No secrets from other repos are used here.

## Gofile

The `gofile` job runs on a free GitHub-hosted runner after a successful build. It uploads the zip to a public Gofile folder, then deletes the GitHub artifact. Gofile links can expire after some time.

## Runners

Default runner needs enough disk for Android 16 builds. Other options:

- `nscloud-ubuntu-24.04-amd64-16x64`
- `warp-ubuntu-latest-x64-16x-xfast`
- `self-hosted`

Normal `ubuntu-latest` is only used for the Gofile and cache copy jobs.

## Files

- `.github/workflows/build-rom.yml` — build, cache copy and Gofile jobs
- `requirements.txt` — extra repo links
- `scripts/rom-common.sh` — manifest and cache helpers
- `scripts/hf_cache.py` — Hugging Face helper
- `scripts/gofile_upload.py` — Gofile uploader
