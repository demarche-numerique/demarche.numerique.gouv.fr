# AGENTS

Guidelines for agents contributing to this repository.

## Project
demarche-numerique (formerly demarches-simplifiees.fr) — French government platform for digitizing administrative procedures. Rails, React/Stimulus, DSFR design system. Everything here touches sensitive citizen data.

## Commands

- Local emails land at http://localhost:3000/letter_opener — mounted in `config/routes/misc.rb`, not the root routes file.

### Tests
- `bundle exec rspec path/to/file_spec.rb:LINE` — a single test; prefer this to a full run
- `bin/parallel-rspec` — whole suite over 8 processes (~4× faster); run `bin/parallel-rspec --setup` once to create the per-process databases
- `bundle exec rspec --only-failures` — re-run failures
- System tests run on Playwright (Chromium; `PLAYWRIGHT_BROWSER=firefox|webkit` to switch). Env flags: `NO_HEADLESS=1` (visible browser), `LOG_WEB_CONSOLE=1` (JS console output), `MAKE_IT_SLOW=1` (adds network latency, surfaces timing bugs; Chromium only)

### Lint
- `bin/rake lint` — everything. `lint:ruby` / `lint:js` / `lint:security` run one group (CI runs the three as parallel jobs; `lint:security` is Brakeman and by far the slowest)
- Individually: `bundle exec rubocop --parallel`, `bun lint:js` (Vite+ `vp check`: Oxfmt, Oxlint and the TypeScript type check over `app/javascript` and the stylesheets; `bun lint:js:fix` applies the fixes), `bun lint:herb` (`bun format:herb`), `bundle exec i18n-tasks health`
- Brakeman reads `config/brakeman.yml` automatically, so a bare `brakeman` matches CI. Every `config/brakeman.ignore` entry must carry a note saying why the warning is not exploitable, and entries that no longer match any code must be deleted — `lint:security` fails on either.

### Generators
- `rails generate component NAME` — a ViewComponent
- `rails generate maintenance_tasks:task NAME` — backfills and data migrations go through the MaintenanceTasks gem, never a one-off rake task

## Domain vocabulary

- **Procedure** — a form template. States: `brouillon` → `publiee` → `close` | `depubliee`.
- **Dossier** — a usager's filled submission. States: `brouillon` → `en_construction` → `en_instruction` → `accepte` | `refuse` | `sans_suite`.
- **TypeDeChamp / Champ** — a field's definition vs. its value. A new field type means a subclass on both sides (`app/models/types_de_champ/`, `app/models/champs/`). A champ is either public (filled by the usager) or private (filled by the instructeur) — check which before exposing one.
- **Revisions** — editing a published procedure creates a new `ProcedureRevision`; existing dossiers keep theirs until rebased (`DossierRebaseConcern`). Anything touching champs must still work for a dossier sitting on an older revision.
- **Roles** — usager, instructeur, expert (invited on a single dossier), administrateur, gestionnaire (manages groups of administrateurs), super admin. One account can hold several roles, and controllers are namespaced per role.
- **Naming** — `GLOSSARY.md` fixes the English name of every domain term. The core pairs: usager = applicant, instructeur = reviewer, groupe instructeur = team, dossier = application, démarche = procedure, avis = opinion, pièce justificative = supporting document, en_construction / en_instruction = submitted / under review, accepte / refuse / sans_suite = approved / rejected / dismissed. Never "file", "instructor", "instruction", "case" or "user" (for usager), and no untranslated French, in English copy or new identifiers. Do not read the whole file: look a term up with `grep -i '^| <french term>' GLOSSARY.md`, which returns its row (English UI, code identifier, what is frozen). Read the `## Rules` section (up to `## Actors`) only when writing English copy or naming a new domain concept.

## Data volumes

Production row counts, from the cleaned production dump of **2026-09-07** (update the date when refreshing). Every scan of `dossiers` or `active_storage_blobs` is a scan of tens of millions of rows: check the plan on a production-sized table before shipping a batch query.

| Table | Rows |
|---|---|
| `active_storage_blobs` | 168 M (2.1 M soft-deleted) |
| `active_storage_attachments` | 128 M |
| `active_storage_variant_records` | 29 M |
| `dossier_notifications` | 17 M |
| `users` | 11.6 M |
| `dossiers` | 11.5 M: accepte 6.7 M, en_instruction 2.2 M, sans_suite 0.85 M, refuse 0.68 M, en_construction 0.66 M, brouillon 0.54 M |
| `deleted_dossiers` | 10.8 M |
| `follows` | 9.1 M |
| `individuals` | 6.6 M |
| `procedures` / `procedure_revisions` / `groupe_instructeurs` / `instructeurs` | 101 k / 231 k / 214 k / 177 k |

`champs` was not measured (it is the largest table). last id : 1_566_501_743, assume 1B

## Conventions

