# Automatic AI-Assisted Cleanup

MiMiNavigator starts the cleanup scanner automatically at launch. It runs as a background-priority task and waits for spare system capacity before each scan step. The scan covers the user's home directory and eligible writable local volumes. System, cloud-storage, backup, and development locations are excluded. Findings are suggestions for review; the feature does not delete files automatically.

## When scanning runs

The scanner proceeds only when all of these conditions are true:

- MiMiNavigator is not the frontmost application.
- The one-minute system load average is below half the number of active processor cores.
- The Mac's thermal state is `nominal`.

It checks again every five seconds while waiting. A completed automatic pass is followed by an approximately three-hour delay before the next pass. The scanner uses a background task priority, so it yields to foreground work. The UI reports that it pauses while MiMiNavigator is active or the system is busy.

## Optional setup and runtime ownership

The absence of ~/.mimi/defaults.json at preference initialization identifies a new profile. Four seconds after launch, eligible profiles check Apple Intelligence with a synthetic request. A successful reply suppresses setup. No third-party model receives a prompt until the user chooses it. **Skip Setup** keeps the existing preference. Open **Find Files → Cleanup → Setup** later to retry.

- Eligibility policy requires Apple silicon, 8 GiB physical memory, 3 GB free on the Application Support volume, nominal temperature, no memory pressure and Low Power Mode off.
- Prefer **Test and Use** with an installed provider. If it fails or the user reports that no detected model is suitable, offer **Install and Test Qwen3**. The button authorizes Homebrew installation of llama.cpp and dependencies if needed, then a 1.11 GB download of [Unsloth Qwen3 1.7B Q4_K_M](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF). Homebrew or llama-completion must already exist under /opt/homebrew.
- ManagedQwen streams SHA-256 verification against the pinned digest before moving the model into ~/Library/Application Support/MiMiNavigator/Models. First installation uses a pinned revision and never overwrites existing weights. The update flow below handles replacements. A cancelled setup can leave installed packages or verified weights in place. Test before updating the preference.
- The managed provider launches llama-completion offline per request with constrained output. The process exits after use. No shared server is stopped. For removal, switch providers before removing the managed GGUF. Other apps may use the Homebrew runtime.

## Connection and update policy

All installed models are trusted for both MiMiNavigator AI functions. There is no trust prompt or separate capability grant. The chosen provider receives the same restricted input and verdict schema as every other provider. This setting grants no OS permissions. All file operations and database decisions remain under application control.

- **Setup → Test and Use** changes the preference on success. **Test Connection** tests the current setting. Choosing a pinned model in Cleanup is also supported. The shared helper handles the key for ports 18081 and 18082. The managed model is an offline process without a server.
- **Check for Updates** reads Unsloth metadata over HTTPS and computes the local SHA-256 without uploading the file. Only matching Qwen3 1.7B or 8B Q4_K_M weights are eligible. A different checksum indicates different content, not necessarily a newer generation. No unattended model download runs at launch.
- **Download and Update** uses the immutable commit from the manifest, verifies file size and SHA-256, runs an offline llama-completion test, then checks that the original file has not changed. Same-directory rename publishes the replacement. One previous version remains beside the model with the .previous suffix. To revert, stop any consumer and restore that copy to the original path. The file identity and modification time separate cached classifications across replacements.
- Shared local-qwen servers may retain old weights in memory. Restart them when idle. MiMiNavigator never stops other clients. Manage Apple models through macOS and external servers through their own tools. Switching families, quantizations or sizes requires a separate installation.
- To test actual metadata lookup without replacing weights, run LocalModelUpdateTests with TEST_RUNNER_MIMI_CHECK_QWEN_UPDATES=1 on a Mac with the local-qwen helper.

## Diagnostics and maintenance

**Cleanup → Diagnostics** samples application footprint and panel cache rows. The baseline footprint is captured synchronously, row counts asynchronously. Measurements settle for one second after navigation, tab closure or a local search. Growth of at least 64 MiB without additional cached rows warrants inspection. Verify retention with Instruments. Only the latest sample per operation is retained.

