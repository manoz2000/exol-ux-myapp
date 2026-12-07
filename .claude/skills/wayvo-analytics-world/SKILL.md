---
name: wayvo-analytics-world
description: Add a governed-analytics world to an app on @wayvo-ai/core — the permission, the model YAML and its generated module, defineAnalyticsWorld, access, shared dimension cubes, registration, page wrappers, sidebar, seeds and tests. Use when giving an app plain-language analytics over its own data, or changing a world.
---

# Adding a governed-analytics world

The rules are in `.cursor/rules/analytics-world-pattern.mdc`; the full guide is core's
`docs/consumer-setup/governed-analytics.md`. This is the order to do it in.

1. **Pick the boundary.** One team that owns and certifies the numbers; keep together what people ask together
   (questions never span worlds). Shared dimensions (supplier, operating unit, fiscal calendar) become shared cubes.
2. **Permission.** Add `<area>.analytics.<world>.view` (and `.certify` if certifying is a separate team) to the app's
   tree with `defaultRoles`; `pnpm wayvo grants:new --write`. Grant `core.governedAnalytics.view` (and author /
   certify) to your app's own roles in a migration; core already grants them to `admin` and `app_admin`.
3. **Model.** `src/lib/analytics/worlds/<id>/model.yaml` in Cube's format: facts with measures (a rate is a `number`
   measure, total over total), dimensions, joins to dimension cubes, a `fiscal_calendar` cube (`cal_date`,
   `fiscal_quarter`, `fiscal_year`), our extensions under `meta` (`terms`, `hidden`, `order`). Generate
   `model.generated.ts` from it with a script around `parseModelYaml` and test that the two agree.
4. **World.** `world.ts` with `defineAnalyticsWorld({ id, title, requires, model, modelSource, statementTimeoutMs,
   dataClient, relations, codeMetrics, facts, access, accessFor, audiencesFor, conventions, exampleQuestion, examples })`.
   `accessFor` in its own module, loaded lazily (`async (c) => (await import('./access')).accessFor(c)`), since it reads
   permissions and the database.
5. **Register.** `ServerConfig.analytics: { worlds: [WORLD], dimensions: [SHARED] }` and
   `features.governedAnalytics.enabled: true`. Boot tells you what is wrong.
6. **Pages.** `_ga/configure.ts` calling `configureAnalytics({ basePath })`, then one-line `page.tsx` files for ask,
   builder, library, dashboards, dashboards/[id] and registry re-exporting core's page components; `...analyticsPages()`
   in the sidebar group at the base path; import core's `analytics.css`.
7. **Seeds.** Certify the headline KPIs through the engine in a script (`insertDefinitionRow`, `certifyDefinition`,
   inside `runInAnalyticsScope`) and emit an insert-only migration into `wv_ga_definitions` with your app id and world id.
8. **Tests.** The generated module equals the YAML; the model resolves (`loadWorldModel` in a scope); `accessFor`'s
   three outcomes; a DB test of the seeds on a throwaway local database. Never call a model in a test.
9. **Check in the browser.** Ask a seeded question (certified answer), a near one (near miss), pin it, add it to a
   dashboard; then as a user with a restricted scope, and as one without the world's permission.
