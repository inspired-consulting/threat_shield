# Upgrade Elixir, Phoenix, and LiveView

**Status:** in progress. Last updated 2026-12-14.

The upgrade is done in three pull requests, deployed one after the other. Each step was
tried in a copy of the repository on 2026-12-14, and all 199 tests passed. The trial did
not cover the app in a browser, the Docker build, or production.

| | Before | Target |
|---|---|---|
| Elixir / OTP | 1.20.4 / 29.1.1 | 1.20.5 / 29.2 |
| Phoenix | 1.7.24 | 1.8.18 |
| LiveView | 0.20.17 | 1.2.16 |
| phoenix_html | 3.3.4 | 4.4.0 |

Elixir 1.21 is only a release candidate and is not used.

## Step 1: Elixir, OTP, and minor updates

- Set the new versions in `.tool-versions`, `Dockerfile`, `Dockerfile.tests`,
  `.github/workflows/test.yml`, `README.md`, and `AGENTS.md`.
- Run `mix deps.update --all` within the current version limits. This includes
  Phoenix 1.7.26 with its security fixes.

## Step 2: LiveView 1.2 and phoenix_html 4

Go directly from 0.20 to 1.2. Phoenix stays on 1.7 in this step.

- **Form errors:** LiveView 1.0 removed `phx-feedback-for`. In `input/1` in
  `core_components.ex`, show errors only when `used_input?/1` is true, and remove the
  `phx-no-feedback` classes and the variant in `assets/tailwind.config.js`. Without this,
  forms show errors on fields that the user has not touched. No test detects this yet, so
  add one.
- **Current password:** add the virtual field `current_password` to `User` and cast it in
  `validate_current_password/2`. Without this, the settings page shows no message for a
  wrong password.
- **Tests:** replace `floki` with `lazy_html`. Replace the five `:fl-contains` selectors
  with the text filter of `element/3`.
- **Check by hand:** forms, dialogs, flash messages, AI suggestions, the charts on the risk
  board, and login.

## Step 3: Phoenix 1.8 and cleanup

- Update Phoenix to 1.8 and `phoenix_live_dashboard` to 0.9.
- Use `use Gettext.Backend` and `use Gettext, backend: ...`. Gettext stays on 0.26, because
  Timex 3.7 does not allow 1.x.
- Fix the remaining compiler warnings in our code: `live_flash/2` in `user_login_live.ex`,
  the `links` slot and the missing `for` in `ts_components.ex`, and the comparison with
  `nil` in `risk_analytics.ex`.
- Update the version numbers in `AGENTS.md`.

## Not included

- **Tailwind 4:** a separate migration with visual risk. Version 3 still works.
- **Defaults for new Phoenix 1.8 apps** (daisyUI, magic links, new layouts).

## Deployment

Each merge to `main` deploys to production. The upgrade has no database migrations, so a
revert of the merge is enough to roll back.
