# Third-party notices

`icarus-mod-cli` (`imc`) itself is released under the MIT license. This file lists the
third-party code that is compiled into the shipped product and reproduces the licenses
that require attribution.

Two artifacts carry third-party code:

- **`app/app/uasset_wasm.wasm`** - the committed WebAssembly backend built from
  `ref/uasset-wasm` (a `wasm32-unknown-unknown` Rust crate). It statically links the
  crates below and is embedded in every `imc` release binary.
- **The `imc` release binary** - also embeds the Bun runtime and the `rfc6902`
  JavaScript dependency.

> This file is not legal advice. It is the attribution bundle for the components above.
> Keep it in the repository, link it from the README and the release notes, and ship it
> **together with `LICENSE` in the same release archive** (e.g. `imc-windows-x64.zip` holds
> `imc-windows-x64.exe`, `LICENSE` and this file). Never publish the bare executable without
> them.

## Rust / WebAssembly backend

Runtime dependencies of `ref/uasset-wasm`, as reported by
`cargo tree --manifest-path ref/uasset-wasm/Cargo.toml --target wasm32-unknown-unknown --edges normal`.
Build-only and proc-macro crates are not linked into the module and are not listed.

| Crate | Version | License | Copyright |
| --- | --- | --- | --- |
| `ordered-float` | 3.9.2 | MIT | Copyright (c) 2015 Jonathan Reem |
| `num-traits` | 0.2.19 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |
| `serde_json` | 1.0.154 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) David Tolnay and contributors |
| `serde_core` | 1.0.229 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) David Tolnay and contributors |
| `itoa` | 1.0.19 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) David Tolnay and contributors |
| `zmij` | 1.0.23 | MIT | Copyright (c) David Tolnay and contributors |
| `memchr` | 2.8.3 | Unlicense OR MIT (used under MIT) | Copyright (c) 2015 Andrew Gallant |
| `byteorder` | 1.5.0 | Unlicense OR MIT (used under MIT) | Copyright (c) 2015 Andrew Gallant |
| `aho-corasick` | 1.1.5 | Unlicense OR MIT (used under MIT) | Copyright (c) 2015 Andrew Gallant |
| `unreal_asset` | 0.1.16 | MIT | Copyright (c) 2023 AstroTechies |
| `unreal_helpers` | 0.1.16 | MIT | Copyright (c) 2023 AstroTechies |
| `bitflags` | 1.3.2 | MIT/Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |
| `bitvec` | 1.1.1 | MIT | Copyright (c) 2018 myrrlyn (Alexander Payne) |
| `funty` | 2.0.0 | MIT | Copyright (c) 2020 myrrlyn (Alexander Payne) |
| `radium` | 0.7.0 | MIT | Copyright (c) 2019 kneecaw (Nika Layzell) |
| `tap` | 1.0.1 | MIT | Copyright (c) 2017 Elliot Linder |
| `wyz` | 0.5.1 | MIT | Copyright (c) 2018 myrrlyn (Alexander Payne) |
| `lazy_static` | 1.5.1 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) Marvin Löbel |
| `naive-cityhash` | 0.2.0 | MIT/Apache-2.0 (used under MIT) | Copyright (c) 2021 Chojan Shang |
| `num_enum` | 0.5.11 | BSD-3-Clause OR MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2018 Daniel Wagner-Hall |
| `rustc-hash` | 1.1.0 | Apache-2.0/MIT (used under MIT) | Copyright (c) The Rust Project Developers |
| `slab` | 0.4.12 | MIT | Copyright (c) 2019 Carl Lerche |
| `thiserror` | 1.0.69 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) David Tolnay and contributors |
| `regex` | 1.13.2 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |
| `regex-automata` | 0.4.19 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |
| `regex-syntax` | 0.8.12 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |
| `brotli` | 3.5.0 | BSD-3-Clause OR MIT (used under BSD-3-Clause) | Copyright (c) 2016 Dropbox, Inc. |
| `brotli-decompressor` | 2.5.1 | BSD-3-Clause/MIT (used under BSD-3-Clause) | Copyright (c) 2016 Dropbox, Inc. |
| `alloc-no-stdlib` | 2.0.4 | BSD-3-Clause | Copyright (c) 2016 Dropbox, Inc. |
| `alloc-stdlib` | 0.2.4 | BSD-3-Clause | Copyright (c) 2016 Dropbox, Inc. |

`unreal_asset` also contains code derived from
[UAssetAPI](https://github.com/atenfyr/UAssetAPI), licensed under MIT:

> Copyright (c) 2023 Atenfyr

The `zstd` crate is replaced by the local compile-only stub in
`ref/uasset-wasm/vendor/zstd-stub`; no zstd code is shipped.

## JavaScript runtime

| Component | License | Copyright |
| --- | --- | --- |
| `rfc6902` 5.4.0 | MIT | Copyright (c) Christopher Brown |
| Bun runtime | MIT | Copyright (c) 2019-present Bun contributors |

The Bun runtime itself statically links further components (including LGPL-2
JavaScriptCore/WebKit). Those components keep their own notices; see
[Bun's LICENSE.md](https://github.com/oven-sh/bun/blob/main/LICENSE.md). This file does
not reproduce Bun's bundled-library notices.

Tools that `imc` downloads at runtime (`repak`, `UnrealPak`, 7-Zip) are **not** part of
this distribution and are covered by their own licenses.

## MIT License

```text
MIT License

Copyright (c) <year> <copyright holders>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## BSD 3-Clause License

```text
Copyright (c) 2016, Dropbox, Inc.
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
