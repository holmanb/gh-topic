# TODO

## Support cross-fork checkouts

```bash
$ gh topic goto 581
gh-topic: cross-fork PRs are not supported yet (PR 581's head branch state-deltas lives on a fork)
```

## Add 'list' subcommand

To list available branches (i.e. PR wasn't opened yet)

| PR # | Branch Name    | Path (fully qualified)      |
| ---- | -------------- | --------------------------- |
| 119  | my-branch      | ~/.local/share/my-branch    |
| NNN  | other-branch   | ~/.local/share/other-branch |

## Fix gc

It doesn't work?

Also, this should be audited for safety - user data should never be deleted.

## gh setup

Can this be handled automatically?

```
$ gh co 581
X No default remote repository has been set. To learn more about the default repository, run: gh repo set-default --help

please run `gh repo set-default` to select a default remote repository.
```