ServiceAudit reads accessible user LaunchAgents and /Library launch agents and daemons. It skips excluded paths, symbolic link entries, oversized plists, relative commands and external volume targets. Missing absolute executables are reported with best-effort process, installer receipt and application evidence. No service is unloaded or removed. App leftovers with matching receipt IDs are excluded. Receipt absence alone cannot establish ownership.

The database panel measures file and WAL sizes, reusable pages, table sizes up to a 128 MiB database, row counts, expired hashes and query latency. After a scan or snapshot, automatic maintenance runs at most daily per process. **Maintain Cache** also allows a confirmed manual batch. A transaction expires at most 500 hashes older than 30 days. A passive checkpoint follows commit and may leave WAL pages in use. An error during deletion rolls back the batch. A checkpoint failure cannot undo an already committed batch.

**Review Statistics with AI** sends only numeric summaries with fixed labels and the missing-target count. Service names and paths stay out of this request. The binary response is advisory. SQL is fixed in the database actor. Resource checks run before and during inference. Background inference additionally requires an inactive app and AC power. The 60-second budget uses cooperative cancellation. The displayed footprint delta covers the app process only, excluding model servers and child processes.

### Verification

Run LocalAIProviderTests and JunkScanSafetyTests. To exercise real inference, set TEST_RUNNER_MIMI_TEST_QWEN to an absolute path to the verified Q4_K_M file when invoking xcodebuild test. Check Skip Setup, a failed connection, the success path, pressure cancellation and rollback on a temporary database. Never run destructive service fixtures on the user account.

## Local AI in Find Files → Cleanup

1. Open **Cleanup** on a local volume. **Discover** refreshes the provider list without loading model weights. Apple Intelligence remains the default. Choose **Automatic** to prefer a ready Apple model, then managed Qwen3, then the installed local-qwen helper (1.7B before 8B). If neither helper exists, the Apple adapter retains its short preparation wait. Select a specific model to pin it. **Off** disables new reviews. Changes apply to the next review pass. Saved candidates may remain visible until the next completed scan.
2. **Test Connection** sends a synthetic KEEP request without any filename. A model listing alone cannot confirm inference. Testing can start a model. A failed or unavailable pinned provider never redirects work to another model.
3. Review the suggestions. Only potential app leftovers older than 180 days in the user Library qualify, with full scan access. The model sees only the entry name and category. It never receives full paths, file contents or browser records. KEEP suppresses a suggestion. REVIEW only invites manual inspection. A malformed response or inference failure stops new requests for this pass. The cache distinguishes provider, model ID, path and modification time.

### Provider discovery and trust

- The Apple adapter uses Foundation Models. Check Apple Intelligence & Siri in System Settings if it is unavailable.
- The Qwen adapter recognizes the executable at `~/.local/bin/local-qwen` alongside the corresponding Qwen3 1.7B or 8B Q4_K_M weights in `~/.local/share/local-qwen/models`. It passes metadata through standard input. The helper manages llama.cpp startup, credentials and idle unloading. The helper handles local authentication.
- Discovery also queries the OpenAI-compatible `/v1/models` route at 127.0.0.1 on ports 8080 (llama.cpp), 11434 (Ollama) and 1234 (LM Studio). These labels identify conventional ports. Select the server model explicitly for inference. A local listener can forward data elsewhere. Redirects are blocked. Only servers without required API credentials are supported by this adapter. Chat requests use `/v1/chat/completions`.
- Discovery never installs software. Only explicit installation or update actions download model weights. Configure external servers to avoid cloud forwarding or automatic downloads. The built-in detection does not search arbitrary folders or launch arbitrary GGUF files.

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

### Setup ordering and troubleshooting on shared Macs

Setup uses the modal-decision panel level above Find Files while the app is active. Hide keeps the task alive. Closing without a successful synthetic test keeps the previous AI selection.

When Homebrew fails, LocalProcess reads up to 16 KiB from the end of an unlinked, private stderr file. Only a predefined reason and error codes go to the app log under [LocalAI]. Do not log prompts, raw process output or redirected download URLs. For lock permission failures the Homebrew owner installs llama.cpp once. The requesting user retries Setup to verify or download their own weights. Never change shared lock permissions from the app.