- Ruby 3.4: use `it` in one-line blocks (`ary.map { it.upcase }`) and hash shorthand when the key matches the variable (`locals: { user: }`).
- Domain logic belongs in concerns, not service objects. `app/services/` is for cross-cutting work and external API clients, which degrade through `RetryableFetchError`.
- No dependency injection in constructors — mock the dependency directly in the test.
- Reusable UI is a ViewComponent. React is reserved for complex interactive widgets (React Aria for the accessible ones).
- Write new templates in ERB/Herb; `.haml` is legacy and being phased out.
- Authorization lives in the controllers, except champ-level access, which goes through Pundit policies (`app/policies/champs/`).
- Feature flags go through Flipper. Soft deletes go through Discard — check whether a model is discardable before destroying or counting rows.
- Migrations are linted by Strong Migrations, so a naive one gets rejected.
- Open files with a block (`File.open(path, 'rb') { |io| … }`), never bare `File.open` / `File.new` / `Pathname#open`: an unclosed file holds its descriptor until GC, and long-lived Puma and Sidekiq processes run out. The code that opens a file closes it — `attach(io:)` and `create_and_upload!(io:)` don't, and `attach` reads the io after commit, so keep it open past the transaction; a file that outlives the method (streamed download) is closed in an `ensure`. For a size or a name, use `Pathname#size` / `#extname` without opening anything.
- User-facing strings are translated in **fr and en** (French is the default locale, Paris the time zone). A public GraphQL API (`app/graphql/`) exposes part of the domain: changing what it returns is a breaking change for integrators.
- Emails are rendered in the **recipient's** locale, never the sender's: `deliver_later` replays the locale of the request that enqueued the email. `ApplicationMailer` renders in the default locale; an action whose recipient has an account calls `use_recipient_locale(user)` (or an email to look the account up), with `requested_by_recipient: true` when the recipient triggered the email themselves.
- PDF documents (attestation de dépôt, dossier vide) are native Typst templates in `lib/typst/root/`, the compilation root: a template can read nothing outside it (templates, `images/`, `fonts/`). Each template is fed by a `Typst::*Payload` class in `app/models/typst/` (named after it, builds the already-localized JSON payload), rendered through `TypstService.render(payload)`, and gated per procedure by its own Flipper flag (`attestation_depot_typst`, `dossier_vide_typst`) in a `*Service.render` (`AttestationDepotService`, `DossierVidePdfService`) that falls back to the legacy renderer (WeasyPrint, then Prawn for the dossier vide) on any failure of the Typst path. `lib/typst/root/theme.typ` holds the layout, and its header lists the charte graphique de l'État references (letterhead grid, bloc-marque, typography, colours) to follow for any new template or layout change.
- Remove dead and commented-out code. Keep refactoring commits separate from feature commits.

## Dates

- A displayed date uses one of five formats, always through `l(value, format: :<key>)`, never a hard-coded `strftime` pattern:

  | Format | French | English | Key |
  |---|---|---|---|
  | L1 long | 1er octobre 2025 | 1 October 2025 | `date.formats.long` |
  | L2 long + time | 1er octobre 2025 à 19:03 | 1 October 2025 at 7:03pm | `time.formats.long_with_time` |
  | L3 long + weekday + time | mercredi 1er octobre 2025 à 19:03 | Wednesday 1 October 2025 at 7:03pm | `time.formats.long_with_time_and_day` |
  | C1 short | 22/10/2025 | 22 Oct 2025 | `date.formats.short` |
  | C2 short + time | 22/10/2025 19:03 | 22 Oct 2025 7:03pm | `time.formats.short_with_time` |

- French writes the time `hh:mm` ("14:05"), never "14h05" or "14 h 05". English follows the GOV.UK style guide: a 12-hour clock with no space before the lowercase suffix ("2:05pm").
- French long formats write the day without a leading zero, and the first of the month as "1er" in plain text, never superscript ("1er octobre", "22 octobre"). French short formats keep the zero ("01/10/2025"). English never takes a leading zero nor an ordinal ("1 October"), and its short formats keep the abbreviated month, since "02/10/2025" reads as 10 February to an American reader.
- A deadline appends the time zone from its own key: `format_deadline(time)` ("… à 14:05 (heure de Paris)", "… at 2:05pm (Paris time)").
- Exceptions: what the APIs return, frozen for integrators (`date.formats.api`, `time.formats.api` and `time.formats.api_datetime` in the GraphQL API, `date.formats.api_month_year` in the public stats API); a champ whose type changed is cast to text with `api` or `api_datetime` (`Columns::ChampColumn::CAST`), in the GraphQL API and in exports alike. Export file names use `dashed`, charts `day_month_short` and `month_year`. Export cells otherwise hold the raw date, never an i18n format.

## Validations

