# Local AI on Mac

AgentHub can work on one small piece of text when your usual assistant is busy. The **Codex limit** choice is manual. AgentHub does not watch your ChatGPT plan, sign into other providers or resume a cloud job by itself.

## Try it

1. Open a project or use **Explore samples**. Select **Local AI** or press **Shift–Command–L**. The panel shows a copy of the current draft. Choose **Use an example** to try a second note. **Back to my note** restores your original text, even if you edited the example. Practice results cannot replace a project draft.
2. For an immediate offline check, choose **Tidy spacing**. This uses text rules and requires no model. For your own note, check the preview and choose **Use in draft**. Undo returns the original text.
3. To use a model, choose a size. Check file size, memory budget and free disk. **Download** asks before contacting Ollama and its storage service. **Use an existing file** lets you select a matching GGUF in Finder. Confirm to verify and copy it into the sandbox. The Finder file stays read-only.
4. Choose **Local task** or **Codex limit**, then select a summary, tags, team suggestion, short reply or wording cleanup. Turn on **Allow local AI for this session** and choose **Run on Mac**. Closing the panel or locking the app clears the note from the panel and revokes consent.
5. Check names, dates, amounts and meaning. A suggested team is only a suggestion. The local model cannot assign a ticket, send a message, verify an account, execute a command or edit a file. Applying a result changes the draft in this window. Accepting a draft in a different app remains your decision.

**Prefer to skip the download?** Cancel the confirmation and carry on typing. There is no automatic installation or switch to another provider. You can remove a saved model with confirmation. If the existing file is a different quantisation or revision, its checksum will fail. A size or filename alone never authorises a model.

## Profiles

The [Swift catalogue](../Prototypes/MacPreview/Sources/LocalCompute/ModelPlanner.swift) is the source of truth. The website builds its examples from these same entries. Actual byte counts come from the [Ollama Qwen3 catalogue](https://ollama.com/library/qwen3). GB below are decimal file sizes. Memory budgets use MiB. A budget is the maximum growth the engine checks for during work, separate from the memory left free for macOS.

| Mac RAM for the usual suggestion | Qwen3 profile | Approximate download | Working memory budget |
| --- | --- | ---: | ---: |
| 8–15 GB | 0.6B | 523 MB | 1,280 MiB |
| 16–23 GB | 1.7B | 1.36 GB | 2,280 MiB |
| 24–31 GB | 4B | 2.50 GB | 3,840 MiB |
| 32–63 GB | 8B | 5.23 GB | 7,168 MiB |
| 64–127 GB | 14B | 9.28 GB | 12,288 MiB |
| 128–383 GB | 32B | 20.20 GB | 25,600 MiB |
| 384 GB or more, including 500 GB | 235B | 142.15 GB | 167,936 MiB |

AgentHub usually recommends at most 4B on an Intel processor. It checks the actual RAM, an estimate of free plus inactive pages, memory pressure, thermal state and Low Power Mode. It reserves 4–12 GiB of disk beyond a new model and 768 MiB to 8 GiB of system memory above a job budget. The recommendation can drop when other apps are active. If no profile is currently safe to run, a candidate may still be visible with a pause reason. Idle models are unloaded. A large profile can be slow on CPU even if it fits.

These estimates depend on the Mac's workload. The model must fit the minimum RAM for its profile, and its budget cannot exceed half of physical RAM. CPU work is limited to two threads on an 8 GB or Intel machine, three on 16 GB and up to four on larger Apple silicon machines. AgentHub samples memory growth and pressure as the engine works. A sudden allocation or a system memory spike can occur between checks. The limit is enforced by the app's checks.

## Build the optional engine

The normal package build needs no third-party Swift dependencies. It can run **Tidy spacing** and show model sizes. For actual inference use the steps below on a Mac with Xcode, Git and CMake 3.31.6. Use a clean, user-owned build directory. Run from the repository root. The Git fetch retrieves source code for the optional [llama.cpp runtime](https://github.com/ggml-org/llama.cpp/tree/5dc06f60e3f02e04ff3a571343f91a11529229d3), separate from any model.

```bash
cd Prototypes/MacPreview
base="$(mktemp -d "${TMPDIR:-/tmp}/AgentHubLocal.XXXXXXXX")"
pin=5dc06f60e3f02e04ff3a571343f91a11529229d3
git init -q "$base/source"
git -C "$base/source" remote add origin https://github.com/ggml-org/llama.cpp.git
git -C "$base/source" sparse-checkout init --cone
git -C "$base/source" sparse-checkout set cmake common src include vendor ggml
git -C "$base/source" fetch --depth=1 --filter=blob:none origin "$pin"
git -C "$base/source" checkout --detach FETCH_HEAD
bash Scripts/build-engine.sh "$base/source" "$base/engine"
export AGENTHUB_ENGINE="$base/engine"
bash Scripts/test.sh
bash Scripts/build.sh "$base/app"
open "$base/app/AgentHub Preview.app"
```

The engine script checks the pinned revision, builds static CPU libraries for arm64 and x86_64 and links the macOS Accelerate framework. It excludes servers, plugins and model download helpers. The app uses its own bounded transfer path. Inference reads an already verified file handle inside the sandbox, without a loopback model server. The loopback listener for OpenAI sign-in has a different purpose.

## Test with existing weights

The regular tests use small synthetic inputs. An optional integration check requires a matching local Qwen3 1.7B GGUF. Supply your own path only when you want to run the test. Set `AGENTHUB_TEST_COPY=1` to create a temporary test copy, verify the quota route, remove that test copy and recheck the original. Leave this variable unset to test direct, read-only inference only.

```bash
AGENTHUB_TEST_GGUF="/absolute/path/to/your/matching.gguf" \
AGENTHUB_TEST_ALL_JOBS=1 AGENTHUB_TEST_COPY=1 bash Scripts/test.sh
```

A live check needs normal memory pressure and sufficient headroom. Let the Mac finish other heavy work first. Input is limited to 1,200 characters and 3,000 UTF-8 bytes, with a further token limit. Keep secrets, private messages, recovery phrases and sensitive project details out of notes. A generated result is unverified text, including when it appears confident.

## Transfer boundaries

The initial request goes to `https://registry.ollama.ai` for the selected SHA-256 digest. The registry may return the file directly or send a single HTTP 307 redirect to `dd20bb891979d25aebc8bec07b2b3bbc.r2.cloudflarestorage.com`. [ModelDelivery](../Prototypes/MacPreview/Sources/LocalCompute/ModelDelivery.swift) requires the exact HTTPS host, selected blob path and expected set of signed request parameters. It builds a fresh GET request and keeps the temporary delivery URL out of the app’s log messages and saved settings. The service validates its own signed parameters. No project data or account details are attached.

Other hosts, additional redirects, unexpected lengths and encodings, partial responses, authentication requests and wrong hashes stop the transfer. If the service changes its delivery address, use Finder import until the catalogue and host are reviewed again. There is no automatic retry.

### Optional delivery test

Only run the following command if you want to transfer **522,640,096 bytes**. Run inside `Prototypes/MacPreview` with the engine environment variable set as above. The test uses a unique temporary folder, rechecks the installed file through the app's verifier and removes its copy. The default test run never enables this download.

```bash
AGENTHUB_TEST_DOWNLOAD_06B=YES swift test --filter 'TransferTests/confirmedCatalogueDownload'
```

Read the [security review](SECURITY_REVIEW_051.md) and [runtime notices](../Prototypes/MacPreview/Support/Licenses/llama.cpp/LICENSE). Model weights have their own terms and are not included in the repository or app.
