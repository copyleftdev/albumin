# Albumin: formal spec

> This is v1, which the code in `../src` follows. The planned v2, with signed results from authors and a threat model, is in [`v2/`](v2/README.md).

A TLA+ model of a thin package registry for [Blood](https://blood-lang.org). The index is a GitHub repo, and installs still go through `blood pkg add`, pinned to a commit. The implementation is in `../src`.

## How a release gets listed

1. The author adds a `.albumin` file and pushes a version tag.
2. A job **pins** the tag to a commit. The pin never changes, even if the tag moves.
3. The commit is **crossmatched**: built and tested in a throwaway runner with no secrets and no write access.
4. A **waiting period** runs from the pin.
5. If the release adds permissions, **a person approves that exact commit**.
6. A job **lists** it, with its true permissions and the evidence.
7. Each new Blood release triggers a new crossmatch, and the result is added to the record.

## What it promises

| | Promise |
|---|---|
| S1 | The commit on offer is the commit that was pinned |
| S2 | Published evidence is what a runner reported for that very commit |
| S3 | Published permissions are the true ones, even if the package lies |
| S4 | Added permissions were approved by a person who saw that commit |
| S5 | Nothing is listed before its waiting period ends |
| S6 | Pins, records and evidence never change. No job undoes a yank or an opt-out |
| S7 | A listing is never of a yanked or opted-out package, and is compared with the nearest lower version still on offer |
| L1 | Every pinned version ends up listed with current evidence, or has a visible reason why not |

**Not promised:** that a listed package is safe. Malicious code can make its own tests pass, and `PassMeansHonest` shows it. Don't display a "safe" badge.

## Rules the implementation must follow

Each has a mutant in `Mutants.tla` that breaks it, and TLC catches every one.

- Check out the pinned commit, never the tag.
- Read permissions in a trusted job that doesn't run package code. Ignore what the runner says about them.
- Tie an approval to a commit, not to a version.
- When a push to the index is rejected, start again. **Never `git pull --rebase && git push`**: it writes a decision made from old data.
- Leave yanked versions out when comparing permissions.
- Start the waiting period at the pin. A tag's own date can be forged.

## Choices

- A first release that asks for any permission needs a review.
- Opting out stops new listings, keeps old records, and is final.
- A yank is final.
- A pinned version can't be corrected by moving the tag. The author publishes a new version.

## Run it

```sh
./check.py          # about a minute, 15 runs side by side
./check.py --deep   # a larger model, takes minutes
```

Needs Java, Python 3 and `tla2tools.jar` at `~/.local/lib/` (or set `TLA_JAR`).

| File | |
|---|---|
| `Albumin.tla` | The design |
| `Properties.tla` | The promises, written without the design's own helper rules (except in L1) |
| `Mutants.tla` | Deliberate mistakes, and the state reduction |
| `check.py` | Runs TLC and compares each result with what should happen |

## Limits

TLC checks every state of small models: up to 2 versions, 3 commits, 2 toolchains, 2 jobs and 1 permission, though not all at once. It isn't a proof for every size. Also left out:

- several packages sharing one index
- how the `.albumin` file is found
- a crashed runner, a flaky test or a runner that never finishes
- a compromised maintainer, reviewer, index job or GitHub itself
- whether a reviewer's judgement is right
