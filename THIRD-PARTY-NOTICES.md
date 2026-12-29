# Third-party notices

`icarus-mod-cli` (`imc`) itself is released under the MIT license. This file lists the
third-party code that is compiled into the shipped product, including code ported or
derived from a third-party source, and reproduces the licenses that require attribution.

## Credits

Community projects and data sources this tool relies on:

- [AgentKush](https://github.com/AgentKush) - [Project Daedalus registry](https://www.projectdaedalus.app/mods)

- [Jimk72](https://github.com/Jimk72) — author of Icarus Mod Manager ("IMM") who created the EXMOD/EXMODZ format
    - Format was analyzed by downloading all mods, extracted and compared.

- [NexusMods](https://www.nexusmods.com/) - Registry

- [CrystalFerrai](https://github.com/CrystalFerrai) - [Registry](https://github.com/CrystalFerrai/IcarusMods/blob/main/Release/readme.md)

The shipped product carries third-party code in these forms:

- **`app/ue4/uasset_wasm.wasm`** - the committed WebAssembly backend built from
  `ref/uasset-wasm` (a `wasm32-unknown-unknown` Rust crate). It statically links the
  crates below and is embedded in every `imc` release binary.
- **`app/platform/sevenz_wasm.wasm`** - the committed WebAssembly 7z archive backend
  built from `ref/7zip-wasm` (`zesven` 3.2.0 + AES, a `wasm32-unknown-unknown` Rust
  crate). It statically links the archive crates below and is embedded in every `imc`
  release binary (`archive_backend: "wasm"`).
- **`app/ue5/uasset_wasm2/`** - the optional embedded UAssetAPI backend (jco-transpiled
  WASI component). It is committed and used by source runs, but only included in a
  compiled `imc` built with `--ue5`; its upstream UAssetAPI/.NET notices are covered by
  the project's MIT license. See `ref/uasset-wasm2/` for the build inputs.
- **The `imc` release binary** - also embeds the Bun runtime and the JavaScript
  dependencies `rfc6902`, `pngjs` and `jpeg-js` (PNG/JPEG decode for inline `--image`).
- **Ported source code** - `crystalferrai_parser.ts` and the `uasset-wasm2` C#
  integrators are ports/derivatives of the Apache-2.0 IcarusModManager; see the
  CrystalFerrai section below.

> This file is not legal advice. It is the attribution bundle for the components above.
> Keep it in the repository, link it from the README and the release notes, and ship it
> **together with `LICENSE` in the same release archive** (e.g. `imc-windows-x64.zip` holds
> `imc.exe`, `LICENSE` and this file; `imc-linux-x64.zip` / `imc-linux-arm64.zip` hold `imc`,
> `LICENSE` and this file). Never publish the bare executable without them.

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

## Rust / WebAssembly archive backend

Runtime dependencies of `ref/7zip-wasm` (the shipped AES build), as reported by
`cargo tree --manifest-path ref/7zip-wasm/Cargo.toml --target wasm32-unknown-unknown --no-default-features --features backend-zesven,aes --edges normal`.
Proc-macro crates (`syn`, `quote`, `proc-macro2`, `unicode-ident`, `thiserror-impl`)
and build-only crates are not linked into the module and are not listed.

| Crate | Version | License | Copyright |
| --- | --- | --- | --- |
| `zesven` | 3.2.0 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2026 Andrey Akinshin |
| `lzma-rust2` | 0.15.8 | Apache-2.0 | Copyright (c) the lzma-rust2 authors |
| `ppmd-rust` | 1.6.0 | CC0-1.0 OR MIT-0 (used under MIT-0) | Copyright 2026 The ppmd-rust authors |
| `libbz2-rs-sys` | 0.2.8 | bzip2-1.0.6 | Copyright (C) 1996-2021 Julian R Seward; (C) 2019-2020 Federico Mena Quintero; (C) 2021 Micah Snyder; (C) 2024-2025 Trifecta Tech Foundation and contributors |
| `bzip2` | 0.6.1 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014-2025 Alex Crichton and Contributors |
| `brotli` | 6.0.0 | BSD-3-Clause OR MIT (used under BSD-3-Clause) | Copyright (c) 2016 Dropbox, Inc. |
| `brotli-decompressor` | 4.0.3 | BSD-3-Clause/MIT (used under BSD-3-Clause) | Copyright (c) 2016 Dropbox, Inc. |
| `alloc-no-stdlib`, `alloc-stdlib` | 2.0.4, 0.2.4 | BSD-3-Clause | Copyright (c) 2016 Dropbox, Inc. |
| `zlib-rs` | 0.6.10 | Zlib | (C) 2024 Trifecta Tech Foundation |
| `flate2` | 1.1.11 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The flate2 authors |
| `lz4_flex` | 0.11.7 | MIT | Copyright (c) 2020 Pascal Seitz |
| `twox-hash` | 2.1.5 | MIT | Copyright (c) 2015 Jake Goulding |
| `crc32fast` | 1.5.6 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2018-2025 The crc32fast developers |
| `crc64fast` | 1.1.0 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) the crc64fast authors |
| `sha2`, `digest`, `crypto-common`, `block-buffer` | 0.10.9, 0.10.7, 0.1.7, 0.10.4 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Crypto Developers |
| `getrandom` | 0.2.17 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Project Developers |
| `aes`, `cipher`, `inout`, `block-padding` | 0.8.4, 0.4.4, 0.1.4, 0.3.3 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Crypto Developers |
| `cbc` | 0.1.2 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Crypto Developers |
| `zeroize` | 1.9.2 | Apache-2.0 OR MIT (used under MIT) | Copyright (c) The Rust Project Developers |
| `filetime` | 0.2.30 | MIT/Apache-2.0 (used under MIT) | Copyright (c) The filetime authors |
| `log` | 0.4.35 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Project Developers |
| `cfg-if` | 1.0.5 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) The Rust Project Developers |
| `thiserror` | 2.0.21 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) David Tolnay and contributors |
| `generic-array` | 0.14.7 | MIT | Copyright (c) 2015 Bartosz Żołnowski |
| `typenum` | 1.20.1 | MIT OR Apache-2.0 (used under MIT) | Copyright (c) 2014 The Rust Project Developers |

The Apache-2.0, MIT and BSD-3-Clause texts are reproduced in this file.
The additional license texts required by the archive crates are reproduced below.

## JavaScript runtime

| Component | License | Copyright |
| --- | --- | --- |
| `rfc6902` 5.4.0 | MIT | Copyright (c) Christopher Brown |
| `pngjs` 7.0.0 | MIT | Copyright (c) 2015 Luke Page & Original Contributors; Copyright (c) 2012 Kuba Niegowski |
| `jpeg-js` 0.4.4 | BSD-3-Clause | Copyright (c) 2014, Eugene Ware |
| Bun runtime | MIT | Copyright (c) 2019-present Bun contributors |

The Bun runtime itself statically links further components (including LGPL-2
JavaScriptCore/WebKit). Those components keep their own notices; see
[Bun's LICENSE.md](https://github.com/oven-sh/bun/blob/main/LICENSE.md). This file does
not reproduce Bun's bundled-library notices.

Tools that `imc` downloads at runtime (`repak`, `UnrealPak`, 7-Zip) are **not** part of
this distribution and are covered by their own licenses.

## CrystalFerrai IcarusModManager

The CrystalFerrai patch channel (`cfp`) is a port of **IcarusModManager 1.3.0.0**.
The following files contain code derived from its C# integrators:

- `app/crystalferrai_parser.ts` - `DataTableIntegrator` / legacy `JsonIntegrator`
  behaviour, patch validation, and the RFC 6902 op-list execution contract.
- `ref/uasset-wasm2/src/UassetWasm2/ActorIntegrator.cs` - `ActorIntegrator`.
- `ref/uasset-wasm2/src/UassetWasm2/AssetCopy.cs` - `AssetCopyIntegrator`.

Upstream: <https://github.com/CrystalFerrai/IcarusModManager>  
Copyright 2025 Crystal Ferrai  
Licensed under the Apache License, Version 2.0.

The implementation is modified: it is reimplemented in TypeScript/C#, and the
deliberate behaviour deviations from the C# reference are documented in
`ref/CrystalFerrai_PATCH.md`. The Apache-2.0 license text is reproduced below.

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

## bzip2-1.0.6 License

```text
--------------------------------------------------------------------------

The original program, "bzip2", the associated library "libbzip2", and all
documentation, are

Copyright (C) 1996-2021 Julian R Seward.
Copyright (C) 2019-2020 Federico Mena Quintero
Copyright (C) 2021 Micah Snyder

This Rust translation, "libbzip2-rs" is a derived work based on "bzip2" and
"libbzip2", and is Copyright (C) 2024-2025 Trifecta Tech Foundation and contributors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions
are met:

1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.

2. The origin of this software must not be misrepresented; you must
   not claim that you wrote the original software.  If you use this
   software in a product, an acknowledgment in the product
   documentation would be appreciated but is not required.

3. Altered source versions must be plainly marked as such, and must
   not be misrepresented as being the original software.

4. The name of the author may not be used to endorse or promote
   products derived from this software without specific prior written
   permission.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS
OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE
GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

Julian Seward, jseward@acm.org
bzip2/libbzip2 version 1.1.0 of 6 September 2010

--------------------------------------------------------------------------
```

## MIT No Attribution (MIT-0)

```text
MIT No Attribution

Copyright 2026 The ppmd-rust authors

Permission is hereby granted, free of charge, to any person obtaining a copy of this
software and associated documentation files (the "Software"), to deal in the Software
without restriction, including without limitation the rights to use, copy, modify,
merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## Zlib License

```text
(C) 2024 Trifecta Tech Foundation

This software is provided 'as-is', without any express or implied
warranty. In no event will the authors be held liable for any damages
arising from the use of this software.

Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you must not
   claim that you wrote the original software. If you use this software
   in a product, an acknowledgment in the product documentation would be
   appreciated but is not required.

2. Altered source versions must be plainly marked as such, and must not be
   misrepresented as being the original software.

3. This notice may not be removed or altered from any source distribution.
```

## Apache License 2.0

```text
                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS

   APPENDIX: How to apply the Apache License to your work.

      To apply the Apache License to your work, attach the following
      boilerplate notice, with the fields enclosed by brackets "[]"
      replaced with your own identifying information. (Don't include
      the brackets!)  The text should be enclosed in the appropriate
      comment syntax for the file format. We also recommend that a
      file or class name and description of purpose be included on the
      same "printed page" as the copyright notice for easier
      identification within third-party archives.

   Copyright [yyyy] [name of copyright owner]

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
```
