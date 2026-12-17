@if not defined IMC_INSTALL_PS1_URL set "IMC_INSTALL_PS1_URL=https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1"
@powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create((Invoke-RestMethod -Headers @{'User-Agent'='imc-installer'} -Uri $env:IMC_INSTALL_PS1_URL)))" < CON
