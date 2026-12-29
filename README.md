# LunarisOS A16 ROM Builder (universal)

A public, reusable GitHub Actions template for building **LunarisOS Android 16 ROMs** for any device, using **your own** device tree, vendor tree, kernel and extra repositories — with automatic **Gofile** upload and optional all-free persistent ccache/source caching.

No secrets, tokens or personal repositories are bundled. The default inputs are a working example for the Xiaomi **miatoll** (Poco M2 Pro / Redmi Note 9S / 9 Pro / 9 Pro Max / 10 Lite); replace them with your own repos for another device.

## Quick start

1. Click **Use this template** / fork this repo (or copy its `.github/workflows` + `scripts` into your own repo).
2. Go to **Actions → Build LunarisOS ROM (universal) → Run workflow**.
3. Fill in the source/device/vendor/kernel/extra repo fields.
4. Run it. On success:
   - The ROM zip is uploaded as a workflow artifact (`LunarisOS-A16-<device>-<gen>`).
   - A separate GitHub-hosted job automatically uploads the zip to **Gofile** and prints the download link in the job log and the run **Summary**.
5. Optional: add your own `HF_TOKEN` and `HF_REPO` repository secrets and turn on `use_cache` to reuse ccache/source snapshots across builds.

## Workflow inputs

Repository fields use the format:

```text
path|repo|branch
```

- `path` — where the project is checked out inside the ROM tree (e.g. `device/xiaomi/miatoll`).
- `repo` — `owner/repo` on GitHub, or a full HTTPS URL such as `https://github.com/owner/repo.git` (other HTTPS Git hosts are also supported).
- `branch` — branch, tag or commit; defaults to `main` if left blank after the second `|`.

Leave an optional field **empty** to skip that repo.

