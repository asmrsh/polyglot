# `polyglot`

Pure x86_64 Linux GAS assembly polyglot executable builder (zero libc). Combines native x86_64 machine code with secondary format payloads into single executable files valid under multiple parsers/loaders.

## Modular Templates

| Template | Command | Dual Execution / Parsing |
| --- | --- | --- |
| `elf-zip` | `polyglot elf-zip <code.bin> <archive.zip> <out>` | Runs natively as Linux ELF64 **and** opens cleanly as a ZIP archive (relocates EOCD & Central Directory offsets) |
| `elf-pdf` | `polyglot elf-pdf <code.bin> <doc.pdf> <out>` | Runs natively as Linux ELF64 **and** keeps `%PDF-` inside the 1024-byte PDF header scan window |
| `prefix` | `polyglot prefix <prefix.bin> <code.bin> <out>` | Splices an arbitrary header prefix + 16-byte aligned native payload with `0755` permissions |

## Build & Test

```sh
asmr sync
asmr build
bash tests/test_polyglot.sh
```

## Documentation

[Project documentation](https://asmrsh.github.io/polyglot/) is generated from the package manifest and assembly source. Run `asmr docs` to open the same reference locally.
