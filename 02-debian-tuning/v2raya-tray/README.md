# Индикатор v2rayA в системном трее

**Статус: выполнено на этой машине 2026-12-03, проверено 2026-12-06.** KDE Plasma 6.3.6
(Wayland), v2rayA 2.5.17. Иконки — Breeze, левый клик отключён, пункт меню «Открыть
панель» поднимает окно браузера. User-сервис `v2raya-tray.service` включён и стартует
при входе.

## Зачем

У v2rayA нет своего трея: это веб-панель на `http://127.0.0.1:2017`. Чтобы не держать
вкладку браузера открытой, в трее висит маленький индикатор:

- 🟢 **щит с зелёной галочкой** (`security-high-symbolic`) — всё работает: служба
  `v2raya` активна и ядро запущено;
- 🟠 **щит с оранжевым «!»** (`security-medium-symbolic`) — частично: служба активна,
  но ядро не запущено или API не отвечает;
- 🔴 **щит с красным «×»** (`security-low-symbolic`) — отключено: служба `v2raya`
  остановлена.

Левый клик намеренно ничего не делает. Правый открывает меню со статусом, «Открыть
панель», «Обновить статус» и «Выход». Пункт «Открыть панель» открывает URL и
разворачивает/поднимает окно браузера, даже если оно было свёрнуто.

## Как работает

Это нативный **StatusNotifierItem** для KDE, без `libappindicator`, `pystray` и `Pillow`.
Один Python-файл `v2raya-tray` использует только `python3-dbus` и `python3-gi` (в KDE уже есть):

- раз в 5 секунд смотрит `systemctl show v2raya -p ActiveState`;
- читает `GET http://127.0.0.1:2017/api/version` и поле `lastKernelExit`;
- дополнительно проверяет, слушает ли ядро порты `20170`/`20171`/`20172`;
- публикует только `IconName` (`security-*-symbolic`) и пустой `IconPixmap`: SVG берётся
  из активной темы Breeze, масштабируется под DPI и следует светлой/тёмной панели;
- после перезапуска plasmashell сам перерегистрируется в течение ~2 секунд;
- держит фиксированное bus-имя, поэтому второй экземпляр не создаёт вторую иконку;
- левый клик (`Activate`) — no-op, меню открывается правым кликом;
- пункт «Открыть панель» вызывает `xdg-open`, затем короткий KWin-скрипт находит окно
  браузера по умолчанию (по `StartupWMClass`), снимает минимизацию и делает его активным:
  так обходится запрет Wayland на передачу фокуса фоновому сервису;
- скрипт повторяется с 0.5 до 9 с, пока браузер не появится, и выгружается из KWin
  через 2 с.

Запускается как **user-сервис**, не от root. Скрипт установки тоже выполняется от вашего
пользователя, без `sudo`.

## Установка

Из каталога `02-debian-tuning/v2raya-tray/`:

```sh
sh setup-v2raya-tray.sh
```

Скрипт идемпотентен: повторный запуск перезаписывает те же файлы, включает сервис и
запускает его, если он ещё не запущен.

Предполагается, что v2rayA уже установлен и слушает `127.0.0.1:2017`; установка самого
v2rayA в этот шаг не входит.

## Что делает скрипт

1. Копирует `v2raya-tray` в `~/.local/bin/` (режим `0755`).
2. Копирует `v2raya-tray.service` в `~/.config/systemd/user/`.
3. Выполняет `systemctl --user daemon-reload` и `systemctl --user enable --now v2raya-tray`.
4. Печатает статус сервиса и подсказку, как закрепить иконку в трее.

Скрипт откажется работать под root: `HOME` был бы `/root`, и сервис установился бы не тому
пользователю.

## Закрепить иконку в трее

KDE по умолчанию прячет новые SNI-иконки в поповер со стрелкой. Если после установки иконки
не видно:

1. Правый клик по трею → **Настроить системный лоток** (Configure System Tray).
2. Вкладка **Записи** (Entries).
3. Найти **v2rayA** и выбрать **Всегда показывать** (Always shown).

Альтернатива через конфиг — то, чем это делалось на этой машине. Идентификатор иконки:
`v2raya-tray`. В `~/.config/plasma-org.kde.plasma.desktop-appletsrc` нужен ключ
`shownItems` в секции `[Containments][N][General]`, где
`plugin=org.kde.plasma.private.systemtray`:

```ini
[Containments][N][General]
shownItems=...,v2raya-tray
```

Важно: для SNI-иконок используется **`shownItems`**, а не `extraItems` (последний — для
plasmoid-виджетов). Пока plasmashell запущен, он может перезаписать файл своим состоянием,
поэтому правку делают при остановленном plasmashell:

