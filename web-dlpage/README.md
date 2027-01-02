# Icarus Mod Downloads page

Source of the live download page at <https://icarus.zeugs.me/> (ASP.NET WebForms, `default.aspx`).

![Download page in British English](screenshot.png)

## Languages

Server-rendered translations live in `lang/` (`de`, `en-GB`, `en-US`, `fr`, `es`). Keys are the
visible German strings; the IMC install block uses the short key `install_block`.

- `?lang=<code>` forces a language (`en_US` / `en_GB` etc. also accepted) and stores it in the
  secure `imc_lang` cookie (`Secure`, `HttpOnly`, `SameSite=Lax`, 1 year).
- `?lang=` (empty) clears the cookie and returns to automatic selection.
- Without a choice, the page picks the best match from `Accept-Language` and falls back to
  British English (`en-GB`).

## Editing / uploading

Upload `lang/` before `default.aspx` so live pages never miss translation files. Local compile check:

```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\aspnet_compiler.exe" -v / -p "app\web-dlpage" "temp\_dlpage_build"
```

Upload `lang/` before `default.aspx` so existing pages never miss translation files.
