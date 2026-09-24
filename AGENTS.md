# calon_mantoe

Flutter cashier/POS prototype based on the screenshots in `ui example/`.

## Required Skill Usage

Before making any Flutter application code change, load and follow `flutter-clean-riverpod-generator`.

Before making any cashier/POS UI change, layout change, navigation change, modal change, sidebar change, or anything referencing `ui example/`, load and follow `flutter-cashier-ui-from-examples`.

Before editing opencode configuration, project skills, commands, agents, plugins, or files under `.opencode/`, load and follow `customize-opencode`.

If the user writes `gunakan skill ...`, load that named skill before doing any work.

## Skill Trigger Guidance

For guaranteed cashier UI skill usage, the user can write:

```text
gunakan skill flutter-cashier-ui-from-examples, <task>
```

The project also provides the opencode command:

```text
/flutter-ui <task>
```

Use `/flutter-ui` for tasks based on `ui example/` screenshots.

## UI References

Reference screenshots live in `ui example/`:

- `transaksi.jpeg`
- `riwayat transaksi.jpeg`
- `rekap kas.jpeg`
- `detail kas1.jpeg`
- `detail kas2.jpeg`
- `detail kas3.jpeg`
- `daftar produk terjual.jpeg`
- `buka atau tutup kasir.jpeg`

Treat `detail kas1.jpeg`, `detail kas2.jpeg`, and `detail kas3.jpeg` as one scrollable `Detail Kas` page.

## Validation

After Flutter code changes, run:

```bash
dart format .
flutter analyze
flutter test
```

Run `flutter build apk --debug` when startup, routing, Android behavior, or dependency changes are involved.
