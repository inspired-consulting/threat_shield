# Upgrade Elixir, Phoenix, and LiveView

**Status:** in progress. Last updated 2026-12-14.

The upgrade is done in three pull requests, deployed one after the other. Step 1 (Elixir,
OTP, and minor updates) and step 2 (LiveView 1.2 and phoenix_html 4) are built; step 3 is
open. It was tried in a copy of the repository on 2026-12-14, and all tests passed.

| | Before | Target |
|---|---|---|
| Elixir / OTP | 1.20.4 / 29.1.1 | 1.20.5 / 29.2 |
| Phoenix | 1.7.24 | 1.8.18 |
| LiveView | 0.20.17 | 1.2.16 |
| phoenix_html | 3.3.4 | 4.4.0 |

Elixir 1.21 is only a release candidate and is not used.

## Step 3: Phoenix 1.8 and cleanup

- Update Phoenix to 1.8 and `phoenix_live_dashboard` to 0.9.
- Use `use Gettext.Backend` and `use Gettext, backend: ...`. Gettext stays on 0.26, because
  Timex 3.7 does not allow 1.x.
- Fix the remaining compiler warnings in our code: `live_flash/2` in `user_login_live.ex`,
  the `links` slot and the missing `for` in `ts_components.ex`, and the comparison with
  `nil` in `risk_analytics.ex`.
- Run `mix format` in a separate commit. The formatter of LiveView 1.2 replaces `<%= %>` with
  `{}` in most templates.
- Update the Phoenix version in `AGENTS.md`.

## Not included

- **Tailwind 4:** a separate migration with visual risk. Version 3 still works.
- **Defaults for new Phoenix 1.8 apps** (daisyUI, magic links, new layouts).

## Deployment

Each merge to `main` deploys to production. The upgrade has no database migrations, so a
revert of the merge is enough to roll back.
