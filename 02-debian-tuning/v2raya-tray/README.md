# Индикатор v2rayA в системном трее

**Статус: выполнено на этой машине 2026-12-03, проверено 2026-12-06.** KDE Plasma 6.3.6
(Wayland), v2rayA 2.5.16. Иконка показывает состояние ядра, левый клик открывает панель,
правый — меню. User-сервис `v2raya-tray.service` включён и стартует при входе.

## Зачем

У v2rayA нет своего трея: это веб-панель на `http://127.0.0.1:2017`. Чтобы не держать
вкладку браузера открытой, в трее висит маленький индикатор:

- 🟢 **зелёная галочка** — служба `v2raya` активна и ядро запущено;
- 🟡 **оранжевый «!»** — служба активна, но ядро не запущено или API не отвечает;
- ⚪ **серая «X»** — служба `v2raya` остановлена.

Левый клик открывает панель, правый — меню со статусом, «Открыть панель», «Обновить статус»
и «Выход».

## Как работает

Это нативный **StatusNotifierItem** для KDE, без `libappindicator`, `pystray` и `Pillow`.
Один Python-файл `v2raya-tray` использует только `python3-dbus` и `python3-gi` (в KDE уже есть):

- раз в 5 секунд смотрит `systemctl show v2raya -p ActiveState`;
- читает `GET http://127.0.0.1:2017/api/version` и поле `lastKernelExit`;
- дополнительно проверяет, слушает ли ядро порты `20170`/`20171`/`20172`;
- рисует иконки 32×32 и 64×64 сам, во время работы (PNG-файлы не нужны);
- после перезапуска plasmashell сам перерегистрируется в течение ~2 секунд;
- держит фиксированное bus-имя, поэтому второй экземпляр не создаёт вторую иконку.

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
curl -s http://127.0.0.1:2017/api/version | python3 -m json.tool
```

Ожидается:

- сервис `active (running)`;
- в списке watcher есть `:1.NNN/StatusNotifierItem` (наш элемент);
- `lastKernelExit: "running"` и иконка зелёная;
- левый клик открывает `http://127.0.0.1:2017`.

Проверить состояния можно без остановки v2rayA:

```sh
systemctl is-active v2raya
ss -ltnp | grep -E '2017[0-2]'
```

## Диагностика

| Ситуация | Что смотреть |
|---|---|
| Сервис активен, иконки нет | Иконка в скрытом поповере — закрепить через «Записи» |
| Иконка серая | `systemctl is-active v2raya`; запустить `sudo systemctl start v2raya` |
| Иконка жёлтая | Служба жива, но ядро не запущено / API не отвечает; открыть панель |
| Панель не открывается | `systemctl --user show-environment` — есть ли `DISPLAY`/`WAYLAND_DISPLAY`; проверить `xdg-open http://127.0.0.1:2017` |
| После перезапуска plasmashell иконки нет | Подождать 2–5 с; если нет — `systemctl --user restart v2raya-tray` |
| Две иконки | Старый процесс: `pkill -f '[v]2raya-tray'` и снова запустить сервис |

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

- Дополнительные пакеты не нужны: `python3-dbus` и `python3-gi` уже есть в KDE-сессии.
  `curl` нужен только для ручной проверки API.
- Иконки можно посмотреть отдельно: `v2raya-tray --dump-icons /tmp/v2raya-icons`.
- Скрипт не трогает настройки v2rayA и не запускает/не останавливает его ядро — только
  показывает состояние и открывает панель.
- Сервис стартует через `default.target`; если plasmashell поднимается позже, индикатор
  подождёт StatusNotifierWatcher и зарегистрируется, когда тот появится.

## Источники

- [Статусные иконки freedesktop: StatusNotifierItem](https://www.freedesktop.org/wiki/Specifications/StatusNotifierItem/)
- [v2rayA](https://github.com/v2rayA/v2rayA) — веб-панель и API `/api/version`
