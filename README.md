# Bugsitter for GitHub Actions

Replays your site's plain-English checks in a real browser, on every push and every pull request.
The checks were recorded once on your Mac by [Bugsitter](https://bugsitter.com); CI replays them
without AI, so it needs no model and no API key. Results show on the run's page, the full report is
kept as an artifact, and with an upload token every run goes to
[Bugsitter Cloud](https://bugsitter.com/cloud.html).

```yaml
- uses: actions/checkout@v4
- uses: bugsitter/action@v2
  with:
    cloud-token: ${{ secrets.BUGSITTER_CLOUD_TOKEN }}   # optional
```

Commit your site's `bugsitter/` folder (with `cache/`, the recordings) first. In the Mac app,
**Add Workflow** in a site's Data tab writes a workflow for you; so does `bugsitter ci github`.

## Check the live site

```yaml
name: Bugsitter
on:
  push:
    branches: [main]
  schedule:
    - cron: "0 */6 * * *"
  workflow_dispatch:

jobs:
  sit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: bugsitter/action@v2
        with:
          env: production
          cloud-token: ${{ secrets.BUGSITTER_CLOUD_TOKEN }}
```

## Check a pull request before it ships

Build your app, start it, and point the checks at it. Recordings open pages relative to the site's
address, so the same checks run against the build.

```yaml
name: Bugsitter · pull request
on:
  pull_request:

permissions:
  contents: read
  pull-requests: write # for the comment

jobs:
  sit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm ci && npm run build
      - uses: bugsitter/action@v2
        with:
          start: npm run preview -- --port 4173
          url: http://127.0.0.1:4173/
          cloud-token: ${{ secrets.BUGSITTER_CLOUD_TOKEN }}
```

On a pull request, the action writes the result as a comment and edits that same comment on every
new push: whether the checks work, the commit, the address tested, the checks that didn't work with
the reason, the requirements the run proved or broke ("6 of 7 proven · breaks R5", when checks
carry `@R` tags), and links to the run on Bugsitter Cloud, the run's summary and the report. A pull request
from a fork gets a read-only token, so there the results stay on the run's summary page.
`comment: false` turns the comment off.

## Inputs

| Input | Default | What it does |
|---|---|---|
| `project` | `.` | The folder that holds your site's `bugsitter/` folder. |
| `env` | the config's `default_env` | The environment from `bugsitter/config.yaml`. |
| `url` | | Test this address instead of the environment's. |
| `start` | | A command that starts your app in the background first. |
| `wait-for` | `url` | An address to wait for before the checks run. |
| `wait-timeout` | `120` | Seconds to wait for it. |
| `grep` | | Only checks whose feature or name contains this text. |
| `tags` | | Only checks with these tags (comma-separated). |
| `parallel` | `3` | How many checks run at once. |
| `ai` | `false` | Let Claude Code learn and repair checks in CI (needs `ANTHROPIC_API_KEY` and Claude Code). |
| `strict` | `true` | Fail the job when a check can't be finished or Bugsitter isn't sure, not only when one looks broken. |
| `args` | | More options for `bugsitter run`. |
| `cloud-token` | | A Bugsitter Cloud upload token: the run uploads check by check as it goes. |
| `comment` | `true` | On a pull request, write the result as a comment and edit it on later runs (needs `pull-requests: write`). |
| `comment-key` | the workflow, job and report name | Tells comments apart when several Bugsitter steps run on the same pull request. |
| `report` | `true` | Keep the run's report as an artifact. |
| `report-name` | `bugsitter-<job id>` | The artifact's name. |
| `version` | `2` | The command line: `2` (the newest 2.x), `2.6`, `2.6.2`, or `latest`. |

## Outputs

`passed`, `failed`, `unfinished` (blocked or not sure), `total`, `run-folder` (with `report.html`,
`junit.xml`, `ctrf.json` and `summary.json`), `cloud-url`, and `version`.

The job fails when a check looks broken, and (unless `strict: false`) when one can't be finished or
Bugsitter isn't sure. A false pass is the worst bug: a check Bugsitter isn't sure about doesn't pass.

## Only install

To run your own `bugsitter` commands:

```yaml
- uses: bugsitter/action/setup@v2
- run: bugsitter run --project . --no-ai --grep Checkout
```

`setup` takes `version` and `browser` (`false` to skip downloading the browser).

## Bugsitter Cloud

On [cloud.bugsitter.com](https://cloud.bugsitter.com), open your project's **Upload tokens** tab and
create a token. Add it to your repository as the secret `BUGSITTER_CLOUD_TOKEN`, then pass it as
`cloud-token`. Each run shows there with its commit and branch, every check's steps and
screenshots, visual changes, and each check's history.

Runs on Linux and macOS runners. The Bugsitter command line comes from
[danielwanja/bugsitter-releases](https://github.com/danielwanja/bugsitter-releases).
