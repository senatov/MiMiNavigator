# Automatic AI-Assisted Cleanup

MiMiNavigator starts the cleanup scanner automatically at launch. It runs as a background-priority task and waits for spare system capacity before each scan step. The scan covers the user's home directory and eligible writable local volumes. System, cloud-storage, backup, and development locations are excluded. Findings are suggestions for review; the feature does not delete files automatically.

## When scanning runs

The scanner proceeds only when all of these conditions are true:

- MiMiNavigator is not the frontmost application.
- The one-minute system load average is below half the number of active processor cores.
- The Mac's thermal state is `nominal`.

It checks again every five seconds while waiting. A completed automatic pass is followed by an approximately three-hour delay before the next pass. The scanner uses a background task priority, so it yields to foreground work. The UI reports that it pauses while MiMiNavigator is active or the system is busy.

## Local AI in Find Files → Cleanup

1. Open **Cleanup** on a local volume. **Discover** refreshes the provider list without loading model weights. Apple Intelligence remains the default. Choose **Automatic** to prefer a ready Apple model, then the installed local-qwen helper (1.7B before 8B). If neither helper exists, the Apple adapter retains its short preparation wait. Select a specific model to pin it. **Off** disables new reviews. Changes apply to the next review pass. Saved candidates may remain visible until the next completed scan.
2. **Test Connection** sends a synthetic KEEP request without any filename. A model listing alone cannot confirm inference. Testing can start a model. A failed or unavailable pinned provider never redirects work to another model.
3. Review the suggestions. Only potential app leftovers older than 180 days in the user Library qualify, with full scan access. The model sees only the entry name and category. It never receives full paths, file contents or browser records. KEEP suppresses a suggestion. REVIEW only invites manual inspection. A malformed response or inference failure stops new requests for this pass. The cache distinguishes provider, model ID, path and modification time.

### Provider discovery and trust

- The Apple adapter uses Foundation Models. Check Apple Intelligence & Siri in System Settings if it is unavailable.
- The Qwen adapter recognizes the executable at `~/.local/bin/local-qwen` alongside the corresponding Qwen3 1.7B or 8B Q4_K_M weights in `~/.local/share/local-qwen/models`. It passes metadata through standard input. The helper manages llama.cpp startup, credentials and idle unloading. Only enable this option or Automatic if you trust that executable.
- Discovery also queries the OpenAI-compatible `/v1/models` route at 127.0.0.1 on ports 8080 (llama.cpp), 11434 (Ollama) and 1234 (LM Studio). These labels identify conventional ports. Select a trusted offline model explicitly before inference. A local listener can forward data elsewhere. Redirects are blocked. Only servers without required API credentials are supported by this adapter. Chat requests use `/v1/chat/completions`.
- MiMiNavigator does not install servers or download weights. Configure external servers to avoid cloud forwarding or automatic downloads. The built-in detection does not search arbitrary folders or launch arbitrary GGUF files.

## What the scan can identify

- Likely app leftovers: only items older than 180 days in the configured application-support locations, whose owning application is not installed or running; at most 40 uncached AI reviews are requested per scan pass.
- Stale process artifacts: `.pid` files older than 30 days, only when the referenced process is not running.
- Old installers and temporary files, based on their type and age.
- Exact duplicate content across eligible local volumes; at least one copy should be kept.
- Cache and selected browsing data from known browsers other than the current macOS default, when the browser is closed and the data has been inactive for more than three days. Cookie and site-storage candidates can sign the user out; each candidate remains a manual choice.
- Third-party top-level caches in `~/Library/Caches` when the owning app is closed, the cache has been inactive for more than 90 days, and it is at least 10 MB. System, identity, authentication, password-manager, and known browser cache roots are excluded. Every candidate still requires manual review.
- Known developer caches, including Xcode DerivedData entries and selected package-manager caches, only when inactive for more than 180 days and at least 100 MB. Projects and source trees remain excluded; a cache containing a user-excluded or unreadable path is not offered.
- A deterministic review label marks sensitive browser data and app leftovers, duplicate groups that must retain one copy, and stale or cache candidates that need checking.

The scanner revalidates candidates before offering cleanup actions. Before moving anything to Trash, it checks whether the selected paths are open by a process belonging to the current user; if that check is unavailable or finds an open path, nothing is moved. Review findings and choose explicitly what to move to Trash.

The scan summary reports paths skipped by access or safety rules and paths whose metadata could not be read.

Paths excluded from Cleanup are skipped on later scans and can be restored from the **Excluded** list in the Cleanup window.
