# Albumin v2: a model with hostile authors

In v2 authors test their own releases with a workflow Albumin owns, GitHub signs the result, and the registry checks it. **Signed results are only a design.** The code in `../../src` follows the v1 spec in `..`, plus the repository ID check from this one.

Read [THREATS.md](THREATS.md) first.

## New promises

On top of v1's:

- Nothing is pinned from a repository whose ID is not the registered one.
- A signed result counts only if it comes from our trusted workflow, on GitHub's machines, in the registered repository, for the pinned commit.
- A listing never rests on a signed pass that the registry's own test contradicts.
- Every pinned version still settles if its author never sends anything.

Not promised: that a signed pass is true, or that revoking the workflow unlists anything. TLC shows an example of each.

## Run it

```sh
./check.py          # 22 runs, about 30 seconds
./check.py --deep   # two larger models
```

`Albumin2.tla` is the design, `Properties2.tla` the promises, `Mutants2.tla` 13 deliberate mistakes.

## Limits

Small models only: up to 2 versions, 3 commits, 2 toolchains and 2 jobs, not all at once. The registry's check of the repository ID is one step here. In code the tags must be read before the ID.
