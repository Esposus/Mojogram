# Mojogram

Mojogram — библиотека для Telegram-ботов на Mojo. Поддерживает синхронный
long polling, команды, фильтры, inline-кнопки, файлы и диалоги с состоянием в памяти.

## Установка в проект Pixi

Mojogram собирается на Linux x86-64 с Mojo 1.2.0. Добавьте в `pixi.toml`
своего приложения:

```toml
[workspace]
name = "my-bot"
channels = ["https://repo.prefix.dev/modular-community", "https://conda.modular.com/max", "conda-forge"]
platforms = ["linux-64"]
preview = ["pixi-build"]

[dependencies]
mojo = "=1.2.0"
mojogram = { path = "../Mojogram" }
```

Для установки по тегу укажите Git-источник вместо локального пути:

```toml
mojogram = { git = "https://github.com/Esposus/Mojogram.git", tag = "v0.2.0" }
```

Выполните `pixi install`, затем `pixi run mojo build main.mojo -o bot`.
В приложении импортируйте `Bot`, `Dispatcher`, `Polling` и `Router` из `mojogram`.
При запуске передайте токен через переменную окружения `TOKEN`.

## Примеры

| Пример | Что делает |
| --- | --- |
| [echobot](examples/echobot/main.mojo) | Обрабатывает `/start` и `/help`, отвечает на исходное сообщение и возвращает документ по `file_id` |
| [menu](examples/menu/main.mojo) | По `/start` показывает inline-кнопку, подтверждает нажатие и редактирует сообщение |
| [dialog](examples/dialog/main.mojo) | Запрашивает имя и подтверждение, поддерживает `/cancel` |
| [context](examples/context/main.mojo) | Отправляет новое сообщение и reply из контекста обработчика |
| [commands](examples/commands/main.mojo) | Регистрирует меню команд и показывает индикатор набора текста |

Из корня репозитория соберите один из примеров и запустите его:

```bash
pixi run --locked mojo build -I . examples/echobot/main.mojo -o /tmp/mojogram-echobot
read -rs -p 'Telegram bot token: ' TOKEN
export TOKEN
pixi run --locked /tmp/mojogram-echobot
```

## Маршруты и обработчики

Подпись обработчика — `def(mut Bot, Update) raises thin -> None`. Зарегистрируйте
команду через `router.on_command("start", start)`, сообщение через
`router.on_message(echo, filter=MessageFilter(chat_id=123))`, а нажатие кнопки
через `router.on_callback(show_status, data="status")`.

Диспетчер ищет команду во всех роутерах, затем ищет обработчик сообщения.
В каждой группе обработчиков действует порядок добавления роутеров и маршрутов.
Фильтр может проверять текст, чат, отправителя и дополнительный предикат.
Зарегистрируйте обработчик без фильтра последним, чтобы использовать его как
fallback, в том числе для сообщений без текста. Callback обрабатывается
отдельно от сообщений.

`/start аргумент` и `/start@имя_бота` распознаются как `start`. Polling
получает основное и активные имена бота через `get_me_info()`.
`parse_command(text)` возвращает также аргументы.
Если команда адресована другому боту, маршруты этого обновления пропускаются.

## Polling и ошибки

Создайте `Bot`, добавьте настроенный роутер через
`dispatcher.include_router(router^)` и передайте их в
`Polling(bot^, dispatcher^)`. При миграции с `start_polling`
вызовите `polling.start()` на этом экземпляре.

`start()` блокирует текущий поток. Успешно обработанные события и события
без маршрута продвигают offset. Ошибка хэндлера останавливает обработку.
Повторный `start()` на том же объекте начнёт с неудачного события. Состояние
offset хранится в памяти, поэтому обработчики с внешними эффектами должны
учитывать повтор при перезапуске.

`PollingOptions` задаёт таймаут запроса, число повторов и максимальную задержку.
Лимит HTTP для получения обновлений включает таймаут Telegram и до пяти
секунд на передачу. Временные ошибки `getMe` и `getUpdates` повторяются.
При `401` проверьте токен, при `409` проверьте webhook и другие экземпляры.
При `429` используется
`retry_after`. Если Telegram требует ждать дольше настроенного лимита, ошибка
передаётся вызывающему коду. Для остановки передайте `should_stop` или
`max_batches`. Условие остановки проверяется между блокирующими запросами,
при ожидании повтора и между событиями. `skip_updates=True` при начальном
offset пропускает очередь ожидающих обновлений. Параметр `log_events=False`
отключает сообщения polling о повторах, остановке и сбоях обработчика.

`Bot.get_me()` возвращает прежнюю модель `User`. `Bot.get_me_info()`
возвращает `BotFullInfo` с возможностями и активными именами бота.
Оба метода сохраняют ID в `bot.user_id`.
`TelegramError` содержит категорию, метод, HTTP-статус и, если Telegram их
вернул, код и `retry_after`. Токен скрывается в диагностике.

## Сообщения, файлы и состояние

- `send_message` и `reply_text` возвращают отправленный `Message`.
  `edit_message_text` возвращает изменённый `Message`, а `delete_message`
  возвращает результат удаления.
- Текстовые методы принимают числовой ID чата или `ChatId("@channel")`
  для канала или супергруппы, если это разрешает метод Telegram. В личном
  чате используйте числовой ID. Для HTML передайте
  `options=TextOptions(parse_mode=ParseMode.HTML)` и обработайте вставки
  через `escape_html`. Параметры ответа можно явно задать с
  `reply_parameters=ReplyParameters(message_id)`.
- В обработчике создайте `var context = MessageContext(bot, update.message.value())`.
  `context.answer(text)` отправит сообщение в текущий чат, а
  `context.reply(text)` добавит ссылку на исходное сообщение.
- `set_my_commands` принимает список `BotCommand` для меню. Вызов
  `send_chat_action(chat_id)` показывает индикатор набора там, где Telegram
  поддерживает это действие.
- Inline-клавиатура передаётся через `keyboard=InlineKeyboardMarkup(rows)`.
  Зарегистрированный callback-хэндлер сам вызывает `answer_callback_query`.
  Для неизвестного маршрута диспетчер отправляет пустое подтверждение.
  Перед редактированием сообщения из callback проверьте
  `callback.has_accessible_message()`.
- `send_photo` и `send_document` принимают существующий `file_id`.
  `upload_photo` и `upload_document` отправляют локальные файлы.
  `get_file` возвращает метаданные, а `download_file` — байты с ограничением
  размера. Файлы буферизуются в памяти.
- `bot.dialogs` хранит `DialogState` по ID бота, чата и пользователя.
  Используйте `get`, `set` и `clear`. Состояние сбрасывается с завершением
  процесса.

## Проверки

```bash
pixi run --locked mojo run -I . tests/test_types.mojo
pixi run --locked mojo run -I . tests/test_runtime.mojo
pixi run --locked mojo build -I . tests/test_bot_api.mojo -o /tmp/mojogram-integration
pixi run --locked python3 tests/mock_telegram.py /tmp/mojogram-integration
pixi run --locked mojo build -I . tests/test_text_api.mojo -o /tmp/mojogram-text-api
pixi run --locked python3 -B tests/mock_text_api.py /tmp/mojogram-text-api
```

Тесты используют JSON-фикстуры и HTTP-сервер на loopback. Токен Telegram не нужен.
