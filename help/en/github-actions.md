# Build with GitHub Actions

Have GitHub build and test your project on its own computer (a runner) each time you push. Push a version tag and it also makes the installer and attaches it to a draft release.

`lumi ci init` writes the workflow file this needs. It is available from lumiStudio 0.4.0.

## Get started

Your project must be in a Git repository on GitHub. Run this in the repository's folder:

```console
lumi ci init
git add .github/workflows/lumi.yml
git commit -m "Build with GitHub Actions"
git push
```

The first line writes `.github/workflows/lumi.yml` at the top of the repository and lists the projects it found.

```text
  build Shop
  tests ShopTests
  wrote C:\Work\Shop\.github\workflows\lumi.yml
ci: ok
```

After the push, open the **Actions** tab of the repository on GitHub to watch the run. The first run takes longer because it downloads and installs lumi. Later runs use a cached copy.

Do not commit the `out` folder. Projects created in the IDE already have it in `.gitignore`.

## What runs when

| When | What it does |
|---|---|
| Push to a branch | Build, test |
| Pull request | Build, test |
| Push a tag that starts with `v` | Build, test, make installers, draft a release |
| **Run workflow** on the Actions tab | Build and test the branch you select |

**Run workflow** appears once the workflow file is on the default branch.

A build error or a failed test fails the run, and the message appears at its line under **Files changed** in the pull request.

## Which projects are included

lumi finds every `.lumiproj` in the folder you name and below. It skips `out`, `node_modules` and folders whose names start with a dot.

| Project | Build | Test | Installer |
|---|---|---|---|
| Program (`.fpr`) | Yes | | Yes |
| Package (`.fpk`) | Yes | | |
| Test project that uses `LumiTests` | Yes | Yes | |
| Program with a `sign` section | Yes | | No (LUMI0092) |
| Service project | No (LUMI0091) | | |

To include only some of a repository's projects, name a folder. The file still goes to the top of the repository.

```console
lumi ci init apps\Shop
```

## See the test results

If there is a test project, the run has a `test-results` file under **Artifacts**. It holds one JUnit XML file for each test project.

A test that says nothing for 120 seconds is stopped and counts as a failure. If a test needs longer, set the limit in seconds in the test project's `.lumiproj`:

```json
"testTimeout": 300
```

The runner cannot reach your databases or internal servers. Put tests that need them in a separate project and leave it out of the workflow.

## Make a release

1. Change `version` under `versionInfo` in the `.lumiproj` to the new version and commit it.
2. Make a tag with the same version and push it.

   ```console
   git tag v1.2.0
   git push origin v1.2.0
   ```

3. When the run ends, a draft appears under **Releases**. Check the installer and the notes, then click **Publish release**.

The installer's version comes from `versionInfo`, not from the tag. If you skip step 1, the `v1.2.0` release gets an installer with the old version.

Only people who can write to the repository see the draft.

## If you sign your code

A program with a `sign` section is only built, because its certificate is not on the runner. Make its installer with `lumi package` on the computer that has the certificate, and upload it to the release yourself.

## Change the workflow

You can edit `lumi.yml` freely. lumi does not write it again.

### Add a project

Add a step like the others after the build steps. Give the folder from the top of the repository.

```yaml
      - name: 'Build Admin'
        run: |
          lumi build 'apps/Admin' --format=github
```

If you have not edited the file, it is easier to make it again. `--force` overwrites the current file.

```console
lumi ci init --force
```

### Check the code

```yaml
      - name: Check the code
        run: |
          lumi lint 'Shop' --format=github
          if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
          lumi format 'Shop' --check --format=github
```

`lumi format --check` fails if a file is not formatted.

### Build only the main branch

```yaml
on:
  push:
    branches: ['main']
    tags: ['v*']
```

This replaces the `push` part and leaves `pull_request` and `workflow_dispatch` as they are.

### Move to a newer lumi

The runner installs the version in `LUMI_VERSION`. When you update lumiStudio on your computer, change it too.

```yaml
env:
  LUMI_VERSION: '0.4.0'
```

## Troubleshooting

**The install step fails with `no lumi release ...`**
There is no release for that `LUMI_VERSION`. Use a version from the [list of releases](https://github.com/civilian7/lumiStudio/releases).

**It builds on your computer, but the runner cannot find a unit or a file**
A file is not committed, or `paths` points outside the repository. Clone the repository into another folder and run `lumi build` there to see the same error. Packages added with `lumi lib add` are not on the runner either.

**`lumi.yml is there already` (LUMI0090)**
The repository has the workflow. Add `--force` to overwrite it.

**`no project to build here` (LUMI0090)**
There is no `.lumiproj` in the folder or below, or only service projects.

**The push is refused because of the `workflow` scope**
The token you sign in to GitHub with may not change workflows. With the GitHub CLI, add the scope with `gh auth refresh -s workflow`.

**The release draft is not made**
See whether a release for the tag exists. If so, delete it and run the failed job again.

**The run stops at 30 minutes**
That is the job's time limit. If your build needs longer, raise `timeout-minutes`.

## Cost

For private repositories, GitHub counts the run time against your plan's usage. Windows runners use it up faster than Linux ones. See GitHub's [billing page for Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions) for current prices.