```sh
systemctl --user stop plasma-plasmashell.service
# добавить v2raya-tray в shownItems
systemctl --user start plasma-plasmashell.service
systemctl --user restart v2raya-tray.service
```

## Проверка

```sh
systemctl --user status v2raya-tray.service
journalctl --user -u v2raya-tray -n 30 --no-pager
qdbus6 org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
    org.kde.StatusNotifierWatcher.RegisteredStatusNotifierItems
busctl --user call org.kde.StatusNotifierItem.v2raya /StatusNotifierItem \
    org.freedesktop.DBus.Properties Get ss org.kde.StatusNotifierItem IconName
curl -s http://127.0.0.1:2017/api/version | python3 -m json.tool
```

Ожидается:

- сервис `active (running)`;
- в списке watcher есть `:1.NNN/StatusNotifierItem` (наш элемент);
- `IconName` — `"security-high-symbolic"` (или `medium`/`low` для других состояний);
- `lastKernelExit: "running"` и иконка — щит с зелёной галочкой;
- левый клик не делает ничего; пункт меню открывает `http://127.0.0.1:2017`.

Проверка кликов:

```sh
# левый клик: не должно произойти ничего
busctl --user call org.kde.StatusNotifierItem.v2raya /StatusNotifierItem \
    org.kde.StatusNotifierItem Activate ii 0 0

# пункт меню «Открыть панель»: в журнале появится строка
journalctl --user -u v2raya-tray -f
# v2raya-tray: browser window activated
```

Проверить состояния можно без остановки v2rayA:

```sh
systemctl is-active v2raya
ss -ltnp | grep -E '2017[0-2]'
```

## Диагностика

| Ситуация | Что смотреть |
|---|---|
| Сервис активен, иконки нет | Иконка в скрытом поповере — закрепить через «Записи» |
| Иконка с красным «×» | `systemctl is-active v2raya`; запустить `sudo systemctl start v2raya` |
| Иконка с оранжевым «!» | Служба жива, но ядро не запущено / API не отвечает; открыть панель |
| Панель не открывается | `systemctl --user show-environment` — есть ли `DISPLAY`/`WAYLAND_DISPLAY`; проверить `xdg-open http://127.0.0.1:2017` |
| После перезапуска plasmashell иконки нет | Подождать 2–5 с; если нет — `systemctl --user restart v2raya-tray` |
| Две иконки | Старый процесс: `pkill -f '[v]2raya-tray'` и снова запустить сервис |
| Браузер не поднимается | `journalctl --user -u v2raya-tray` — есть ли `browser window activated`; проверить `xdg-settings get default-web-browser` и `StartupWMClass=` в его `.desktop` |

Если v2rayA переехал на другой порт или сервис называется иначе, поправить константы в начале
`v2raya-tray`:

```python
PANEL_URL = "http://127.0.0.1:2017"
SERVICE = "v2raya"
POLL_SECONDS = 5
```

## Откат

```sh
systemctl --user disable --now v2raya-tray.service
rm -f ~/.config/systemd/user/v2raya-tray.service
rm -f ~/.local/bin/v2raya-tray
systemctl --user daemon-reload
```

Если иконка была закреплена, убрать `v2raya-tray` из `shownItems` (или через
«Настроить системный лоток» → «Записи» → «Скрывать») и перезапустить plasmashell.

## Примечания

- Дополнительные пакеты не нужны: `python3-dbus`, `python3-gi` и `qdbus6` уже есть в
  KDE-сессии. `curl` нужен только для ручной проверки API.
- Подъём окна работает через KWin (`qdbus6 org.kde.KWin /Scripting`) и рассчитан на
  Plasma Wayland; на другом DE останется только `xdg-open` без гарантии фокуса.
- Левый клик отключён осознанно: панель открывается только из меню.
- Иконки — штатные Breeze: `/usr/share/icons/breeze{,-dark}/status/22/security-*-symbolic.svg`.
  Посмотреть все иконки темы можно в `iconexplorer` (пакет `plasma-sdk`).
- Соответствие состояний и имён иконок задаётся словарём `ICON_NAMES` в начале `v2raya-tray`.
- Скрипт не трогает настройки v2rayA и не запускает/не останавливает его ядро — только
  показывает состояние и открывает панель.
- Сервис стартует через `default.target`; если plasmashell поднимается позже, индикатор
  подождёт StatusNotifierWatcher и зарегистрируется, когда тот появится.

## Источники

- [Статусные иконки freedesktop: StatusNotifierItem](https://www.freedesktop.org/wiki/Specifications/StatusNotifierItem/)
- [v2rayA](https://github.com/v2rayA/v2rayA) — веб-панель и API `/api/version`
