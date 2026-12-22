# AgentHub development snapshot · 22 December 2026

This branch preserves work in progress. The published preview is on [main](https://github.com/12kareem2323-png/agenthub-mac-preview/tree/main). The older tour, guide and generated demo inherited from main can differ from this source.

## Where to resume

- The Mac project lives in [Prototypes/MacPreview](Prototypes/MacPreview). Follow the [build instructions](README.md#build-and-verify) in the app README.
- The [iPhone and iPad project](Prototypes/PhonePreview/README.md) includes the project-name import flow, opt-in local name storage and the UI test target.
- [Showcase](Showcase) contains the editable site and interactive demo. Some 0.6 media and iPad checks were still in progress when this snapshot was taken.
- [Core](Core) is a separate Swift package. It preserves the offline configuration reader, registry and unfinished command-line tool from the second worktree. It is separate from the production app. Credits and licensing for the reader are in [Core/Vendor/ConfCore](Core/Vendor/ConfCore).

## Check the Core package on a Mac

```sh
cd Core
swift test
swift build --product agenthub-check
python3 Checks/test_cli.py "$(swift build --show-bin-path)/agenthub-check"
```

This source snapshot omits private workspaces, project data, login material, locally built applications and machine-specific caches. Keep private files out of this public branch. Use a separate branch for further development.
