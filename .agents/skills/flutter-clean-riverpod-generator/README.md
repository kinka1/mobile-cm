# Flutter Clean Riverpod Generator — Codex Skill

Skill Codex untuk menghasilkan aplikasi Flutter baru dengan:

- Feature-first Clean Architecture
- Riverpod + Riverpod code generation
- SOLID, YAGNI, KISS, dan DRY
- Static analysis, custom lint, dan automated tests
- Pemeriksaan dependency boundaries

## Instalasi global

### Windows PowerShell

```powershell
New-Item -ItemType Directory -Force "$HOME\.agents\skills" | Out-Null
Copy-Item -Recurse -Force ".\flutter-clean-riverpod-generator" "$HOME\.agents\skills\"
```

### macOS/Linux

```bash
mkdir -p ~/.agents/skills
cp -R ./flutter-clean-riverpod-generator ~/.agents/skills/
```

## Instalasi pada repository

Salin folder ini ke:

```text
<repository>/.agents/skills/flutter-clean-riverpod-generator/
```

Codex biasanya mendeteksi perubahan skill secara otomatis. Restart Codex jika skill belum muncul.

## Penggunaan

Di Codex CLI atau ekstensi IDE:

```text
$flutter-clean-riverpod-generator Buat aplikasi Flutter bernama inventory_app
dengan login REST API, daftar barang, detail barang, dan pencarian.
```

Anda juga dapat menjalankan `/skills` untuk melihat skill yang tersedia.

## Isi paket

```text
flutter-clean-riverpod-generator/
├── SKILL.md
├── README.md
├── agents/
│   └── openai.yaml
├── references/
│   ├── architecture.md
│   ├── generation-recipes.md
│   ├── quality-gates.md
│   └── riverpod.md
└── scripts/
    └── validate_structure.py
```
