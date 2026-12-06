# Contributing to MediaTok-iOS

This document describes how you can contribute to MediaTok-iOS (`existentialconflicts/MediaTok-iOS`). Please read it carefully.

**Table of Contents**

* [What contributions are accepted](#what-contributions-are-accepted)
* [Build instructions](#build-instructions)
* [Repository guidelines](#repository-guidelines)
* [How to get your pull request accepted](#how-to-get-your-pull-request-accepted)
  * [Keep your pull requests limited to a single issue](#keep-your-pull-requests-limited-to-a-single-issue)
  * [Don't mix code changes with whitespace cleanup](#dont-mix-code-changes-with-whitespace-cleanup)
  * [Keep your code simple!](#keep-your-code-simple)
  * [Test your changes!](#test-your-changes)

## What contributions are accepted

We appreciate contributions fixing bugs, improving localization, and enhancing MediaTok-iOS features. Please push changes to your fork and [submit a pull request][pr].

Before submitting a PR:
* Ensure pure `LF` (`\n`) line endings in all modified source, config, and script files.
* Ensure Swift 6.3 `-warnings-as-errors` compliance and zero `UIAlertController`/`UIAlertAction` usages under `MediaTok/`.
* Run the repository static checks (`PostboxImportCheck.py`, `MediaTok/Strings/check.py --strict`, `MediaTok/Strings/tests/test_tools.py`, `git diff --check`).

## Build instructions

See the [README.md][build_instructions] and `.github/workflows/build.yml` for details on the Xcode 27 / Bazel 9.2.0 build environment.

## Repository guidelines

`existentialconflicts/MediaTok-iOS` maintains a single-root-commit `master` history. When rebasing or preparing changes:

    git remote add upstream https://github.com/existentialconflicts/MediaTok-iOS.git
    git fetch upstream master
    git rebase upstream/master

For more info, see [GitHub Help][help_fork_repo].

## How to get your pull request accepted

We want to keep MediaTok-iOS fast, clean, and reliable for all users.

### Keep your pull requests limited to a single issue

Pull requests should stay focused on one bug fix or feature improvement so diffs remain easy to review.

### Don't mix code changes with whitespace cleanup

Avoid unrelated whitespace reformatting alongside functional changes.

### Keep your code simple!

Please keep your code clean and straightforward with descriptive symbol names:

* `opacity` instead of `o`
* `placeholder` instead of `ph`
* `myFunctionThatDoesThings()` instead of `mftdt()`

### Test your changes!

Before you submit a pull request, run all available static checks and test your changes thoroughly so MediaTok-iOS builds cleanly without regressions.

[//]: # (LINKS)
[help_fork_repo]: https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/working-with-forks
[pr]: https://github.com/existentialconflicts/MediaTok-iOS/compare
[build_instructions]: https://github.com/existentialconflicts/MediaTok-iOS#readme
