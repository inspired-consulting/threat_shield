# Demo data

Test environments can have an organisation with invented example data and a user for each role.
So roles can be tested without emails. Do not use it in an environment with real data.

| User                      | Role   |
|---------------------------|--------|
| `owner@demo.example.com`  | owner  |
| `editor@demo.example.com` | editor |
| `viewer@demo.example.com` | viewer |

## Behavior

- The environment variable `DEMO_PASSWORD` switches it on. It is the password of all three
  users, with 12 to 72 characters.
- The app checks it at every start, after the migrations. If the demo owner has no
  organisation, the app creates the users and the organisation "Demo Outdoor Shop".
- Existing data is never changed. To get fresh demo data, delete the organisation as the demo
  owner and restart the app.
- If a demo user exists with another password, nothing is created, because anybody can register
  such an address. The app starts anyway and writes a message to the log.

## Usage

- Cloud Run: store the password in Secret Manager and connect it as `DEMO_PASSWORD`.
- Locally: `DEMO_PASSWORD=... mix run priv/repo/seeds.exs`.
- In a release: `bin/demo_data`.

## Design

`ThreatShield.DemoData` creates everything in one transaction with the functions of the contexts,
so the data follows the same rules as entries of users.
