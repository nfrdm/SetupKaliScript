#!/usr/bin/env bash
# Персональная настройка Kali Linux 2026.4 • XFCE / X11 • Firefox ESR
#
# Запуск в терминале рабочего стола: bash setup-kali.sh
# Для проверки только браузера:     bash setup-kali.sh --firefox-only
# На чистой системе запустите до первого открытия Firefox.
# Если Firefox уже использовался, закройте его. Старые закладки сохранятся.
# Открытый QTerminal может перезаписать свои настройки при выходе.
# Запускайте от обычного пользователя. Для системных действий нужен sudo.
# В конце файла находятся ваши личные закладки. Не публикуйте этот файл.

set -Eeuo pipefail
umask 077
trap 'printf "\nОшибка в строке %s. Проверьте сообщение выше.\n" "$LINENO" >&2' ERR

# ──────────────────────────────────────────────────────────────
# 01. Проверяем окружение и заводим каталог резервных копий
# ──────────────────────────────────────────────────────────────
step() { printf '\n──── %s ────\n' "$1"; }
stop() { printf 'Остановка: %s\n' "$1" >&2; exit 1; }

(( EUID != 0 )) || stop 'Запустите без sudo, под своим пользователем.'
mode=${1:---all}
case "$mode" in
    --all|--firefox-only) ;;
    *) stop 'Допустимы --all или --firefox-only.' ;;
esac

config=${XDG_CONFIG_HOME:-$HOME/.config}
state=${XDG_STATE_HOME:-$HOME/.local/state}/kali-setup
mkdir -p "$state"
exec 9>"$state/lock"
flock -n 9 || stop 'Другая копия скрипта уже запущена.'
backup=$(mktemp -d "$state/backup-XXXXXXXX")
echo "Резервные копии: $backup"

browser_closed() {
    if pgrep -u "$UID" -x 'firefox|firefox-esr' >/dev/null; then
        stop 'Закройте Firefox и повторите запуск.'
    fi
}
browser_closed

