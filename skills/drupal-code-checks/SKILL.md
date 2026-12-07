---
name: drupal-code-checks
description: Use when running or writing Drupal tests and code checks in a DDEV project - PHPUnit (Unit, Kernel, Functional, FunctionalJavascript), phpcs coding standards, phpstan, and cspell spelling - the way drupal.org GitLab CI runs them, including proving that a new test fails without the fix. Works inside the DDEV web container and on the host.
---

# Drupal code checks

Run the checks drupal.org's GitLab CI runs, locally, before you call a change done.
`checks.sh` (next to this file) works in the DDEV **web container**, where a coding
agent started with `ddev claude` runs, and on the **host** (it then runs itself in the
container with `ddev exec`). Run it from the project root. Paths are relative to the
project root, such as `web/modules/contrib/ai`.

```bash
S=.agents/skills/drupal-code-checks   # or .claude/skills/drupal-code-checks

bash $S/checks.sh all     web/modules/contrib/ai        # phpcs + phpstan + cspell
bash $S/checks.sh phpcs   web/modules/contrib/ai
bash $S/checks.sh phpstan web/modules/contrib/ai
bash $S/checks.sh cspell  web/modules/contrib/ai
bash $S/checks.sh phpunit web/modules/contrib/ai/tests/src/Kernel/SomeTest.php
bash $S/checks.sh phpunit web/modules/contrib/ai/tests/src/Kernel/SomeTest.php --filter testSomething
bash $S/checks.sh fjs     web/modules/contrib/ai/tests/src/FunctionalJavascript/SomeTest.php
```

What each check uses:

| Check | Configuration |
|---|---|
| phpcs | The project's `phpcs.xml(.dist)` when it has one, run from the project folder. Otherwise CI's default: the `Drupal` standard on PHP, YAML and info files. |
| phpstan | The project's `phpstan.neon(.dist)` when it has one. Otherwise CI's default: level 0, plus `phpstan-baseline.neon` if the project has one. |
| cspell | Set up as the CI job does: the project's `.cspell.json` (else the template's), filled in by gitlab_templates' `prepare-cspell.php` (core's dictionaries, the module's name, `.cspell-project-words.txt`), run with core's cspell version. A word that is right but unknown goes into `.cspell-project-words.txt`, one per line. |
| phpunit | `phpunit.xml` in the project root (`SIMPLETEST_DB`, `SIMPLETEST_BASE_URL=http://web`). Browser output goes to `web/sites/simpletest/browser_output`. |
| fjs | The same, plus chromedriver on port 4444 driving the system Chromium, headless, with Xvfb on `:99` for tests that turn headless off (`MINK_DRIVER_ARGS_WEBDRIVER`). |

**require-dev packages.** CI installs the project's `require-dev` packages (optional
integrations such as `token`, `tool` or `search_api`). When some are missing, phpstan
reports "unknown class" errors that CI does not, and tests that need them fail or are
skipped. `checks.sh phpstan` lists the missing ones and the `composer require --dev`
line; ask the user before you run it, because it changes the project's `composer.json`.

## Which test to write

| Type | Use for | Base class |
|---|---|---|
| Unit | A class on its own, with mocks. Fastest. | `Drupal\Tests\UnitTestCase` |
| Kernel | Services, entities, config, plugins, hooks; a database but no HTTP. | `Drupal\KernelTests\KernelTestBase` |
| Functional | Pages, forms, routes, access, through HTTP without JavaScript. | `Drupal\Tests\BrowserTestBase` |
| FunctionalJavascript | AJAX, JavaScript behaviours, anything that needs a real browser. | `Drupal\FunctionalJavascriptTests\WebDriverTestBase` |

Pick the lowest type that can show the bug. Rules that CI and reviewers check:

- Put tests in `tests/src/<Type>/`, namespace `Drupal\Tests\<module>\<Type>`, and set
  `protected $defaultTheme = 'stark';` in browser tests.
- Tag every test with the module's group, both `@group <module>` in the docblock and
  `#[Group('<module>')]`. On an issue branch, drupal.org CI often runs FunctionalJavascript
  tests only when they carry `@group <issue number>`: check the project's
  `.gitlab-ci.yml` or its testing docs.
- In FunctionalJavascript tests, never `sleep()`. Wait on state:
  `waitForElementVisible()`, `waitForField()`, `assertWaitOnAjaxRequest()`,
  `assertJsCondition()`.
- Assert what the issue is about (the text a user sees, the stored value), not only that
  the page loads.

## Prove that the test catches the bug

A test that passes with and without the fix protects nothing. Before you finish:

1. Run the new test on your branch: it passes.
2. Put back only the changed source files from the target branch, keep the test, and run it
   again: it must **fail**.
   ```bash
   git -C web/modules/contrib/ai stash push -- src/   # or: git checkout <target> -- <changed source files>
   bash $S/checks.sh phpunit web/modules/contrib/ai/tests/src/Kernel/NewTest.php   # expect FAIL
   git -C web/modules/contrib/ai stash pop
   ```
3. Run the whole test class (and the tests of the code you touched) once more.

Report the numbers ("12 tests, 48 assertions, OK") and say which deprecations also appear
on the target branch, so they are not mistaken for new problems.

## CI on drupal.org

Contrib projects use the GitLab CI templates: phpcs, phpstan, cspell, eslint, stylelint and
phpunit, often on the previous and next Drupal minor too. `checks.sh all` covers phpcs,
phpstan and cspell. eslint and stylelint use core's Node tooling and configuration: run
`yarn install` in `web/core`, then core's lint scripts from `web/core/package.json` against
the module's files (the flags differ between core versions, so read the scripts first).

Read a failing CI job's log before guessing: the job name says which check failed.

## When something is missing

`checks.sh` needs `drupal/core-dev` (phpunit, phpcs, phpstan), `jq`, Node (`npx`, for
cspell) and internet access (cspell downloads its set-up from gitlab_templates), and for
`fjs` Chromium, chromedriver, Xvfb and `xdpyinfo` in the web container. The
drupal-dev-setups installers add them. In another DDEV project, add
`.ddev/web-build/Dockerfile.dev-tooling` with
`RUN apt-get update && apt-get install -y chromium chromium-driver xvfb x11-utils` and run
`ddev restart` on the host (a restart cannot be done from inside the container).
