from std.os import getenv

from mojogram import (
    Bot,
    Dispatcher,
    InlineKeyboardButton,
    InlineKeyboardMarkup,
    Polling,
    Router,
    Update,
)


def show_menu(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    var row: List[InlineKeyboardButton] = [
        InlineKeyboardButton("Показать статус", "status")
    ]
    var rows: List[List[InlineKeyboardButton]] = [row^]
    _ = bot.send_message(message.chat.id, "Меню", keyboard=InlineKeyboardMarkup(rows^))


def show_status(mut bot: Bot, update: Update) raises:
    ref callback = update.callback_query.value()
    _ = bot.answer_callback_query(callback.id)
    if callback.message:
        ref message = callback.message.value()
        _ = bot.edit_message_text(message.chat.id, message.message_id, "Бот работает")


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set the TOKEN environment variable")
    var router = Router()
    router.on_command("start", show_menu)
    router.on_callback(show_status, data="status")
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(Bot(token^), dispatcher^)
    polling.start()
