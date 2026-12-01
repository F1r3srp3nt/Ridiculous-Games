# Ridiculous Games

The game monorepo of **Ridiculous Interactive** — *a Hakmi Capital Group production*.

Free, ad-free, replayable games built to be as fun to **watch** as they are to play:
streamer-first, reaction-friendly, local-first.

| Game | Status | Engine | Platforms |
|---|---|---|---|
| [Grandma Heard That!](Games/Grandma-Heard-That/README.md) | 0.1.0 — playable vertical slice (in development) | Godot 4.3 / GDScript | iOS & iPadOS first; Android later |

## Repository layout

```
Ridiculous-Games/
├── Games/                       # one fully independent folder per game
│   └── Grandma-Heard-That/
│       ├── Game/                # the Godot project (project.godot lives here)
│       ├── iOS/                 # icon generation, Xcode export tooling, notes
│       ├── Android/             # placeholder — not distributed yet
│       ├── Assets/              # source art & the audio generator
│       ├── Tests/               # headless test runner, unit + integration tests
│       ├── Documentation/       # plan, architecture, rounds, build, tests, limitations
│       ├── VERSION              # this game's own version
│       └── README.md
├── Shared/                      # small, reusable modules (source of truth)
│   ├── Audio/                   # microphone loudness pipeline (privacy-preserving)
│   ├── GameCore/                # atomic JSON save store
│   ├── StreamerKit/             # streamer HUD options + local "moments" hub
│   └── tools/sync_shared.sh     # vendors Shared modules into a game
├── Branding/                    # studio identity notes and marks
└── .github/workflows/           # one path-filtered workflow set per game
```

## Rules of the house

- **Every game is independent.** Own folder, own `VERSION`, own export presets, own CI
  workflows (path-filtered so other games never trigger them), own release tags
  (`<game-slug>/vX.Y.Z`).
- **Shared code is vendored, not linked.** Godot can only load files inside a project, so
  `Shared/tools/sync_shared.sh Games/<Game>` copies the modules a game lists in
  `Game/shared/MODULES`. A game updates its copy deliberately; CI checks it is in sync.
  Shared modules stay small and engine-idiomatic — no premature frameworks.
- **Streamer-first, player-first.** No advertisements, no mandatory purchases, no
  compulsory accounts, no promotional pop-ups, no commercial music. Original or properly
  licensed assets only.
- **Local-first.** Games run offline. Nothing is sent anywhere without an explicit,
  documented, opt-in feature.
- **Honest status.** Documentation states what was actually built, run and verified —
  and what was not.

## Branches and releases

Work happens on feature branches with pull requests. Nothing is merged to `main`,
published to a store, or connected to paid/production services without explicit
authorization.
