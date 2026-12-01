# Mojogram

Mojogram — библиотека для Telegram-ботов на Mojo. Поддерживает синхронный
long polling, команды, фильтры, inline-кнопки, файлы и диалоги с состоянием в памяти.

## Первый бот

Создайте отдельный каталог `my-bot` рядом с рабочей копией Mojogram.
В каталоге бота сохраните следующий `pixi.toml`.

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

Сохраните в том же каталоге `main.mojo`.

```mojo
from std.os import getenv

from mojogram import Bot, Dispatcher, MessageContext, Polling, Router, Update


def start(mut bot: Bot, update: Update) raises:
    var context = MessageContext(bot, update.message.value())
    _ = context.answer("Отправьте текст, и я отвечу на него.")


def echo(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    if message.text:
        var context = MessageContext(bot, message)
        _ = context.reply(message.text.value())


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set TOKEN before starting the bot")

    var bot = Bot(token^)
    var router = Router()
    router.on_command("start", start)
    router.on_message(echo)

    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(bot^, dispatcher^)
    polling.start()
```

В Bash из каталога `my-bot` установите зависимости и соберите пример.
По приглашению введите токен бота. Shell передаст его приложению через `TOKEN`.

```bash
pixi install
pixi run --locked mojo build main.mojo -o bot
read -rs -p 'Telegram bot token: ' TOKEN
export TOKEN
pixi run --locked ./bot
```

В личном чате с ботом отправьте `/start`, а затем обычное сообщение. Бот
поприветствует вас и повторит текст ответом на исходное сообщение. Чтобы
завершить пример из терминала, нажмите Ctrl+C.

## Совместимость

| Компонент | Проверенная конфигурация |
| --- | --- |
| Платформа | Linux x86-64 (`linux-64`), CI на Ubuntu 24.04 |
| Компилятор | Mojo 1.2.0 |
| Управление зависимостями | Pixi 0.84.2 с `pixi-build` |
| Транспорт | Telegram Bot API через синхронный long polling |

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

Подпись обработчика `def(mut Bot, Update) raises thin -> None` описана типом
`Handler` в `mojogram.router`. Зарегистрируйте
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

`start()` занимает текущий поток и обрабатывает обновления последовательно.
Долгий обработчик или запрос внутри него задерживает следующие обновления.
Успешно обработанное или пропущенное событие продвигает `next_offset()`
до `update_id + 1`. Следующий запрос к Telegram передаёт этот offset и
подтверждает более ранние обновления.

Ошибка обработчика завершает `start()` и оставляет неудачное событие для
повтора. Повторный вызов на том же объекте использует сохранённый offset.
Новый объект начинает с offset 0, поэтому после перезапуска процесса могут
повторно прийти события, для которых Telegram ещё не получил подтверждение.
Для запуска с пустой очередью передайте `start(skip_updates=True)` при
начальном offset. Этот параметр пропускает накопившиеся обновления.

Для управляемой остановки передайте `PollingOptions(should_stop=...)`
с функцией `def() thin -> Bool` или ограничьте число полученных пачек через
`max_batches`. Polling проверяет условие остановки между запросами, между
событиями и каждую секунду ожидания повтора. Остановка ждёт завершения
текущего блокирующего запроса или обработчика. При стандартном
`timeout_seconds=30` HTTP-запрос обновлений ограничен 35 секундами, а
запрос идентификации бота при запуске ограничен 10 секундами.

`PollingOptions` задаёт число повторов и максимальную задержку. Polling
повторяет временные ошибки `getMe` и `getUpdates` и учитывает `retry_after`
при `429`. Когда ожидание превышает заданный лимит или попытки исчерпаны,
ошибка передаётся вызывающему коду. При `401` проверьте токен, при `409`
проверьте webhook и другие экземпляры бота. `log_events=False` отключает
журнал повторов, остановки и сбоев обработчика.

`Bot.get_me()` возвращает прежнюю модель `User`. `Bot.get_me_info()`
возвращает `BotFullInfo` с возможностями и активными именами бота.
Оба метода сохраняют ID в `bot.user_id`.
`TelegramError` содержит категорию, метод, HTTP-статус и, если Telegram их
вернул, код и `retry_after`. Токен скрывается в диагностике.

## Миграция с v0.2.0

- Если общий обработчик сообщений в раннем роутере перехватывал команды,
  зарегистрируйте нужные команды явно. Диспетчер теперь проверяет команды
  во всех роутерах перед обработчиками сообщений.
- В зарегистрированном callback-обработчике подтверждайте нажатие через
  `answer_callback_query`. Для callback без подходящего маршрута диспетчер
  отправляет пустое подтверждение. Перед редактированием проверьте
  `has_accessible_message()`.
- Используйте `get_me_info()`, если нужна модель `BotFullInfo` с активными
  именами бота. `get_me()` по-прежнему возвращает `User`.
- Числовые ID, `send_message(..., reply_to=...)` и
  `reply_text(chat_id, message_id, text)` продолжают работать. Для имени
  канала или супергруппы передавайте `ChatId("@name")` там, где это
  поддерживает метод Telegram.
- Если приложение ведёт собственный журнал polling, передайте
  `options=PollingOptions(log_events=False)`, чтобы отключить журнал
  библиотеки.

Для воспроизведения окружения старого приложения закрепите опубликованный
тег `v0.2.0` в его `pixi.toml`.

```toml
mojogram = { git = "https://github.com/Esposus/Mojogram.git", tag = "v0.2.0" }
```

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