if [[ $mode == --all ]]; then
    [[ -n ${DISPLAY:-} && ${XDG_SESSION_TYPE:-x11} == x11 ]] ||
        stop 'Нужен графический сеанс X11.'
    xfconf-query -c xfce4-panel -p /panels/panel-1/size >/dev/null ||
        stop 'Нужен стандартный рабочий стол Kali XFCE с панелью 1.'

    # ──────────────────────────────────────────────────────────
    # 02. Обновляем списки пакетов и устанавливаем нужные программы
    # ──────────────────────────────────────────────────────────
    step 'Обновление списков пакетов'
    sudo -v
    # Загружаем свежие списки пакетов без полного обновления системы.
    sudo apt-get update

    # Устанавливаем программы и библиотеки для дальнейшей настройки.
    step 'Установка пакетов'
    sudo apt-get install -y curl jq python3-pil python3-yaml firefox-esr
    # LazyGit и Git Cola были удалены после пробы. Их не устанавливаем.

    # ──────────────────────────────────────────────────────────
    # 03. Берём стабильный Obsidian для amd64 из официального релиза
    # ──────────────────────────────────────────────────────────
    step 'Obsidian'
    if dpkg-query -W -f='${Status}' obsidian 2>/dev/null | grep -qx 'install ok installed'; then
        echo 'Obsidian уже установлен.'
    else
        [[ $(dpkg --print-architecture) == amd64 ]] || stop 'Сборка рассчитана на amd64.'
        api=https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest
        release=$(curl -fsSL --retry 3 "$api")
        asset=$(jq -ce 'first(.assets[] | select(.name | endswith("_amd64.deb")))' <<< "$release")
        url=$(jq -er '.browser_download_url' <<< "$asset")
        [[ $url == https://github.com/obsidianmd/obsidian-releases/releases/download/* ]] ||
            stop 'Неожиданный адрес пакета.'
        deb=$(mktemp --suffix=.deb)
        curl -fL --retry 3 --proto '=https' "$url" -o "$deb"
        digest=$(jq -r '.digest // empty' <<< "$asset")
        if [[ $digest == sha256:* ]]; then
            printf '%s  %s\n' "${digest#sha256:}" "$deb" | sha256sum --check
        fi
        [[ $(dpkg-deb -f "$deb" Package) == obsidian ]] || stop 'Получен другой пакет.'
        chmod 644 "$deb"
        sudo apt-get install -y "$deb"
        rm -f -- "$deb"
    fi

    # ──────────────────────────────────────────────────────────
    # 04. Создаём рабочие каталоги и чёрную картинку 1920 × 1080
    # ──────────────────────────────────────────────────────────
    step 'Каталоги и фон'
    mkdir -p "$HOME/Documents/scripts" "$HOME/Pictures"
    picture="$HOME/Pictures/black.png"
    if [[ -f $picture ]]; then cp -p "$picture" "$backup/black.png"; fi
    python3 - "$picture" <<'PY'
from PIL import Image
import sys
Image.new("RGB", (1920, 1080), "black").save(sys.argv[1])
PY

    # ──────────────────────────────────────────────────────────
    # 05. Сохраняем исходные параметры и выбираем тёмную тему
    # ──────────────────────────────────────────────────────────
    step 'Оформление XFCE'
    cp -a "$config/xfce4" "$backup/xfce4"
    for channel in xsettings xfwm4 xfce4-panel xfce4-desktop xfce4-screensaver; do
        xfconf-query -c "$channel" -lv > "$backup/$channel.txt"
    done

    # Если параметра ещё нет, указываем XFCE его тип при создании.
    setting() {
        local channel=$1 key=$2 type=$3 value=$4
        if xfconf-query -c "$channel" -p "$key" >/dev/null 2>&1; then
            xfconf-query -c "$channel" -p "$key" -s "$value"
        else
            xfconf-query -c "$channel" -p "$key" -n -t "$type" -s "$value"
        fi
    }

    setting xsettings /Net/ThemeName string Kali-Dark
    setting xfwm4 /general/theme string Kali-Dark
    setting xsettings /Net/IconThemeName string Flat-Remix-Blue-Dark
    setting xsettings /Gtk/CursorThemeName string Adwaita
    setting xsettings /Gtk/CursorThemeSize int 24

    # ──────────────────────────────────────────────────────────
    # 06. Задаём сплошной чёрный цвет на активных экранах XFCE
    # ──────────────────────────────────────────────────────────
    step 'Чёрный рабочий стол'
    backgrounds() {
        # Диалог разблокировки XFCE проверяет и резервные пути монитора.
        printf '%s\n' /backdrop/screen0/monitor0{,/workspace0}
        xfconf-query -c xfce4-desktop -l |
            sed -n 's|/last-image$||p'
        xrandr --listactivemonitors | awk 'NR>1 {print "/backdrop/screen0/monitor" $NF "/workspace0"}'
    }
    while IFS= read -r base; do
        [[ -n $base ]] || continue
        setting xfce4-desktop "$base/image-path" string "$picture"
        setting xfce4-desktop "$base/last-image" string "$picture"
        setting xfce4-desktop "$base/image-style" int 0
        setting xfce4-desktop "$base/color-style" int 0
        setting xfce4-desktop "$base/backdrop-cycle-enable" bool false
        xfconf-query -c xfce4-desktop -p "$base/rgba1" -n -a \
            -t double -s 0 -t double -s 0 -t double -s 0 -t double -s 1
    done < <(backgrounds | sort -u)
    xfdesktop --reload

    # ──────────────────────────────────────────────────────────
    # 07. Переносим панель вниз. Штатные ярлыки Kali сохраняем
    # ──────────────────────────────────────────────────────────
    step 'Панель задач'
    panel=/panels/panel-1
    read -r width height < <(xrandr --current | awk '/^Screen / {gsub(",", "", $10); print $8, $10}')
    position="p=8;x=$((width / 2));y=$((height - 21))"
    setting xfce4-panel "$panel/position-locked" bool false
    setting xfce4-panel "$panel/position" string "$position"
    setting xfce4-panel "$panel/size" uint 40
    setting xfce4-panel "$panel/length" double 100
    setting xfce4-panel "$panel/position-locked" bool true

    # ──────────────────────────────────────────────────────────
    # 08. Домашняя папка и диск сверху слева, корзина снизу справа
    # ──────────────────────────────────────────────────────────
    step 'Значки рабочего стола'
    setting xfce4-desktop /desktop-icons/style int 2
    setting xfce4-desktop /desktop-icons/icon-size uint 48
    for icon in home filesystem trash; do
        setting xfce4-desktop "/desktop-icons/file-icons/show-$icon" bool true
    done

    # XFdesktop сам записывает YAML при выходе. Сначала останавливаем
    # его, затем изменяем только три позиции и снова запускаем.
    icons="$config/xfce4/desktop/icons.screen0.yaml"
    xfdesktop --quit
    for attempt in {1..30}; do
        pgrep -u "$UID" -x xfdesktop >/dev/null || break
        sleep 0.1
    done
    if ! pgrep -u "$UID" -x xfdesktop >/dev/null; then
        trap 'nohup xfdesktop 9>&- >/dev/null 2>&1 &' EXIT
        if [[ -f $icons ]]; then
            cp -p "$icons" "$backup/icons.screen0.yaml"
        fi
        mkdir -p "$(dirname "$icons")"
        monitor=$(xrandr --listactivemonitors | awk 'NR==2 {print $NF}')
        python3 - "$icons" "$monitor" "$width" "$height" <<'PY'
import os, sys, yaml
from pathlib import Path
path = Path(sys.argv[1])
layout = (yaml.safe_load(path.read_text()) if path.exists() else {}) or {}
if not layout.get("configs"):
    # До первого перемещения значка у XFCE может ещё не быть YAML.
    geometry = dict(x=0, y=0, width=int(sys.argv[3]), height=int(sys.argv[4]))
    monitor = dict(display_name=sys.argv[2], geometry=geometry)
    layout["configs"] = [dict(level=0, monitors=[monitor], icons={})]
for screen in layout.get("configs", []):
    monitors = screen.get("monitors", [])
    if not monitors:
        continue
    size = monitors[0]["geometry"]
    # Сетка исходной машины 1280 × 800. Для других размеров это оценка.
    last_col = max(2, int(size["width"] / 70) - 1)
    last_row = max(1, int((size["height"] - 40) / 84) - 1)
    icons = screen.get("icons") or {}
    screen["icons"] = icons
    icons[os.path.expanduser("~")] = {"row": 0, "col": 0}
    icons["/"] = {"row": 0, "col": 1}
    icons["trash:///"] = {"row": last_row, "col": last_col}
temp = path.with_suffix(".tmp")
temp.write_text(yaml.safe_dump(layout, sort_keys=False, allow_unicode=True))
temp.replace(path)
PY
        nohup xfdesktop 9>&- >/dev/null 2>&1 &
        trap - EXIT
    else
        echo 'XFdesktop перезапущен сеансом. Позиции значков не изменены.'
    fi

    # ──────────────────────────────────────────────────────────
    # 09. Настраиваем QTerminal, оставляя прочие параметры на месте
    # ──────────────────────────────────────────────────────────
    step 'QTerminal'
    terminal="$config/qterminal.org/qterminal.ini"
    mkdir -p "$(dirname "$terminal")"
    if [[ -f $terminal ]]; then cp -p "$terminal" "$backup/qterminal.ini"; fi
    python3 - "$terminal" <<'PY'
import configparser, sys
from pathlib import Path
path = Path(sys.argv[1])
ini = configparser.RawConfigParser(strict=False)
ini.optionxform = str
ini.read(path)
if not ini.has_section("General"):
    ini.add_section("General")
ini["General"].update(colorScheme="Kali-Dark", fontFamily="FiraCode",
                      fontSize="10", TerminalTransparency="5")
with path.open("w") as stream:
    ini.write(stream, space_around_delimiters=False)
PY

    # ──────────────────────────────────────────────────────────
    # 10. Устраняем исчезновение курсора только на VMware с Xorg
    # ──────────────────────────────────────────────────────────
    step 'Курсор VMware'
    if [[ $(systemd-detect-virt --vm || true) == vmware ]]; then
        cursor=/etc/X11/xorg.conf.d/90-vmware-cursor.conf
        if [[ -f $cursor ]]; then sudo cp "$cursor" "$backup/cursor.conf"; fi
        sudo install -d -m 755 /etc/X11/xorg.conf.d
        cat > "$backup/new-cursor.conf" <<'XORG'
Section "Device"
    Identifier "VMware Graphics"
    Driver "modesetting"
    Option "SWcursor" "true"
EndSection
XORG
        sudo install -m 644 "$backup/new-cursor.conf" "$cursor"
    fi

    # ──────────────────────────────────────────────────────────
    # 11. Чёрная заставка и фон диалога разблокировки XFCE
    # ──────────────────────────────────────────────────────────
    step 'Экран блокировки XFCE'
    # Режим 0 показывает пустой чёрный экран. Диалог ввода пароля
    # использует чёрный фон из блока 06. Таймеры и запрос пароля сохраняем.
    if command -v xfce4-screensaver >/dev/null; then
        setting xfce4-screensaver /saver/mode int 0
    fi

    # ──────────────────────────────────────────────────────────
    # 12. Чёрный фон экрана входа LightDM до и после выбора пользователя
    # ──────────────────────────────────────────────────────────
    step 'Экран входа LightDM'
    greeter=/etc/lightdm/lightdm-gtk-greeter.conf
    if [[ -f $greeter && $(cat /etc/X11/default-display-manager 2>/dev/null) == */lightdm ]]; then
        # Сохраняем исходный файл. Меняем только фон в разделе [greeter].
        # user-background=false не даёт обоям пользователя заменить чёрный цвет.
        cp -p "$greeter" "$backup/lightdm-gtk-greeter.conf"
        awk '
            /^[[:space:]]*\[/ {
                active = ($0 ~ /^[[:space:]]*\[greeter\][[:space:]]*$/)
                if (active) {
                    found++
                    print
                    print "background = #000000"
                    print "user-background = false"
                    next
                }
            }
            active && /^[[:space:]]*(background|user-background)[[:space:]]*=/ { next }
            { print }
            END { if (found != 1) exit 1 }
        ' "$greeter" > "$backup/new-greeter.conf" || stop 'Проверьте раздел [greeter] в LightDM.'

        # Не перезапускаем LightDM, чтобы не закрыть текущий сеанс.
        if ! cmp -s "$greeter" "$backup/new-greeter.conf"; then
            sudo install -m 644 "$backup/new-greeter.conf" "$greeter"
        fi
    else
        echo 'Штатный LightDM GTK не найден. Экран входа пропущен.'
    fi

    # ──────────────────────────────────────────────────────────
    # 13. Чёрный фон меню GRUB с сохранением разметки темы Kali
    # ──────────────────────────────────────────────────────────
    step 'Оформление GRUB'
    if [[ -f /etc/default/grub && -x /usr/sbin/grub-mkconfig ]]; then
        sudo bash <<'GRUB_SETUP'
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077

# Оригинал темы остаётся на месте. Соседний файл видит те же
# изображения выделения строки, что и штатное меню Kali.
original=/boot/grub/themes/kali/theme.txt
theme=/boot/grub/themes/kali/setup-black.txt
override=/etc/default/grub.d/zz-kali-setup-black.cfg
menu=/boot/grub/grub.cfg
if [[ ! -s $original || ! -s $menu ]]; then
    echo 'Стандартная тема или меню GRUB не найдены. Загрузчик пропущен.'
    exit 0
fi

# Сохраняем предыдущие файлы в закрытом каталоге администратора.
saved=$(mktemp -d /var/backups/kali-grub-XXXXXXXX)
echo "Копия GRUB: $saved"
cp -p "$menu" "$saved/grub.cfg"
for file in "$theme" "$override"; do
    if [[ -e $file ]]; then cp -p "$file" "$saved/"; fi
done

# Собираем новое меню отдельно. При ошибке возвращаем настройки,
# а действующее меню остаётся нетронутым.
candidate=$(mktemp /boot/grub/setup-menu-XXXXXXXX)
rollback() {
    rm -f -- "$candidate" "$candidate.new"
    for file in "$theme" "$override"; do
        previous="$saved/$(basename "$file")"
        if [[ -f $previous ]]; then
            cp -p "$previous" "$file"
        else
            rm -f -- "$file"
        fi
    done
    echo 'Отменены изменения оформления GRUB.' >&2
}
trap rollback EXIT

# Заменяем только фон. Чёрный цвет заливает экран при любом разрешении.
{
    echo 'desktop-color: "#000000"'
    sed -E '/^[[:space:]]*desktop-(image|color)[[:space:]]*:/d' "$original"
} > "$saved/new-theme.txt"
install -m 644 "$saved/new-theme.txt" "$theme"

# Этот файл читается после kali-themes.cfg. Пустое значение отключает
# автоматический выбор стандартной картинки в 05_debian_theme.
install -d -m 755 /etc/default/grub.d
printf 'GRUB_THEME="%s"\nGRUB_BACKGROUND=""\n' "$theme" > "$override"
chmod 644 "$override"

# Проверяем синтаксис, подключение темы и наличие пункта загрузки Linux.
grub-mkconfig -o "$candidate"
grub-script-check "$candidate"
grep -Fq '/themes/kali/setup-black.txt' "$candidate"
grep -Eq '^[[:space:]]*linux(efi)?[[:space:]]' "$candidate"
chmod --reference="$menu" "$candidate"
chown --reference="$menu" "$candidate"
mv -f -- "$candidate" "$menu"
trap - EXIT
echo 'Чёрная тема GRUB подключена.'
GRUB_SETUP
    else
        echo 'GRUB не установлен. Настройки загрузчика пропущены.'
    fi
fi


# ──────────────────────────────────────────────────────────────
# 14. Находим основной профиль Firefox ESR текущего пользователя
# ──────────────────────────────────────────────────────────────
step 'Firefox ESR'
browser_closed
command -v firefox-esr >/dev/null || stop 'Нет firefox-esr.'
root="$config/mozilla/firefox"
if [[ ! -f $root/profiles.ini && -f $HOME/.mozilla/firefox/profiles.ini ]]; then
    root="$HOME/.mozilla/firefox"
fi

# На новой системе Firefox сам регистрирует профиль с правильным ID.
# Скриншот пустой страницы нужен для автоматического выхода браузера.
fresh=no
if [[ ! -f $root/profiles.ini ]]; then
    fresh=yes
    timeout 60 firefox-esr --headless --offline --no-remote \
        --screenshot "$backup/blank.png" about:blank 9>&-
    if [[ ! -f $root/profiles.ini ]]; then root="$HOME/.mozilla/firefox"; fi
fi

profile=$(python3 - "$root" <<'PY'
import configparser, sys
from pathlib import Path
base = Path(sys.argv[1])
ini = configparser.RawConfigParser()
ini.read(base / "profiles.ini")
defaults = {ini[s]["Default"] for s in ini.sections()
            if s.startswith("Install") and "Default" in ini[s]}
if not defaults:
    defaults = {ini[s]["Path"] for s in ini.sections()
                if s.startswith("Profile") and ini[s].get("Name") == "default-esr"}
if len(defaults) != 1:
    sys.exit("Не удалось однозначно определить основной профиль Firefox.")
folder = (base / defaults.pop()).resolve()
if not folder.is_dir() or not folder.is_relative_to(base.resolve()):
    sys.exit("Профиль находится вне стандартного каталога. Изменения отменены.")
print(folder)
PY
)
echo "Профиль: $profile"

# ──────────────────────────────────────────────────────────────
# 15. Сохраняем исходные параметры. Меняем только выбранные ключи
# ──────────────────────────────────────────────────────────────
prefs="$profile/prefs.js"
if [[ -f $prefs ]]; then cp -p "$prefs" "$backup/prefs.js"; fi

# Блок закладок в конце файла читается как данные, без выполнения.
# Отдельная JSON-копия пригодится для ручного восстановления.
sed -n '/^# BEGIN BOOKMARKS$/,/^# END BOOKMARKS$/p' "$0" |
    sed '1d;$d' > "$backup/Firefox-Kali.json"

# Не трогаем чужие закладки и историю. В профиле, созданном только что
# самим скриптом, могут уже появиться штатные файлы после снимка экрана.
if [[ $fresh == yes ]]; then
    for name in places.sqlite places.sqlite-wal places.sqlite-shm bookmarkbackups; do
        if [[ -e $profile/$name ]]; then mv "$profile/$name" "$backup/$name"; fi
    done
fi

if [[ ! -s $profile/places.sqlite && ! -d $profile/bookmarkbackups ]]; then
    mkdir -p "$profile/bookmarkbackups"
    cp "$backup/Firefox-Kali.json" "$profile/bookmarkbackups/bookmarks-$(date +%F).json"
    touch "$profile/.kali-restore-pending"
fi

python3 - "$prefs" <<'PY'
import json, re, sys
from pathlib import Path
path = Path(sys.argv[1])
prefs = {
    # Тёмное оформление браузера и сайтов.
    "extensions.activeThemeID": "firefox-compact-dark@mozilla.org",
    "browser.theme.content-theme": 0,
    "browser.theme.toolbar-theme": 0,

    # Пустые домашняя страница и новая вкладка.
    "browser.startup.homepage": "chrome://browser/content/blanktab.html",
    "browser.startup.page": 1,
    "browser.newtabpage.enabled": False,
    "browser.newtabpage.activity-stream.widgets.weather.enabled": False,

    # Постоянная панель закладок и скрытая боковая панель.
    "browser.toolbars.bookmarks.visibility": "always",
    "sidebar.visibility": "hide-sidebar",
    "browser.contentblocking.category": "standard",
    "browser.urlbar.suggest.searches": False,
    "datareporting.healthreport.uploadEnabled": False,
}
# Google уже выбран в чистой Kali ESR. Файл поисковых систем не подменяем.
# При первом восстановлении не добавляем второй комплект ссылок Kali.
if (path.parent / ".kali-restore-pending").exists():
    prefs["distribution.Kali.bookmarksProcessed"] = True

# Добавляем «Домой» рядом с обновлением. Сохраняем остальные кнопки
# существующего профиля, включая кнопки пользовательских расширений.
layout = {
    "placements": {
        "widget-overflow-fixed-list": [],
        "unified-extensions-area": [],
        "nav-bar": [
            "back-button",
            "forward-button",
            "stop-reload-button",
            "home-button",
            "customizableui-special-spring1",
            "vertical-spacer",
            "urlbar-container",
            "customizableui-special-spring2",
            "downloads-button",
            "fxa-toolbar-menu-button",
            "reset-pbm-toolbar-button",
            "unified-extensions-button"
        ],
        "toolbar-menubar": [
            "menubar-items"
        ],
        "TabsToolbar": [
            "firefox-view-button",
            "tabbrowser-tabs",
            "new-tab-button",
            "alltabs-button"
        ],
        "vertical-tabs": [],
        "PersonalToolbar": [
            "personal-bookmarks"
        ]
    },
    "seen": [
        "reset-pbm-toolbar-button",
        "developer-button",
        "screenshot-button"
    ],
    "dirtyAreaCache": [
        "nav-bar",
        "vertical-tabs",
        "toolbar-menubar",
        "TabsToolbar",
        "PersonalToolbar"
    ],
    "currentVersion": 24,
    "newElementCount": 2
}
lines = path.read_text().splitlines() if path.exists() else []
key = "browser.uiCustomization.state"
for line in lines:
    if line.startswith('user_pref("' + key + '", '):
        try:
            current = json.loads(json.loads(line.split(", ", 1)[1][:-2]))
            if "nav-bar" in current.get("placements", {}):
                layout = current
        except (ValueError, TypeError):
            sys.exit("Не удалось прочитать расположение кнопок Firefox.")
nav = layout["placements"]["nav-bar"]
if "home-button" not in nav:
    pos = nav.index("stop-reload-button") + 1 if "stop-reload-button" in nav else 0
    nav.insert(pos, "home-button")
if "nav-bar" not in layout.setdefault("dirtyAreaCache", []):
    layout["dirtyAreaCache"].append("nav-bar")
prefs[key] = json.dumps(layout, separators=(",", ":"))

# Удаляем предыдущие значения только для перечисленных параметров.
result = []
for line in lines:
    match = re.match(r'^user_pref\("([^"]+)"', line)
    if not match or match[1] not in prefs:
        result.append(line)
for name, value in prefs.items():
    result.append(f'user_pref("{name}", {json.dumps(value)});')
temp = path.with_suffix(".kali-tmp")
temp.write_text("\n".join(result) + "\n")
temp.replace(path)
PY

# ──────────────────────────────────────────────────────────────
# 16. Даём Firefox самому импортировать закладки в чистый профиль
# ──────────────────────────────────────────────────────────────
step 'Проверка двух папок и всех 14 закладок'

# Сравниваем названия, адреса и порядок. База открывается только на чтение.
check_bookmarks() {
    python3 - "$profile/places.sqlite" "$backup/Firefox-Kali.json" <<'PY'
import json, sqlite3, sys
from pathlib import Path
source = json.loads(Path(sys.argv[2]).read_text())
toolbar = next(n for n in source["children"] if n.get("root") == "toolbarFolder")
folders = toolbar["children"]
assert [len(f["children"]) for f in folders] == [6, 8]
try:
    db = sqlite3.connect(Path(sys.argv[1]).as_uri() + "?mode=ro", uri=True, timeout=1)
    def children(parent):
        return db.execute("""
            SELECT b.id, b.title, p.url FROM moz_bookmarks b
            LEFT JOIN moz_places p ON p.id=b.fk
            WHERE b.parent=? ORDER BY b.position
        """, (parent,)).fetchall()
    root = db.execute("SELECT id FROM moz_bookmarks WHERE guid='toolbar_____'").fetchone()
    if not root:
        sys.exit(1)
    actual = children(root[0])
    if [row[1] for row in actual] != [f["title"] for f in folders]:
        sys.exit(1)
    for (folder_id, _, _), folder in zip(actual, folders):
        expected = [(b["title"], b["uri"]) for b in folder["children"]]
        if [(title, url) for _, title, url in children(folder_id)] != expected:
            sys.exit(1)
except sqlite3.Error:
    sys.exit(1)
PY
}

if [[ -f $profile/.kali-restore-pending && ! -s $profile/places.sqlite ]]; then
    # Запускаем собственный фоновый процесс. Другие окна не закрываем.
    # Пока Firefox работает, его база заблокирована. Даём ему время
    # на импорт, отправляем SIGTERM и проверяем данные после выхода.
    status=0
    timeout --kill-after=15s 12s firefox-esr --headless --offline --no-remote \
        --profile "$profile" about:blank 9>&- >"$backup/firefox.log" 2>&1 || status=$?
    [[ $status == 0 || $status == 124 ]] || stop "Ошибка Firefox. См. $backup/firefox.log"
fi

if check_bookmarks; then
    rm -f -- "$profile/.kali-restore-pending"
    echo 'Проверено: Platforms (6), standart kali (8). Порядок совпадает.'
elif [[ -e $profile/.kali-restore-pending ]]; then
    stop "Firefox не подтвердил импорт. Проверьте $backup/firefox.log и Firefox-Kali.json."
else
    echo 'Существующие закладки отличаются. Оставил их без замены.'
    echo "Копия для ручного восстановления: $backup/Firefox-Kali.json"
fi

step 'Готово'
if [[ $mode == --all ]]; then
    echo 'Сохраните работу и перезагрузите Kali для применения настроек Xorg.'
fi
echo "Резервные копии: $backup"
exit 0

# ──────────────────────────────────────────────────────────────
# 17. Встроенная резервная копия Firefox. Порядок элементов важен
# ──────────────────────────────────────────────────────────────
: <<'END_OF_DATA'
# BEGIN BOOKMARKS
{
  "id": 1,
  "guid": "root________",
  "title": "",
  "dateAdded": 1798825313802000,
  "lastModified": 1798826563474000,
  "index": 0,
  "typeCode": 2,
  "type": "text/x-moz-place-container",
  "root": "placesRoot",
  "children": [
    {
      "id": 2,
      "guid": "menu________",
      "title": "menu",
      "dateAdded": 1798825313802000,
      "lastModified": 1798825313802000,
      "index": 0,
      "typeCode": 2,
      "type": "text/x-moz-place-container",
      "root": "bookmarksMenuFolder",
      "children": []
    },
    {
      "id": 3,
      "guid": "toolbar_____",
      "title": "toolbar",
      "dateAdded": 1798825313802000,
      "lastModified": 1798826563474000,
      "index": 1,
      "typeCode": 2,
      "type": "text/x-moz-place-container",
      "root": "toolbarFolder",
      "children": [
        {
          "id": 16,
          "guid": "dIyBj0O9hW4t",
          "title": "Platforms",
          "dateAdded": 1798825705852000,
          "lastModified": 1798825883943000,
          "index": 0,
          "typeCode": 2,
          "type": "text/x-moz-place-container",
          "children": [
            {
              "id": 17,
              "guid": "ENY5hmjttDZp",
              "title": "Port Swigger Academy",
              "dateAdded": 1798825731092000,
              "lastModified": 1798825908476000,
              "index": 0,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://portswigger.net/web-security"
            },
            {
              "id": 18,
              "guid": "PKsddM3QyrRl",
              "title": "Hack The Box",
              "dateAdded": 1798825832188000,
              "lastModified": 1798825837674000,
              "index": 1,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.hackthebox.com/"
            },
            {
              "id": 19,
              "guid": "ut2oS0Bd7iwK",
              "title": "TryHackMe",
              "dateAdded": 1798825853887000,
              "lastModified": 1798825857827000,
              "index": 2,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://tryhackme.com/?vccr=1"
            },
            {
              "id": 20,
              "guid": "IlLyWmjer38C",
              "title": "DUCKERZ",
              "dateAdded": 1798825866731000,
              "lastModified": 1798825868793000,
              "index": 3,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://duckerz.ru/"
            },
            {
              "id": 21,
              "guid": "igR07TNBGH9j",
              "title": "Standoff 365",
              "dateAdded": 1798825873967000,
              "lastModified": 1798825876336000,
              "index": 4,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://standoff365.com/en-US/"
            },
            {
              "id": 22,
              "guid": "QekFRUVdWH_H",
              "title": "ХакерЛаб",
              "dateAdded": 1798825881242000,
              "lastModified": 1798825883943000,
              "index": 5,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://hackerlab.pro/"
            }
          ]
        },
        {
          "id": 15,
          "guid": "l43QHWTIBxbg",
          "title": "standart kali",
          "dateAdded": 1798825430272000,
          "lastModified": 1798826563474000,
          "index": 1,
          "typeCode": 2,
          "type": "text/x-moz-place-container",
          "children": [
            {
              "id": 14,
              "guid": "DstB-wCQwAm2",
              "title": "Google Hacking DB",
              "dateAdded": 1798825314378000,
              "lastModified": 1798825437307000,
              "index": 0,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.exploit-db.com/google-hacking-database"
            },
            {
              "id": 13,
              "guid": "DstB-OHML5h9",
              "title": "Exploit-DB",
              "dateAdded": 1798825314358000,
              "lastModified": 1798825440592000,
              "index": 1,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.exploit-db.com/"
            },
            {
              "id": 12,
              "guid": "DstB-yND3VHP",
              "title": "Kali NetHunter",
              "dateAdded": 1798825314334000,
              "lastModified": 1798825443782000,
              "index": 2,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.kali.org/kali-nethunter/"
            },
            {
              "id": 11,
              "guid": "DstB-HxR316E",
              "title": "Kali Forums",
              "dateAdded": 1798825314262000,
              "lastModified": 1798825447599000,
              "index": 3,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://forums.kali.org/"
            },
            {
              "id": 10,
              "guid": "DstB-cNAZ7pR",
              "title": "Kali Docs",
              "dateAdded": 1798825314248000,
              "lastModified": 1798825450809000,
              "index": 4,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.kali.org/docs/"
            },
            {
              "id": 9,
              "guid": "DstB-v9C25lR",
              "title": "Kali Tools",
              "dateAdded": 1798825314141000,
              "lastModified": 1798825453532000,
              "index": 5,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.kali.org/tools/"
            },
            {
              "id": 8,
              "guid": "DstB-MJ8HLqn",
              "title": "Kali Linux",
              "dateAdded": 1798825313987000,
              "lastModified": 1798825456084000,
              "index": 6,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.kali.org/"
            },
            {
              "id": 7,
              "guid": "DstB-xetB6e5",
              "title": "OffSec",
              "dateAdded": 1798825313954000,
              "lastModified": 1798825458714000,
              "index": 7,
              "typeCode": 1,
              "type": "text/x-moz-place",
              "uri": "https://www.offsec.com/?utm_source=kali&utm_medium=os&utm_campaign=firefox"
            }
          ]
        }
      ]
    },
    {
      "id": 4,
      "guid": "tags________",
      "title": "tags",
      "dateAdded": 1798825313802000,
      "lastModified": 1798825313802000,
      "index": 2,
      "typeCode": 2,
      "type": "text/x-moz-place-container",
      "root": "tagsFolder",
      "children": []
    },
    {
      "id": 5,
      "guid": "unfiled_____",
      "title": "unfiled",
      "dateAdded": 1798825313802000,
      "lastModified": 1798825313802000,
      "index": 3,
      "typeCode": 2,
      "type": "text/x-moz-place-container",
      "root": "unfiledBookmarksFolder",
      "children": []
    },
    {
      "id": 6,
      "guid": "mobile______",
      "title": "mobile",
      "dateAdded": 1798825313811000,
      "lastModified": 1798825313811000,
      "index": 4,
      "typeCode": 2,
      "type": "text/x-moz-place-container",
      "root": "mobileFolder",
      "children": []
    }
  ]
}
# END BOOKMARKS
END_OF_DATA

