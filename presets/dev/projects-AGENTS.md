# Projects

Every repo lives at `~/Projects/<org>/<repo>`, where `<org>` is the lowercase GitHub owner of its `origin` remote.

| Folder | Holds |
|---|---|
| `fmtod/` | FmTod and FmTod2 repos (one org split across two GitHub accounts), plus anything MyListerHub-related without a remote: ops scratch, backups, assessments |
| `viicslen/`, `viicslen-nix/`, `gitura-app/` | Repos owned by that GitHub account |
| `third-party/` | Clones of repos we don't own |
| `misc/` | Everything else without a remote, plus archives (`gitura-old.bundle`) |

## Worktrees

New linked worktrees live at `~/Projects/.worktrees/<repo>/<branch>`, one tree for every org. Worktrunk (`worktree-path = "~/Projects/.worktrees/{{ repo }}/{{ branch | sanitize }}"`), workmux and T3 Code all use this folder, so create worktrees with `wt` and the layout holds. Older worktrees may still sit at `<org>/.worktrees/<repo>/<branch>`.

When moving a repo or worktree, run `git worktree repair <new worktree paths…>` from the owning repo afterwards; worktree links are absolute paths.

## Legacy `~/Development`

`~/Development` holds only symlinks from each old path to its new home, so threads and tools that recorded old paths keep resolving. Write new paths under `~/Projects`; the symlinks are temporary.