| Input | Default (miatoll example) | Notes |
|---|---|---|
| `runner_label` | `blacksmith-16vcpu-ubuntu-2404` | Runner label; see [Runners](#runners) |
| `use_cache` | `false` | Toggle persistent ccache/source cache. If `true` but `HF_TOKEN`/`HF_REPO` secrets are missing, cache is skipped and the build continues. |
| `fresh_source` | `false` | Force a fresh `repo sync`. Set `true` on the first cached build (to create the source snapshot) or when you want to refresh it. |
| `lunaris_manifest` | `https://github.com/Lunaris-AOSP/android` | LunarisOS manifest repository URL |
| `lunaris_branch` | `16.2` | LunarisOS manifest branch |
| `device_tree` | `device/xiaomi/miatoll\|izunamaker/android_device_xiaomi_miatoll\|16.2-lunaris` | Device tree |
| `vendor_tree` | `vendor/xiaomi/miatoll\|izunamaker/android_vendor_xiaomi_miatoll\|16.2` | Vendor tree |
| `kernel_tree` | `kernel/xiaomi/sm6250\|Nihal-live/Erabous_Kernel\|a16_base` | Kernel; blank to skip |
| `miui_camera_device` | `device/xiaomi/miuicamera-miatoll\|izunamaker/android_device_xiaomi_miuicamera-miatoll\|17` | MIUI camera device tree; blank to skip |
| `miui_camera_vendor` | `vendor/xiaomi/miuicamera-miatoll\|izunamaker/android_vendor_xiaomi_miuicamera-miatoll\|17` | MIUI camera vendor; blank to skip |
| `hardware_xiaomi` | `hardware/xiaomi\|izunamaker/android_hardware_xiaomi\|lineage-24.0` | `hardware/xiaomi`; blank to skip |
| `sony_timekeep` | `hardware/sony/timekeep\|izunamaker/android_hardware_sony_timekeep\|lineage-24.0` | Sony timekeep HAL; blank to skip |
| `dolby` | `vendor/dolby\|izunamaker/vendor_dolby\|v1.3` | Dolby vendor; blank to skip |
| `extra_repos` | *(empty)* | Any additional repos, one per line or separated by `;`, each `path\|repo\|branch` |
| `lunch_target` | `lineage_miatoll-bp4a-user` | `lunch` target for your device |
| `build_target` | `bacon` | Target passed to `m` |
| `cache_key` | *(empty)* | Optional cache namespace override; blank auto-generates one from source/device/vendor/lunch |

Example for another device:

```text
lunaris_manifest: https://github.com/Lunaris-AOSP/android
lunaris_branch: 16.2
device_tree: device/xiaomi/example|yourname/android_device_xiaomi_example|16.2
vendor_tree: vendor/xiaomi/example|yourname/android_vendor_xiaomi_example|16.2
kernel_tree: kernel/xiaomi/example|yourname/kernel_xiaomi_example|a16
miui_camera_device: (blank)
miui_camera_vendor: (blank)
hardware_xiaomi: hardware/xiaomi|yourname/android_hardware_xiaomi|lineage-24.0
sony_timekeep: (blank)
dolby: vendor/dolby|yourname/vendor_dolby|v1.3
extra_repos: vendor/xiaomi/example-extra|yourname/android_vendor_xiaomi_example-extra|16.2
lunch_target: lineage_example-bp4a-user
build_target: bacon
```

The workflow writes a local manifest (`.repo/local_manifests/custom.xml`) from these inputs, runs `repo init` / `repo sync`, `lunch`, and `m <build_target>`.

## Gofile upload

- After a successful build, the reusable workflow's `gofile` job runs on `ubuntu-latest` (free GitHub-hosted runner), downloads the ROM artifact and uploads it to a **public** Gofile folder.
- The download page URL appears in the `Upload ROM to Gofile` step, the `Result` step, and the workflow run **Summary**.
- Gofile free links may expire after inactivity. To re-upload an existing run's artifact without rebuilding, run **Actions → Upload ROM artifact to Gofile (manual)** and pass the workflow run ID.
- No Gofile account or token is required; the uploader creates a temporary public folder per upload.

## Persistent ccache / source cache (optional, all free)

Caching is controlled by the `use_cache` toggle.

- `use_cache: false` (default): no cache is restored or saved, and no Hugging Face credentials are needed. The build always does a fresh `repo sync`.
- `use_cache: true`: the workflow tries to restore and save ccache and (on fresh builds) a ROM source snapshot.

### What happens if credentials are missing?

If `use_cache` is `true` but either `HF_TOKEN` or `HF_REPO` is missing, the workflow prints a clear message, sets cache to disabled, and **continues the build without failing**. It never crashes because of missing cache credentials.

### Using cache in your own repo

Add **your own** repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `HF_TOKEN` | Hugging Face token with **write** access to your dataset |
| `HF_REPO` | Hugging Face dataset repo, e.g. `yourusername/lunaris-rom-cache` |

Then run the workflow with `use_cache: true`:

- **First run:** set `fresh_source: true` so it syncs fresh and saves the source snapshot + ccache.
- **Later runs:** set `fresh_source: false` to restore the source snapshot, run an incremental `repo sync`, and reuse ccache.

Cache layers used when enabled:

1. **Hugging Face dataset** — primary store for ccache and source snapshot, split into compressed parts. Layout: `rom/<cache_key>/<kind>/<gen>/` where `kind` is `ccache` or `source`.
2. **GHCR OCI artifacts** — mirrored automatically by a GitHub-hosted job (`ghcr.io/<owner>/lunaris-rom-cache`) for faster restore.
3. **GitHub Release** — per-cache-key release vault `rom-cache-<cache_key>` (split parts) as a fallback mirror.

Restore order is Hugging Face → GHCR → Release, and every part is verified with SHA-256. Newest 2 generations are kept per cache key. `cache_key` is derived automatically from source branch, device repo/path/branch, vendor repo/path/branch and lunch target so different devices/configs do not overwrite each other; set `cache_key` manually to share/isolate caches intentionally.

Cache saving steps use `if: always()` (when cache is enabled and credentials exist), so ccache is preserved even when a build fails. Saving is best-effort and never fails the ROM build.

No secrets from any other repository are copied or referenced here — each user configures their own if they want caching.

## Runners

The default `blacksmith-16vcpu-ubuntu-2404` has 16 vCPU / 64 GB RAM / 750 GB SSD and fits full Android 16 ROM builds. Change `runner_label` to use another runner:

| Provider | `runner_label` | Specs | Notes |
|---|---|---|---|
| Blacksmith | `blacksmith-16vcpu-ubuntu-2404` | 16 vCPU / 64 GB / 750 GB | Free monthly vCPU-minute quota; larger label `blacksmith-32vcpu-ubuntu-2404` is ~2× faster |
| Namespace | `nscloud-ubuntu-24.04-amd64-16x64` | 16 vCPU / 64 GB / 288 GB | Install Namespace GitHub App; trial/credit terms apply |
| WarpBuild | `warp-ubuntu-latest-x64-16x-xfast` | 26 vCPU / 64 GB / 256 GB | Signup credit; tight disk |
| Self-hosted | `self-hosted` | Your machine | x86_64 Linux, ≥16 GB RAM, ≥300 GB free disk |

`ubuntu-latest` (GitHub-hosted) has too little disk for a full ROM build; it is only used for the lightweight Gofile upload and cache replication jobs.

The workflow frees preinstalled runner bloat before building, and sets `CCACHE_MAXSIZE` dynamically (`300G` on ≥450 GB disks, `24G` on smaller 256–288 GB runners).

## Files

- `.github/workflows/build-rom.yml` — main manual workflow with all inputs.
- `.github/workflows/rom-build.yml` — reusable build + optional cache + automatic Gofile upload pipeline.
- `.github/workflows/replicate-cache.yml` — mirrors HF cache generations to GHCR and GitHub Release (runs on GitHub-hosted runner, only when cache was saved).
- `.github/workflows/upload-gofile.yml` — manual re-upload of any successful run's ROM artifact to Gofile.
- `scripts/rom-common.sh` — local manifest generation, repo sync helpers, cache restore/save.
- `scripts/hf_cache.py` — Hugging Face dataset cache helper (namespaced by `CACHE_PREFIX`).
- `scripts/gofile_upload.py` — Gofile uploader (splits into parts if a single upload is rejected).

## Notes

- Use only repositories you trust; the workflow syncs and compiles the code you point it at.
- The device tree must provide the lunch target you set in `lunch_target`, and the ROM must produce a flashable `*.zip` under `out/target/product/<device>/`.
- The source snapshot is saved only when `fresh_source: true` (or when no snapshot existed); ccache is saved on every cached run.
- Gofile upload happens automatically on successful builds; the manual upload workflow is for retries/re-uploads.
