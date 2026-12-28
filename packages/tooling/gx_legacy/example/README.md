# Preview before converting a route

For an existing single Flutter app that declares `MaterialApp(routes: {'/about': (_) => const AboutPage()})`, keep the public `AboutPage` implementation and original entry point. Back up the project, then run:

```sh
gx init --adopt --dry-run
gx migrate
gx convert --dry-run
```

Inspect candidates and skipped entries. Only after review:

```sh
gx convert
gx generate
flutter analyze
```

Check `gx_legacy_report.json` and the adapter under `lib/gx_modules/legacy/`. Access remains denied until the original policy has been ported and tested. A workspace produces a report only.
