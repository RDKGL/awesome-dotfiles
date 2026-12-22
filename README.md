# awesome-dotfiles

Оформление AwesomeWM (Hyprland-style pills, `picom`, `cava`, `music.lua`).

## Что нужно установить

### Основное
- `awesome`
- `picom`
- `cava`
- `pulseaudio` / `pipewire-pulse` (`pactl` для громкости)
- `xorg-xrandr` (`xrandr` для яркости и мониторов)
- `python` (для `mpris.py`)
- `playerctl` / MPRIS-плеер (для виджета музыки)
- `feh` (обои, если не используется `larp-wallpapers`)
- `i3lock` и `xss-lock` (блокировка экрана)
- `polkit-gnome` (агент аутентификации)
- `orby` (лаунчер приложений)

### Шрифты
- `Inter`
- `Orbitron`
- Любой Nerd Font (для иконок на баре)

## Структура
```text
.config/
├── awesome/   # rc.lua, theme.lua, music.lua, mpris.py
├── cava/      # config_desktop
└── picom/     # picom.conf
```