- Prefer a built-in validator (`comparison`, `numericality`, `inclusion`, `length`, `format`, `presence`, `uniqueness`) over a hand-written `validate :method`. Write the method only for business logic a built-in cannot express, or when it produces several distinct errors that matter to the user.
- Pick the cheapest form the bound allows: a frozen constant for a static list (`in: NAMES`), a symbol when the bound is read off the record (`other_than: :id`), a lambda **only** when the bound genuinely moves over time (`greater_than: -> (_) { Date.current }`, which a constant would freeze at class load). A lambda over a static list re-evaluates at every validation for nothing.
- `presence` and `comparison` go in **two separate `validates` calls**, with `allow_nil: true` on the comparison one only. Sharing a call breaks both ways: `comparison` reports a nil value as `:blank` too, so the message shows twice, and `allow_nil` applies to the whole call, silently disabling the presence check.
- Override the default messages in i18n under `activerecord.errors.models.<model>.attributes.<attr>.<kind>` (fr **and** en) — the built-in ones quote the raw bound ("doit être supérieur à 2026-09-02").
- Specs assert the attribute **and** the error kind (`expect(record.errors).to be_of_kind(:attr, :kind)`), never a bare `be_invalid`. Beware: with `inclusion: { message: :custom_symbol }` the kind stays `:inclusion` — the symbol only drives the translation lookup.

## Sentry

- **Ids are tags, named after the model, without suffix**: `procedure`, `dossier`, `champ`, `user`, `siret`, `export`, `blob`.
- **Extras hold debugging payloads that need no search**: an error code, a list of validation messages, a truncated response. Never a whole record, an external response body beyond a few hundred bytes, or anything about a person.
- **`capture_message` titles are static.** The title is the grouping key, so a code, an id or a response body in it splits one cause into an issue per variant. The variable part goes in extras.
- **Set tags with `Sentry.set_tags`** on the current scope (the request, or the job — sentry-sidekiq isolates each), not inside `Sentry.with_scope`: its tags are popped before a raised exception is captured.
- **Grouping overrides live in `app/lib/sentry_fingerprint.rb`** (`before_send`), not in `fingerprint:` arguments at call sites.

## Testing

- Use TDD where possible, prefer system specs for user-facing behaviour, and don't over-test: suite execution must stay fast. Every PR carries tests.
- **Seeds before factories.** The whole world in `db/seeds/` is loaded once per suite (`oaken/rspec_setup`); labeled accessors (`users.usager`, `administrateurs.default`, `procedures.individual`, `dossiers.en_construction`, `avis.pending`, …) are available in every example, and per-example mutations roll back. Fall back to FactoryBot only when the record's attributes are the point of the test.
- Shared non-trivial setup belongs in a scenario seed (`db/seeds/cases/`), loaded per group with `before_all { seed "cases/sva" }`. When touching a spec that builds generic records with factories, migrate it to seeds if one fits.
- Seed-safe assertions: never assert global counts or unparameterized scopes (`Procedure.all`, raw SQL over a table). Scope queries to the spec's own records, or declare `empty_seeds Model` at the top of the group (see `spec/support/oaken.rb`). Specs about an admin's own aggregate state use the seeded `administrateurs.blank`.
- Use `let_it_be` (test-prof) for shared setup.

## Commits & pull requests

- Commit messages in English. Small, atomic commits; squash fixups before merge; reference issues with `Closes #XXXX` or `Ref #XXXX`.
- Core team signs every commit (GPG). External contributions are co-signed by a core team member.
- Run the linters and the affected specs before committing.
- Keep PRs small, with screenshots for visual changes.
- **PR titles in French**, persona-first when it applies: `ETQ usager, …`, `ETQ instructeur, …`, `ETQ admin, …`, or `Tech: …` for purely technical work.
- PR description: a short summary with what a reviewer actually needs — not exhaustive technical detail.

## Accessibility

**RGAA 4 compliance is a hard requirement** for the usager and instructeur interfaces, not a nice-to-have. Use semantic HTML and ARIA attributes where they are needed, and check keyboard navigation and screen-reader output on any UI change.

## Security

- Brakeman runs in CI, and the codebase handles sensitive government data throughout.
- Identity documents (a `Champs::PieceJustificativeChamp` whose type de champ has `nature: titre_identite`) are watermarked on upload for privacy; image processing goes through `BlobProcessorConcern` (libvips via `ruby-vips`).
- Each session counts the distinct dossiers its instructeur has seen (`UserSession#seen_dossiers_count`), to detect data leaks. An instructeur action that loads its dossier into `@dossier` is counted by `Instructeurs::InstructeurController`; any other screen, list or download showing dossier data to an instructeur calls `Current.user_session.count_seen_dossiers!(dossier_ids)` itself. Every instructeur route is filed in `spec/controllers/instructeurs/seen_dossiers_inventory_spec.rb`, which fails on a route it does not know.
- AGPL license — every dependency and contribution must be compatible with it.

<!--
Maintainers: keep this file under 200 lines. It is loaded into every agent session
(Claude Code reads it through CLAUDE.md -> @AGENTS.md), and adherence drops as it grows:
a bloated instruction file gets ignored wholesale rather than filtered.

Before adding a line, ask whether its absence would actually cause a mistake. Anything an
agent can learn by reading the code — directory layouts, dependency lists, architecture
overviews, file-by-file descriptions — belongs in the code, not here. So do version
numbers and anything else that goes stale. Keep pitfalls, rationale, and conventions that
differ from the tools' defaults.

Block HTML comments like this one are stripped before the file enters the context window.

Last reviewed: 2026-09-07.
-->
