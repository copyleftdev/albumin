# Albumin

A thin package registry for [Blood](https://blood-lang.org) that lives in a GitHub repository. Albumin is the protein that carries almost everything in blood. This carries packages.

There is no server and no new package manager. The index is JSON files in this repository, GitHub Actions does the work, and users install with an ordinary `blood pkg add` line fixed to the commit that was tested. [PACKAGES.md](PACKAGES.md) lists what is on offer, and [the website](https://copyleftdev.github.io/albumin/) shows it.

> A listed package has passed its own tests. That does not make it safe: malicious code can pass its own tests too.

## List your package

1. Put a `.albumin` file next to `package.blood` in the root of a public GitHub repository:

   ```json
   { "name": "mylib", "category": "networking", "contact": "@you" }
   ```

   `name` must match `package.blood`. The rest is optional.
2. Add the topic `blood-albumin` to the repository, under **About** on its GitHub page.
3. Push a version tag such as `v1.0.0`.

The hourly job looks for the topic and then reads the file. The topic only helps it find you: without the file, nothing is listed. You can also skip the topic and open a pull request made with `albumin add you/mylib`.

Then each release is:

- **pinned** to its commit, if the repository is still the one that was registered. Albumin checks GitHub's permanent ID, so a stranger who takes over the name gets nowhere. Moving the tag later changes nothing, so publish a new version instead.
- **crossmatched**: `blood check` and `blood test` on a throwaway runner. A package without tests fails. This is repeated for every new Blood release.
- **held for 72 hours**, so there is time to notice a stolen account.
- **reviewed by a person**, only if it asks for more permissions than the last version. Native code counts as a permission, and so do the needs of its dependencies. A first release is compared with none.
- **listed**.

A new package starts at its newest tag. After that, only versions above the highest pinned one are picked up.

## Check it yourself first

Optional. This runs the same tests in your own repository, and tells you in every pull request when users will be asked for more permissions. Save it as `.github/workflows/albumin.yml`:

```yaml
name: albumin
on:
  pull_request:
  push: { branches: [main], tags: ["v*"] }
permissions: {}
jobs:
  crossmatch:
    uses: copyleftdev/albumin/.github/workflows/crossmatch.yml@COMMIT
```

Replace `COMMIT` with a full commit hash from this repository, not a branch, so that nobody can change what runs in yours. Never add `secrets: inherit`. The workflow needs no secrets and no permissions, and works for public repositories only.

The registry does not read the result. It runs everything again itself.

## Run it

```sh
blood build -o albumin
./albumin status                                   # where each release stands
./albumin approve OWNER/REPO VERSION COMMIT        # after reading that commit
./albumin yank OWNER/REPO VERSION                  # for good
./albumin opt-out OWNER/REPO                       # for good, old records stay
```

People make these changes in pull requests. `check.yml` runs `albumin verify`, which rejects any change that rewrites a record.

## Set it up

1. Push this to a public GitHub repository and allow Actions to run.
2. Protect the default branch from force pushes and deletion, so that history cannot be rewritten. In an organization, also require a review and the `index` check, and let GitHub Actions bypass that, because the hourly job pushes to the branch. A personal repository does not allow this bypass, so there it is up to you to merge only what has passed `index`.
3. Run the `index` workflow once by hand.

Anyone who can push to the branch, or change the workflows, can change the registry.

When a new Blood comes out, run `.github/add-toolchain.sh VERSION` and merge the change. It checks the download's hash and GitHub's signature on the release. That shows the file has not changed since it was published, not that Blood itself is safe. Every listed package is then tested again. Nothing is installed whose hash is not in `.github/toolchains`.

## How it is checked

| | |
|---|---|
| `spec/` | The TLA+ design, checked with TLC, and the [threat model](spec/v2/THREATS.md) |
| `src/core.blood` | The same rules as code. All changes go through it |
| `src/audit.blood` | The promises, written separately from the rules |
| `src/model_tests.blood` | Runs the real rules through every reachable state of a small registry |
| `e2e.sh` | The real program on real Git repositories, including a lost race and a stolen name |

The website is in `site/`. `npm ci && npm run build` there writes it to `docs/`, which GitHub Pages serves. It has no server and only reads the public index.

```sh
blood check && blood lint && blood test
./e2e.sh          # needs jq
```

The code differs from the spec in one way. A result is stored as soon as it arrives, not when the release is listed, so a failed test isn't repeated every hour. It counts as published once the release is listed.

## Limits

- Only packages in the root of a repository, with `vX.Y.Z` tags.
- One result per release and Blood version. If a flaky test fails, publish a new version or wait for the next Blood release.
- At most 50 crossmatches an hour.

## License

[MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option.
