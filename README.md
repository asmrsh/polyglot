# `polyglot`

<!-- readmeter:views -->
![README](https://github.com/LIghtJUNction/gh-readmeter/releases/download/portfolio-readmeters/repo-1479896351.gif)![README views (estimated)](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fapi.github.com%2Frepos%2FLIghtJUNction%2Fgh-readmeter%2Freleases%2Fassets%2F872175388&query=%24.download_count&label=README%20%E6%9F%A5%E7%9C%8B%E6%AC%A1%E6%95%B0%EF%BC%88%E4%BC%B0%E7%AE%97%EF%BC%89&style=flat-square&labelColor=24292f&color=087f70)
<!-- /readmeter:views -->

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
